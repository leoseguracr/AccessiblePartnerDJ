import Foundation
import Network
import os

/// Estado del receptor, para mostrarlo y anunciarlo.
enum EstadoReceptor: Sendable, Equatable {
    case detenido
    case escuchando(puerto: UInt16)
    case puertoOcupado(puerto: UInt16)
    case error(String)
}

/// Escucha mensajes OSC por UDP en la propia Mac (127.0.0.1).
///
/// Todo el trabajo de red ocurre en su propia cola. Los mensajes no se pasan uno a uno al
/// actor principal: se acumulan (el último valor de cada dirección gana) y el actor principal
/// los recoge con `recoger()` varias veces por segundo. Así, 50 paquetes por segundo de djay
/// no saturan la interfaz.
final class ReceptorOSC: @unchecked Sendable {

    struct Lote: Sendable {
        var valores: [String: ValorOSC] = [:]
        var mensajes: Int = 0
        var ultimoPaquete: Date?
    }

    private let cola = DispatchQueue(label: "com.leocomunicaciones.AccessiblePartnerDJ.osc")
    private let acumulado = OSAllocatedUnfairLock(initialState: Lote())

    // Solo se tocan dentro de `cola`.
    private var oyente: NWListener?
    private var conexiones: [ObjectIdentifier: NWConnection] = [:]
    private var puertoActual: UInt16 = 0

    /// Se llama en el actor principal cuando cambia el estado.
    private let alCambiarEstado: @MainActor @Sendable (EstadoReceptor) -> Void

    init(alCambiarEstado: @escaping @MainActor @Sendable (EstadoReceptor) -> Void) {
        self.alCambiarEstado = alCambiarEstado
    }

    // MARK: - Ciclo de vida

    func iniciar(puerto: UInt16) {
        cola.async { [self] in
            detenerEnCola()
            iniciarEnCola(puerto: puerto)
        }
    }

    func detener() {
        cola.async { [self] in
            detenerEnCola()
            informar(.detenido)
        }
    }

    /// Detiene la escucha de inmediato; se usa al salir de la app.
    func detenerYEsperar() {
        cola.sync { detenerEnCola() }
    }

    /// Devuelve lo acumulado desde la última llamada y lo vacía.
    func recoger() -> Lote {
        acumulado.withLock { lote in
            let copia = lote
            lote.valores.removeAll(keepingCapacity: true)
            lote.mensajes = 0
            return copia
        }
    }

    // MARK: - Dentro de la cola

    private func iniciarEnCola(puerto: UInt16) {
        puertoActual = puerto
        guard let puertoNW = NWEndpoint.Port(rawValue: puerto), puerto > 0 else {
            informar(.error(String(localized: "Puerto no válido: \(puerto)")))
            return
        }
        let parametros = NWParameters.udp
        // Sin reutilizar el puerto: si otra app ya escucha en él, se avisa en vez de repartirse los datos.
        parametros.allowLocalEndpointReuse = false
        // Solo en la propia Mac: djay envía a 127.0.0.1 y así el cortafuegos no pregunta.
        parametros.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: puertoNW)

        let nuevo: NWListener
        do {
            nuevo = try NWListener(using: parametros)
        } catch {
            informar(Self.estadoPorError(error, puerto: puerto))
            return
        }
        nuevo.stateUpdateHandler = { [weak self] estado in
            self?.oyenteCambio(estado, puerto: puerto)
        }
        nuevo.newConnectionHandler = { [weak self] conexion in
            self?.aceptar(conexion)
        }
        oyente = nuevo
        nuevo.start(queue: cola)
    }

    private func detenerEnCola() {
        oyente?.stateUpdateHandler = nil
        oyente?.newConnectionHandler = nil
        oyente?.cancel()
        oyente = nil
        for c in conexiones.values {
            c.stateUpdateHandler = nil
            c.cancel()
        }
        conexiones.removeAll()
    }

    private func oyenteCambio(_ estado: NWListener.State, puerto: UInt16) {
        switch estado {
        case .ready:
            informar(.escuchando(puerto: puerto))
        case .failed(let error):
            informar(Self.estadoPorError(error, puerto: puerto))
            detenerEnCola()
        case .waiting(let error):
            informar(Self.estadoPorError(error, puerto: puerto))
        case .cancelled, .setup:
            break
        @unknown default:
            break
        }
    }

    private func aceptar(_ conexion: NWConnection) {
        let id = ObjectIdentifier(conexion)
        conexiones[id] = conexion
        conexion.stateUpdateHandler = { [weak self, weak conexion] estado in
            guard let self, let conexion else { return }
            switch estado {
            case .ready:
                self.recibir(en: conexion)
            case .failed, .cancelled:
                self.conexiones.removeValue(forKey: ObjectIdentifier(conexion))
            default:
                break
            }
        }
        conexion.start(queue: cola)
        // Limitar conexiones viejas (cada remitente UDP crea una).
        if conexiones.count > 16, let vieja = conexiones.first(where: { $0.key != id }) {
            vieja.value.cancel()
            conexiones.removeValue(forKey: vieja.key)
        }
    }

    private func recibir(en conexion: NWConnection) {
        conexion.receiveMessage { [weak self, weak conexion] datos, _, _, error in
            guard let self, let conexion else { return }
            if let datos, !datos.isEmpty {
                self.procesar(datos)
            }
            if error == nil, conexion.state == .ready {
                self.recibir(en: conexion)
            }
        }
    }

    private func procesar(_ datos: Data) {
        let mensajes = LectorOSC.leer(datos)
        guard !mensajes.isEmpty else { return }
        let ahora = Date()
        acumulado.withLock { lote in
            for m in mensajes {
                if let v = m.primero {
                    lote.valores[m.direccion] = v
                }
            }
            lote.mensajes += mensajes.count
            lote.ultimoPaquete = ahora
        }
    }

    private func informar(_ estado: EstadoReceptor) {
        let aviso = alCambiarEstado
        Task { @MainActor in aviso(estado) }
    }

    private static func estadoPorError(_ error: Error, puerto: UInt16) -> EstadoReceptor {
        if let nw = error as? NWError, case .posix(let codigo) = nw, codigo == .EADDRINUSE {
            return .puertoOcupado(puerto: puerto)
        }
        return .error(error.localizedDescription)
    }
}
