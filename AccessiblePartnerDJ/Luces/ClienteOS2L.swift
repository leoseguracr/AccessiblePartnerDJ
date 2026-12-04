import Foundation
import Network
import os

/// Conexión OS2L con SoundSwitch: lo busca en la red local por Bonjour (`_os2l._tcp`), se conecta
/// por TCP, manda el saludo de VirtualDJ y después las líneas que le pase el modelo.
/// Si se corta, vuelve a buscar y a conectar solo, esperando cada vez más entre intentos
/// (2, 4, 8, 16 y luego 30 segundos), para no saturar a SoundSwitch si se cae una y otra vez.
///
/// Todo el estado de red vive en `cola`; Network entrega ahí sus avisos. El modelo solo lee el
/// estado protegido por el candado.
final class ClienteOS2L: @unchecked Sendable {

    enum Estado: Equatable, Sendable {
        case apagado
        case buscando
        case conectando(String)
        case conectado(String)
        case error(String)
    }

    private struct Compartido: Sendable {
        var estado: Estado = .apagado
        /// Sube con cada conexión lista: el modelo vuelve a enviar todo cuando cambia.
        var generacion = 0
    }

    private let candado = OSAllocatedUnfairLock(initialState: Compartido())
    private let cola = DispatchQueue(label: "com.leocomunicaciones.AccessiblePartnerDJ.os2l", qos: .userInteractive)
    private let registro = Logger(subsystem: "com.leocomunicaciones.AccessiblePartnerDJ", category: "luces")
    private let alCambiar: @Sendable (Estado) -> Void
    /// Nombre con el que empieza el servicio preferido ("SoundSwitch"; las pruebas usan otro).
    private let prefijoServicio: String

    // Solo en `cola`.
    private var activo = false
    private var navegador: NWBrowser?
    private var conexion: NWConnection?
    private var lista = false
    private var servicios: [NWBrowser.Result] = []
    private var reintento: DispatchWorkItem?
    private var recibidos = Data()
    /// Intentos fallidos seguidos; marca la espera del siguiente.
    private var intentosFallidos = 0
    /// Cuándo quedó lista la conexión actual.
    private var listaDesde: Date?

    /// Espera antes del reintento número `intento` (0 es el primero): se duplica desde 2 s
    /// hasta un máximo de 30 s.
    static func esperaReintento(intento: Int) -> TimeInterval {
        let n = min(max(intento, 0), 4)
        return min(30, 2 * pow(2, Double(n)))
    }

    /// Una conexión que duró al menos esto se considera buena: el siguiente corte vuelve a
    /// reintentar rápido.
    static let duracionConexionBuena: TimeInterval = 10

    /// Intentos fallidos que quedan después de un corte, según cuánto duró la conexión.
    static func intentosTrasCorte(_ intentos: Int, duro: TimeInterval?) -> Int {
        if let duro, duro >= duracionConexionBuena { return 0 }
        return intentos
    }

    init(prefijoServicio: String = "SoundSwitch", alCambiar: @escaping @Sendable (Estado) -> Void) {
        self.prefijoServicio = prefijoServicio
        self.alCambiar = alCambiar
    }

    var estado: Estado { candado.withLock { $0.estado } }
    var generacion: Int { candado.withLock { $0.generacion } }

    // MARK: - Ciclo de vida

    func iniciar() {
        cola.async { [weak self] in
            guard let self, !self.activo else { return }
            self.activo = true
            self.intentosFallidos = 0
            self.listaDesde = nil
            self.buscar()
        }
    }

    func detener() {
        cola.sync {
            activo = false
            reintento?.cancel()
            reintento = nil
            intentosFallidos = 0
            navegador?.cancel()
            navegador = nil
            cerrarConexion()
            servicios = []
        }
        fijar(.apagado)
    }

    /// Envía líneas JSON ya armadas (sin el salto de línea). Si no hay conexión, se descartan.
    func enviar(_ lineas: [String]) {
        guard !lineas.isEmpty else { return }
        cola.async { [weak self] in self?.escribir(lineas) }
    }

    /// Envía una línea dentro de `segundos` (para que un tiempo salga justo a su hora).
    func enviar(_ linea: String, dentroDe segundos: TimeInterval) {
        let demora = max(0, min(1, segundos))
        cola.asyncAfter(deadline: .now() + demora) { [weak self] in self?.escribir([linea]) }
    }

    // MARK: - Búsqueda (en `cola`)

    private func buscar() {
        guard activo, navegador == nil else { return }
        let parametros = NWParameters()
        parametros.includePeerToPeer = false
        let n = NWBrowser(for: .bonjour(type: "_os2l._tcp", domain: nil), using: parametros)
        n.stateUpdateHandler = { [weak self] estado in self?.navegadorCambio(estado) }
        n.browseResultsChangedHandler = { [weak self] resultados, _ in
            guard let self else { return }
            self.servicios = Array(resultados)
            self.conectarSiHaceFalta()
        }
        navegador = n
        fijar(.buscando)
        n.start(queue: cola)
    }

    private func navegadorCambio(_ estado: NWBrowser.State) {
        guard activo else { return }
        switch estado {
        case .failed(let error):
            registro.error("Búsqueda de SoundSwitch falló: \(String(describing: error), privacy: .public)")
            navegador?.cancel()
            navegador = nil
            fijar(.error(Self.texto(error)))
            programarReintento()
        case .waiting(let error):
            registro.notice("Búsqueda de SoundSwitch en espera: \(String(describing: error), privacy: .public)")
            fijar(.error(Self.texto(error)))
        case .ready:
            if conexion == nil { fijar(.buscando) }
        default:
            break
        }
    }

    /// Elige el servicio de SoundSwitch (el que empieza con `prefijoServicio`; si no hay, el
    /// primero) y se conecta.
    private func conectarSiHaceFalta() {
        guard activo, conexion == nil else { return }
        func nombre(_ r: NWBrowser.Result) -> String {
            if case let .service(n, _, _, _) = r.endpoint { return n }
            return ""
        }
        guard let elegido = servicios.first(where: { nombre($0).hasPrefix(prefijoServicio) }) ?? servicios.first else {
            fijar(.buscando)
            return
        }
        let etiqueta = nombre(elegido).isEmpty ? "SoundSwitch" : nombre(elegido)
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let c = NWConnection(to: elegido.endpoint, using: NWParameters(tls: nil, tcp: tcp))
        c.stateUpdateHandler = { [weak self, weak c] estado in
            guard let self, let c, c === self.conexion else { return }
            self.conexionCambio(estado, etiqueta: etiqueta)
        }
        conexion = c
        lista = false
        recibidos = Data()
        fijar(.conectando(etiqueta))
        registro.notice("Conectando con \(etiqueta, privacy: .public)")
        c.start(queue: cola)
    }

    private func conexionCambio(_ estado: NWConnection.State, etiqueta: String) {
        switch estado {
        case .ready:
            registro.notice("Conectado con \(etiqueta, privacy: .public)")
            guard let c = conexion else { return }
            recibir(c)
            saludar(c, etiqueta: etiqueta)
        case .failed(let error), .waiting(let error):
            registro.error("Conexión con SoundSwitch: \(String(describing: error), privacy: .public)")
            cerrarConexion()
            fijar(.buscando)
            programarReintento()
        case .cancelled:
            break
        default:
            break
        }
    }

    /// Manda el saludo de VirtualDJ con sus pausas; después la conexión queda lista.
    /// Cada paso comprueba que sigue siendo la misma conexión: si SoundSwitch se reinicia a mitad
    /// del saludo, lo pendiente de la conexión vieja no se mezcla con la nueva.
    private func saludar(_ c: NWConnection, etiqueta: String) {
        var espera = 0
        for grupo in PuenteOS2L.saludo() {
            espera += grupo.pausaMs
            let lineas = grupo.lineas
            cola.asyncAfter(deadline: .now() + .milliseconds(espera)) { [weak self, weak c] in
                guard let self, let c, c === self.conexion else { return }
                self.escribir(lineas, saludo: true)
            }
        }
        cola.asyncAfter(deadline: .now() + .milliseconds(espera + 20)) { [weak self, weak c] in
            guard let self, let c, c === self.conexion else { return }
            self.lista = true
            self.listaDesde = Date()
            self.candado.withLock { $0.generacion += 1 }
            self.fijar(.conectado(etiqueta))
        }
    }

    /// Un objeto JSON por línea, terminado en salto de línea, igual que VirtualDJ 8.5 (grabado el
    /// 3 de diciembre de 2026). SoundSwitch 2.11.2 anota un error inofensivo por el salto final de
    /// cada lectura; los datos sí los toma.
    private func escribir(_ lineas: [String], saludo: Bool = false) {
        guard let c = conexion, lista || saludo else { return }
        for linea in lineas {
            c.send(content: Data((linea + "\n").utf8), completion: .contentProcessed { [weak self] error in
                guard let self, let error else { return }
                self.registro.error("No se pudo enviar a SoundSwitch: \(String(describing: error), privacy: .public)")
            })
        }
    }

    /// Lee lo que manda SoundSwitch (para el registro; la app no necesita respuestas).
    /// Lo que llega de una conexión ya cerrada (al apagar o al reconectar) se ignora.
    private func recibir(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self, weak c] datos, _, terminado, error in
            guard let self, let c, c === self.conexion else { return }
            if let datos, !datos.isEmpty {
                self.recibidos.append(datos)
                while let fin = self.recibidos.firstIndex(of: 0x0A) {
                    let linea = String(decoding: self.recibidos[..<fin], as: UTF8.self)
                    self.recibidos.removeSubrange(...fin)
                    self.registro.info("SoundSwitch dice: \(String(linea.prefix(300)), privacy: .public)")
                }
                if self.recibidos.count > 65_536 { self.recibidos.removeAll() }
            }
            if terminado || error != nil {
                self.registro.notice("SoundSwitch cerró la conexión")
                self.cerrarConexion()
                self.fijar(.buscando)
                self.programarReintento()
            } else {
                self.recibir(c)
            }
        }
    }

    private func cerrarConexion() {
        let duro = listaDesde.map { Date().timeIntervalSince($0) }
        intentosFallidos = Self.intentosTrasCorte(intentosFallidos, duro: duro)
        listaDesde = nil
        conexion?.stateUpdateHandler = nil
        conexion?.cancel()
        conexion = nil
        lista = false
    }

    private func programarReintento() {
        guard activo else { return }
        reintento?.cancel()
        let trabajo = DispatchWorkItem { [weak self] in
            guard let self, self.activo else { return }
            self.reintento = nil
            if self.navegador == nil { self.buscar() } else { self.conectarSiHaceFalta() }
        }
        reintento = trabajo
        let espera = Self.esperaReintento(intento: intentosFallidos)
        intentosFallidos = min(intentosFallidos + 1, 100)
        registro.notice("Nuevo intento con SoundSwitch en \(Int(espera), privacy: .public) s")
        cola.asyncAfter(deadline: .now() + espera, execute: trabajo)
    }

    private func fijar(_ nuevo: Estado) {
        let cambio = candado.withLock { c -> Bool in
            guard c.estado != nuevo else { return false }
            c.estado = nuevo
            return true
        }
        if cambio { alCambiar(nuevo) }
    }

    private static func texto(_ error: NWError) -> String {
        if case .dns(let codigo) = error, codigo == -65570 {
            return String(localized: "macOS no le dio permiso de red local a la app. Actívalo en Ajustes del Sistema, Privacidad y seguridad, Red local.")
        }
        return String(localized: "No se pudo buscar SoundSwitch en la red local (\(error.localizedDescription)).")
    }
}
