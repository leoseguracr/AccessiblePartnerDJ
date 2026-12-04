import CoreMIDI
import Foundation
import os

/// Lo que la interfaz y los avisos necesitan saber del reloj MIDI.
struct EstadoReloj: Sendable, Equatable {
    var iniciado = false
    var enviando = false
    /// Se envió Start (y todavía no Stop) a los equipos.
    var enMarcha = false
    /// El ajuste de Link está activado (la app puede estar esperando fuera de la sesión).
    var linkActivo = false
    /// La app está dentro de la sesión de Link.
    var linkConectado = false
    var pares = 0
    var tempo: Double = 0
    var disparo: OrdenEquipos?
    var destinos: [String] = []
    var error: String?
    var errorLink: String?
}

/// Un pulso programado: su hora (en la línea de tiempo, sin el adelanto) y los mensajes MIDI.
struct PulsoProgramado: Sendable, Equatable {
    var micros: Int64
    var mensajes: [UInt8]
}

/// Decide qué pulsos de reloj enviar en una ventana de tiempo. Puro, para poder probarlo.
enum PlanificadorPulsos {
    static let reloj: UInt8 = 0xF8
    static let inicio: UInt8 = 0xFA
    static let alto: UInt8 = 0xFC
    /// Pulsos por negra del reloj MIDI.
    static let porTiempo: Double = 24

    struct Resultado: Equatable {
        var pulsos: [PulsoProgramado] = []
        var disparado: OrdenEquipos?
        var ultimo: Int64?
    }

    /// - Parameters:
    ///   - desde: hora mínima de la ventana (pulsos anteriores se descartan).
    ///   - hasta: hora máxima de la ventana.
    ///   - ultimo: hora del último pulso ya enviado.
    ///   - tiempoEn: tiempo (negra) en una hora.
    ///   - microsEn: hora de un tiempo.
    ///   - disparo: orden y pulso en que se dispara.
    static func planear(desde: Int64, hasta: Int64, ultimo: Int64?,
                        tiempoEn: (Int64) -> Double, microsEn: (Double) -> Int64,
                        disparo: (orden: OrdenEquipos, pulso: Int64)?, enMarcha: Bool) -> Resultado {
        var r = Resultado(ultimo: ultimo)
        let inicioVentana = max(desde, ultimo ?? desde)
        // Se empieza un pulso antes por si el redondeo devuelve 0,9999; los filtros de abajo
        // descartan lo que ya se envió o quedó atrás.
        let k0 = Int64((tiempoEn(inicioVentana) * porTiempo).rounded(.down))
        let k1 = Int64((tiempoEn(hasta) * porTiempo).rounded(.down))
        guard k0 <= k1 else { return r }
        var marcha = enMarcha
        // Tope por vuelta: tras una pausa larga del hilo no se manda una ráfaga.
        for k in k0...min(k1, k0 + 96) {
            let t = microsEn(Double(k) / porTiempo)
            if t < inicioVentana { continue }
            if let u = r.ultimo, t <= u + 500 { continue }
            var mensajes: [UInt8] = []
            if r.disparado == nil, let d = disparo, d.pulso <= k {
                switch d.orden {
                case .arrancar:
                    if !marcha { mensajes.append(inicio) }
                    marcha = true
                case .detener:
                    if marcha { mensajes.append(alto) }
                    marcha = false
                }
                r.disparado = d.orden
            }
            mensajes.append(reloj)
            r.pulsos.append(PulsoProgramado(micros: t, mensajes: mensajes))
            r.ultimo = t
        }
        return r
    }
}

/// Genera el reloj MIDI (24 pulsos por negra) siguiendo la línea de tiempo de Ableton Link y lo
/// envía a todos los equipos MIDI de hardware conectados. Un hilo propio programa cada pulso
/// con su hora exacta, unos milisegundos antes: CoreMIDI lo entrega a tiempo aunque el hilo se
/// atrase un poco.
///
/// `@unchecked Sendable`: el estado compartido está protegido por `candado`; la sesión de Link es
/// segura entre hilos; el cliente y el puerto MIDI se crean en `iniciar()` antes de arrancar el hilo
/// y después solo se leen.
final class MotorReloj: @unchecked Sendable {

    /// Cuánto antes se programan los pulsos.
    static let ventanaMicros: Int64 = 20_000
    /// Cada cuánto despierta el hilo.
    static let intervaloHilo: TimeInterval = 0.002

    private struct Compartido: Sendable {
        var iniciado = false
        var cancelado = false
        var enviar = false
        var adelantoMicros: Int64 = 0
        var tempoRespaldo: Double?
        var realinear: (tiempo: Double, micros: Int64)?
        var disparo: (orden: OrdenEquipos, pulso: Int64)?
        var detenerYa = false
        var enMarcha = false
        var pares = 0
        var tempo: Double = 0
        var linkActivo = false
        var guardia = GuardiaLink()
        var destinos: [MIDIEndpointRef] = []
        var nombres: [String] = []
        var error: String?
        var errorLink: String?
    }

    private let candado = OSAllocatedUnfairLock(initialState: Compartido())
    private var link: SesionLink?
    private var cliente = MIDIClientRef()
    private var puerto = MIDIPortRef()
    private let terminado = DispatchSemaphore(value: 0)
    private var hiloActivo = false
    /// Cola de la vigía de Link: abre y cierra la escucha y decide si la app entra a la sesión.
    /// `vigia`, `temporizador` y los dos tiempos de abajo solo se tocan en ella.
    private let colaLink = DispatchQueue(label: "com.leocomunicaciones.AccessiblePartnerDJ.link", qos: .utility)
    private var vigia: VigiaLink?
    private var temporizador: DispatchSourceTimer?
    private var proximoIntentoVigia: Double = 0
    private var ultimaUnion: Double = 0
    private let registro = Logger(subsystem: "com.leocomunicaciones.AccessiblePartnerDJ", category: "reloj")

    /// Se llama desde el hilo del reloj; quien la use debe pasar al hilo principal.
    /// Se fija en `iniciar()`, antes de arrancar el hilo, y no cambia después.
    private var alDisparar: (@Sendable (OrdenEquipos) -> Void)?

    // MARK: - Ciclo de vida (desde el hilo principal)

    func iniciar(enviar: Bool, link conLink: Bool, adelantoMs: Int,
                 alDisparar: @escaping @Sendable (OrdenEquipos) -> Void) {
        guard !hiloActivo else { return }
        self.alDisparar = alDisparar
        let estado = MIDIClientCreateWithBlock("Accessible Partner DJ" as CFString, &cliente) { [weak self] _ in
            self?.refrescarDestinos()
        }
        var error: String?
        if estado == noErr {
            let p = MIDIOutputPortCreate(cliente, "Reloj" as CFString, &puerto)
            if p != noErr { error = String(localized: "No se pudo abrir la salida MIDI (error \(p)).") }
        } else {
            error = String(localized: "No se pudo abrir CoreMIDI (error \(estado)).")
        }
        // Link empieza apagado: la guardia lo activa cuando otra app ya está en la sesión.
        link = SesionLink(tempo: 120)
        let adelanto = Int64(adelantoMs) * 1000
        let fallo = error
        candado.withLock {
            $0.iniciado = true
            $0.cancelado = false
            $0.enviar = enviar && fallo == nil
            $0.adelantoMicros = adelanto
            $0.linkActivo = conLink
            $0.guardia = GuardiaLink()
            $0.error = fallo
            $0.errorLink = nil
        }
        refrescarDestinos()
        if let error { registro.error("\(error, privacy: .public)") }

        hiloActivo = true
        let hilo = Thread { [weak self] in
            self?.bucle()
        }
        hilo.name = "Reloj MIDI"
        hilo.qualityOfService = .userInteractive
        hilo.start()

        let t = DispatchSource.makeTimerSource(queue: colaLink)
        t.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(20))
        t.setEventHandler { [weak self] in self?.vigilarLink() }
        colaLink.sync {
            temporizador = t
            proximoIntentoVigia = 0
            ultimaUnion = 0
        }
        t.resume()
    }

    /// Detiene el hilo (enviando Stop si los equipos estaban en marcha). Espera como mucho medio segundo.
    func detener() {
        guard hiloActivo else { return }
        candado.withLock {
            $0.detenerYa = true
            $0.cancelado = true
        }
        if terminado.wait(timeout: .now() + 0.5) == .timedOut {
            registro.error("El hilo del reloj no terminó a tiempo")
        }
        hiloActivo = false
        colaLink.sync {
            temporizador?.cancel()
            temporizador = nil
            vigia?.cerrar()
            vigia = nil
        }
        link?.activar(false)
        candado.withLock {
            $0.iniciado = false
            $0.guardia = GuardiaLink()
        }
    }

    func configurar(enviar: Bool, adelantoMs: Int) {
        let adelanto = Int64(min(200, max(-200, adelantoMs))) * 1000
        candado.withLock {
            if $0.enviar, !enviar, $0.enMarcha { $0.detenerYa = true }
            if !enviar { $0.disparo = nil }
            $0.enviar = enviar && $0.error == nil
            $0.adelantoMicros = adelanto
        }
    }

    /// Activa o apaga el ajuste de Link. La app entra a la sesión solo cuando otra app ya está
    /// en ella (ver `GuardiaLink`).
    func activarLink(_ si: Bool) {
        candado.withLock { $0.linkActivo = si }
    }

    /// Tempo del disco que más se oye (OSC), para cuando no hay otras apps en la sesión de Link.
    func fijarTempoRespaldo(_ bpm: Double?) {
        candado.withLock { $0.tempoRespaldo = bpm }
    }

    func estado() -> EstadoReloj {
        candado.withLock {
            EstadoReloj(iniciado: $0.iniciado, enviando: $0.enviar, enMarcha: $0.enMarcha, linkActivo: $0.linkActivo,
                        linkConectado: $0.guardia.fase == .conectado, pares: $0.pares, tempo: $0.tempo,
                        disparo: $0.disparo?.orden, destinos: $0.nombres, error: $0.error, errorLink: $0.errorLink)
        }
    }

    /// Tiempo de Link, hora y tempo ahora, para planear un disparo.
    func instantanea() -> (tiempo: Double, micros: Int64, tempo: Double, pares: Int)? {
        guard let link else { return nil }
        let e = SesionLink.Estado()
        link.capturar(e)
        let ahora = link.ahora
        return (e.tiempo(enMicros: ahora, cuanto: CalculoDisparo.tiemposPorCompas), ahora, e.tempo, link.pares)
    }

    func armar(_ orden: OrdenEquipos, plan: PlanDisparo) {
        candado.withLock {
            $0.disparo = (orden, plan.pulso)
            if let t = plan.realinearEn { $0.realinear = (plan.tiempo, t) }
        }
    }

    func cancelarDisparo() {
        candado.withLock { $0.disparo = nil }
    }

    /// Stop inmediato, sin esperar al pulso.
    func detenerYa() {
        candado.withLock {
            $0.disparo = nil
            $0.detenerYa = true
        }
    }

    // MARK: - Vigía de Link (en colaLink)

    private func vigilarLink() {
        guard let link else { return }
        let t = ProcessInfo.processInfo.systemUptime
        let quiere = candado.withLock { $0.linkActivo }
        if quiere, vigia == nil, t >= proximoIntentoVigia {
            switch VigiaLink.abrir(cola: colaLink, alAnunciar: { [weak self] in
                let ahora = ProcessInfo.processInfo.systemUptime
                self?.candado.withLock { $0.guardia.anuncio(en: ahora) }
            }) {
            case .success(let v):
                vigia = v
                ultimaUnion = t
                candado.withLock { $0.errorLink = nil }
            case .failure(let fallo):
                proximoIntentoVigia = t + 10
                registro.error("No se pudo abrir la vigía de Link: \(String(describing: fallo), privacy: .public)")
                candado.withLock {
                    $0.errorLink = String(localized: "No se pudo vigilar Ableton Link en la red. El tempo sale de djay por OSC.")
                }
            }
        } else if !quiere, let v = vigia {
            v.cerrar()
            vigia = nil
        }
        if let v = vigia, t - ultimaUnion >= 5 {
            v.unirse()
            ultimaUnion = t
        }
        let pares = link.pares
        let (antes, despues) = candado.withLock { c -> (FaseLink, FaseLink) in
            let antes = c.guardia.fase
            return (antes, c.guardia.revisar(en: t, quiere: quiere, pares: pares))
        }
        guard antes != despues else { return }
        let entrar = despues == .conectado
        if link.activo != entrar { link.activar(entrar) }
        registro.info("Link: \(entrar ? "entra a la sesión" : "fuera de la sesión", privacy: .public)")
    }

    // MARK: - Destinos

    /// Los destinos MIDI de hardware: los que pertenecen a un equipo (los puertos virtuales de otras
    /// apps no), sin el bus IAC (que lleva los mensajes a otras apps) y sin los desconectados.
    private func refrescarDestinos() {
        var refs: [MIDIEndpointRef] = []
        var nombres: [String] = []
        for i in 0..<MIDIGetNumberOfDestinations() {
            let destino = MIDIGetDestination(i)
            guard destino != 0, Self.esHardware(destino) else { continue }
            let nombre = Self.nombre(destino)
            // El MIDI del SoundSwitch Control One es para el programa SoundSwitch, no para el reloj.
            guard !Self.esControladorDeLuces(nombre) else { continue }
            refs.append(destino)
            nombres.append(nombre)
        }
        let listos = refs, nombresListos = nombres
        candado.withLock {
            $0.destinos = listos
            $0.nombres = nombresListos
        }
    }

    /// Controladores de luces que no deben recibir el reloj (por su nombre en macOS).
    nonisolated static func esControladorDeLuces(_ nombre: String) -> Bool {
        let n = nombre.lowercased()
        return n.contains("soundswitch") || n.contains("control one")
    }

    private static func esHardware(_ destino: MIDIEndpointRef) -> Bool {
        var entidad = MIDIEntityRef()
        guard MIDIEndpointGetEntity(destino, &entidad) == noErr, entidad != 0 else { return false }
        var equipo = MIDIDeviceRef()
        guard MIDIEntityGetDevice(entidad, &equipo) == noErr, equipo != 0 else { return false }
        var desconectado: Int32 = 0
        if MIDIObjectGetIntegerProperty(destino, kMIDIPropertyOffline, &desconectado) == noErr, desconectado != 0 {
            return false
        }
        var dueno: Unmanaged<CFString>?
        if MIDIObjectGetStringProperty(equipo, kMIDIPropertyDriverOwner, &dueno) == noErr,
           let texto = dueno?.takeRetainedValue() as String?, texto == "com.apple.AppleMIDIIACDriver" {
            return false
        }
        return true
    }

    private static func nombre(_ destino: MIDIEndpointRef) -> String {
        var valor: Unmanaged<CFString>?
        if MIDIObjectGetStringProperty(destino, kMIDIPropertyDisplayName, &valor) == noErr,
           let texto = valor?.takeRetainedValue() as String?, !texto.isEmpty {
            return texto
        }
        return String(localized: "Equipo MIDI")
    }

    // MARK: - Hilo del reloj

    private func bucle() {
        defer { terminado.signal() }
        guard let link else { return }
        let estado = SesionLink.Estado()
        let capacidad = 8192
        let memoria = UnsafeMutableRawPointer.allocate(byteCount: capacidad, alignment: 16)
        defer { memoria.deallocate() }
        let lista = memoria.bindMemory(to: MIDIEventList.self, capacity: 1)
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        let ticksPorMicro = 1000 * Double(base.denom) / Double(max(1, base.numer))
        var ultimo: Int64?

        while true {
            let c = candado.withLock { c -> Compartido in
                let copia = c
                c.realinear = nil
                c.detenerYa = false
                return copia
            }
            let destinos = c.destinos
            if c.detenerYa {
                if !destinos.isEmpty { enviar([PlanificadorPulsos.alto], hora: 0, a: destinos, lista: lista, capacidad: capacidad) }
                candado.withLock { $0.enMarcha = false }
            }
            if c.cancelado { break }

            link.capturar(estado)
            let ahora = link.ahora
            let pares = link.pares
            var cambio = false
            if pares == 0, let t = c.tempoRespaldo, t > 20, t < 400, abs(estado.tempo - t) > 0.004 {
                estado.fijarTempo(t, desde: ahora)
                cambio = true
            }
            if pares == 0, let r = c.realinear {
                estado.forzar(tiempo: r.tiempo, enMicros: r.micros, cuanto: CalculoDisparo.tiemposPorCompas)
                cambio = true
            }
            if cambio {
                link.confirmar(estado)
                link.capturar(estado)
            }

            if c.enviar, !destinos.isEmpty {
                let adelanto = c.adelantoMicros
                let r = PlanificadorPulsos.planear(
                    desde: ahora + adelanto - 2000,
                    hasta: ahora + adelanto + Self.ventanaMicros,
                    ultimo: ultimo,
                    tiempoEn: { estado.tiempo(enMicros: $0, cuanto: CalculoDisparo.tiemposPorCompas) },
                    microsEn: { estado.micros(enTiempo: $0, cuanto: CalculoDisparo.tiemposPorCompas) },
                    disparo: c.disparo, enMarcha: c.enMarcha)
                ultimo = r.ultimo
                if !r.pulsos.isEmpty {
                    enviar(r.pulsos, adelanto: adelanto, ahora: ahora, ticksPorMicro: ticksPorMicro,
                           a: destinos, lista: lista, capacidad: capacidad)
                }
                if let orden = r.disparado {
                    candado.withLock {
                        // Solo si nadie cambió el disparo mientras tanto.
                        if $0.disparo?.pulso == c.disparo?.pulso, $0.disparo?.orden == orden { $0.disparo = nil }
                        $0.enMarcha = orden == .arrancar
                    }
                    alDisparar?(orden)
                }
            } else {
                ultimo = nil
            }

            let tempo = estado.tempo
            candado.withLock {
                $0.pares = pares
                $0.tempo = tempo
            }
            Thread.sleep(forTimeInterval: Self.intervaloHilo)
        }
    }

    private func enviar(_ pulsos: [PulsoProgramado], adelanto: Int64, ahora: Int64, ticksPorMicro: Double,
                        a destinos: [MIDIEndpointRef], lista: UnsafeMutablePointer<MIDIEventList>, capacidad: Int) {
        var paquete = MIDIEventListInit(lista, ._1_0)
        for p in pulsos {
            let hora = max(ahora, p.micros - adelanto)
            let ticks = MIDITimeStamp(max(0, Double(hora) * ticksPorMicro))
            for m in p.mensajes {
                var palabra = Self.palabraUMP(m)
                let siguiente: UnsafeMutablePointer<MIDIEventPacket>? = MIDIEventListAdd(lista, capacidad, paquete, ticks, 1, &palabra)
                guard let siguiente else { break }
                paquete = siguiente
            }
        }
        for d in destinos { MIDISendEventList(puerto, d, lista) }
    }

    private func enviar(_ mensajes: [UInt8], hora: MIDITimeStamp, a destinos: [MIDIEndpointRef],
                        lista: UnsafeMutablePointer<MIDIEventList>, capacidad: Int) {
        var paquete = MIDIEventListInit(lista, ._1_0)
        for m in mensajes {
            var palabra = Self.palabraUMP(m)
            let siguiente: UnsafeMutablePointer<MIDIEventPacket>? = MIDIEventListAdd(lista, capacidad, paquete, hora, 1, &palabra)
            guard let siguiente else { break }
            paquete = siguiente
        }
        for d in destinos { MIDISendEventList(puerto, d, lista) }
    }

    /// Mensaje de tiempo real del sistema (F8, FA, FC...) en un paquete MIDI universal de 32 bits.
    static func palabraUMP(_ estado: UInt8) -> UInt32 {
        0x1000_0000 | (UInt32(estado) << 16)
    }
}
