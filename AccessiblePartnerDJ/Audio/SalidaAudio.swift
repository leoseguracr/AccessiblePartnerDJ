import AVFoundation
import CoreAudio
import os

/// Tonos cortos de la app.
enum TipoTono: Sendable, Equatable {
    case finPista
    case tempo
    case conectado
    case desconectado
    /// Cambio de sección (antes del nombre, si se dice).
    case seccion
    /// Primer tiempo de una frase nueva (cada 8 o 16 compases).
    case frase
    /// Cuenta regresiva en el último compás antes de la frase; el cuarto tiempo es más agudo.
    case cuenta(tiempo: Int)

    /// Frecuencias (Hz) de cada nota y duración total.
    var notas: [Double] {
        switch self {
        case .finPista: return [880, 1_174.7]
        case .tempo: return [660]
        case .conectado: return [523.3, 784]
        case .desconectado: return [784, 523.3]
        case .seccion: return [659.3, 987.8]
        case .frase: return [1_568]
        case .cuenta(let t): return [t >= 4 ? 1_318.5 : 1_046.5]
        }
    }

    var duracion: Double {
        switch self {
        case .finPista: return 0.28
        case .tempo: return 0.09
        case .conectado, .desconectado: return 0.24
        case .seccion: return 0.2
        case .frase: return 0.07
        case .cuenta: return 0.045
        }
    }
}

/// Qué está pasando con la salida de audio, para mostrarlo y anunciarlo.
enum EstadoSalida: Sendable, Equatable {
    case sinIniciar
    case lista(nombre: String)
    /// El dispositivo elegido no está: se usa la salida del sistema.
    case respaldo(pedido: String)
    case error(String)
}

/// Motor de audio persistente para los avisos: una voz y unos tonos, por el dispositivo elegido
/// (por ejemplo, los audífonos de monitor) o por la salida del sistema.
///
/// Todo el motor se maneja en su propia cola. Los búferes de la voz llegan desde el hilo del
/// sintetizador y se pasan a la cola envueltos.
final class SalidaAudio: @unchecked Sendable {

    private struct Bufer: @unchecked Sendable { let pcm: AVAudioPCMBuffer }

    private let cola = DispatchQueue(label: "com.leocomunicaciones.AccessiblePartnerDJ.audio", qos: .userInteractive)
    private let formato: AVAudioFormat

    // Solo dentro de `cola`.
    private let motor = AVAudioEngine()
    private let voz = AVAudioPlayerNode()
    private let tonos = AVAudioPlayerNode()
    private var uidPedido = ""
    private var observador: NSObjectProtocol?
    private var montado = false
    private var ultimoReinicio = Date.distantPast
    private var reintentosSeguidos = 0
    private let conversorVoz: ConversorVoz
    private var generacionConversor = 0
    private let registro = Logger(subsystem: "com.leocomunicaciones.AccessiblePartnerDJ", category: "audio")

    private let generacion = OSAllocatedUnfairLock(initialState: 0)
    private let alCambiarEstado: @MainActor @Sendable (EstadoSalida) -> Void

    init(alCambiarEstado: @escaping @MainActor @Sendable (EstadoSalida) -> Void) {
        self.alCambiarEstado = alCambiarEstado
        // Mono a 48 kHz: el mezclador del motor convierte a lo que use el dispositivo.
        formato = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)
            ?? AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false)
            ?? AVAudioFormat()
        conversorVoz = ConversorVoz(destino: formato)
    }

    // MARK: - Configuración

    /// Elige el dispositivo de salida (vacío = el del sistema) y deja el motor listo.
    func configurar(uid: String) {
        cola.async { [self] in
            uidPedido = uid
            montarSiHaceFalta()
            reiniciar()
        }
    }

    /// Detiene el motor; se usa al salir.
    func detenerYEsperar() {
        cola.sync {
            if let observador { NotificationCenter.default.removeObserver(observador) }
            observador = nil
            voz.stop()
            tonos.stop()
            motor.stop()
        }
    }

    // MARK: - Voz

    /// Empieza un anuncio nuevo y devuelve su número. Los búferes de anuncios viejos se ignoran.
    func nuevaGeneracion() -> Int {
        generacion.withLock { g in g += 1; return g }
    }

    private func generacionActual() -> Int { generacion.withLock { $0 } }

    /// Agrega un trozo de voz (o un tono) al anuncio en curso.
    ///
    /// La conversión al formato del motor se hace en la cola, con un solo conversor por anuncio:
    /// el conversor de frecuencia guarda unas muestras de cada trozo para el siguiente, y con un
    /// conversor nuevo por trozo esas muestras se perdían y la voz sonaba sucia, con chasquidos.
    func encolarVoz(_ bufer: AVAudioPCMBuffer, generacion g: Int, volumen: Float, lado: Float = 0) {
        guard g == generacionActual(), bufer.frameLength > 0,
              let copia = Self.copiar(bufer) else { return }
        let caja = Bufer(pcm: copia)
        cola.async { [self] in
            guard g == generacionActual() else { return }
            if generacionConversor != g {
                conversorVoz.reiniciar()
                generacionConversor = g
            }
            guard let convertido = conversorVoz.convertir(caja.pcm), asegurarMotor() else { return }
            voz.volume = volumen
            voz.pan = min(1, max(-1, lado))
            voz.scheduleBuffer(convertido, completionHandler: nil)
            if !voz.isPlaying { voz.play() }
        }
    }

    func encolarTonoEnVoz(_ tipo: TipoTono, generacion g: Int, volumen: Float, lado: Float = 0) {
        guard let b = Self.crearTono(tipo, formato: formato) else { return }
        encolarVoz(b, generacion: g, volumen: volumen, lado: lado)
    }

    /// Marca el final del anuncio: `alTerminar` se llama en el actor principal cuando terminó de sonar.
    func cerrarVoz(generacion g: Int, alTerminar: @escaping @MainActor @Sendable () -> Void) {
        cola.async { [self] in
            guard g == generacionActual(), asegurarMotor(),
                  let silencio = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: 480) else {
                Task { @MainActor in alTerminar() }
                return
            }
            // Lo último que quedó dentro del conversor, para que el final de la frase no se corte.
            if generacionConversor == g, let cola = conversorVoz.vaciar() {
                voz.scheduleBuffer(cola, completionHandler: nil)
            }
            generacionConversor = 0
            silencio.frameLength = 480
            voz.scheduleBuffer(silencio, completionCallbackType: .dataPlayedBack) { _ in
                Task { @MainActor in alTerminar() }
            }
            if !voz.isPlaying { voz.play() }
        }
    }

    /// Corta la voz en curso (por ejemplo, porque llega un aviso más importante).
    func detenerVoz() {
        _ = nuevaGeneracion()
        cola.async { [self] in
            voz.stop()
        }
    }

    // MARK: - Tonos sueltos (independientes de la voz)

    func tono(_ tipo: TipoTono, volumen: Float) {
        guard let b = Self.crearTono(tipo, formato: formato) else { return }
        let caja = Bufer(pcm: b)
        cola.async { [self] in
            guard asegurarMotor() else { return }
            tonos.volume = volumen
            tonos.scheduleBuffer(caja.pcm, completionHandler: nil)
            if !tonos.isPlaying { tonos.play() }
        }
    }

    // MARK: - Motor (dentro de la cola)

    private func montarSiHaceFalta() {
        guard !montado else { return }
        montado = true
        motor.attach(voz)
        motor.attach(tonos)
        conectar()
        observador = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: motor, queue: nil
        ) { [weak self] _ in
            // Cambió el dispositivo (se desconectaron los audífonos, cambió la salida del sistema...).
            guard let self else { return }
            self.cola.async {
                // Reiniciar el motor también provoca este aviso: se ignora el que llega justo después
                // de un reinicio propio, para no entrar en un ciclo sin fin.
                // Si el motor quedó detenido se reinicia, pero con un tope de reintentos seguidos.
                let reciente = Date().timeIntervalSince(self.ultimoReinicio) <= 1
                if reciente {
                    guard !self.motor.isRunning, self.reintentosSeguidos < 3 else { return }
                    self.reintentosSeguidos += 1
                } else {
                    self.reintentosSeguidos = 0
                }
                self.registro.notice("Cambió la configuración de audio; se reinicia el motor")
                self.reiniciar()
            }
        }
    }

    private func conectar() {
        motor.connect(voz, to: motor.mainMixerNode, format: formato)
        motor.connect(tonos, to: motor.mainMixerNode, format: formato)
    }

    private func reiniciar() {
        defer { ultimoReinicio = Date() }
        voz.stop()
        tonos.stop()
        motor.stop()

        var estado: EstadoSalida
        if let elegido = DispositivosAudio.dispositivo(uid: uidPedido) {
            if fijarDispositivo(elegido.id) {
                estado = .lista(nombre: elegido.nombre)
            } else {
                _ = fijarDispositivo(Self.dispositivoDelSistema())
                estado = .respaldo(pedido: elegido.nombre)
            }
        } else {
            _ = fijarDispositivo(Self.dispositivoDelSistema())
            estado = uidPedido.isEmpty ? .lista(nombre: String(localized: "Salida del sistema")) : .respaldo(pedido: uidPedido)
        }

        conectar()
        motor.prepare()
        do {
            try motor.start()
        } catch {
            // Último intento: la salida del sistema.
            motor.stop()
            _ = fijarDispositivo(Self.dispositivoDelSistema())
            conectar()
            do {
                try motor.start()
                if case .lista = estado, !uidPedido.isEmpty {
                    estado = .respaldo(pedido: uidPedido)
                }
            } catch {
                estado = .error(error.localizedDescription)
            }
        }
        registro.notice("Motor de audio: \(String(describing: estado), privacy: .public)")
        let aviso = alCambiarEstado
        let final = estado
        Task { @MainActor in aviso(final) }
    }

    @discardableResult
    private func asegurarMotor() -> Bool {
        if !montado { montarSiHaceFalta() }
        if motor.isRunning { return true }
        reiniciar()
        return motor.isRunning
    }

    private func fijarDispositivo(_ id: AudioDeviceID?) -> Bool {
        guard let id, id != kAudioObjectUnknown else { return false }
        do {
            try motor.outputNode.auAudioUnit.setDeviceID(id)
            return true
        } catch {
            return false
        }
    }

    private static func dispositivoDelSistema() -> AudioDeviceID? {
        var direccion = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var id = AudioDeviceID(0)
        var tamano = UInt32(MemoryLayout<AudioDeviceID>.size)
        let estado = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &direccion, 0, nil, &tamano, &id)
        return estado == noErr && id != kAudioObjectUnknown ? id : nil
    }

    // MARK: - Búferes

    /// Copia un búfer del sintetizador para pasarlo a la cola sin depender de que no lo reutilice.
    private static func copiar(_ b: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let c = AVAudioPCMBuffer(pcmFormat: b.format, frameCapacity: b.frameLength) else { return nil }
        c.frameLength = b.frameLength
        let origen = b.audioBufferList
        let destino = c.mutableAudioBufferList
        let n = min(Int(origen.pointee.mNumberBuffers), Int(destino.pointee.mNumberBuffers))
        let listaOrigen = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: origen))
        let listaDestino = UnsafeMutableAudioBufferListPointer(destino)
        for i in 0..<n {
            guard let o = listaOrigen[i].mData, let d = listaDestino[i].mData else { return nil }
            memcpy(d, o, Int(min(listaOrigen[i].mDataByteSize, listaDestino[i].mDataByteSize)))
        }
        return c
    }

    static func crearTono(_ tipo: TipoTono, formato: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sr = formato.sampleRate
        let dur = tipo.duracion
        let cuadros = AVAudioFrameCount(sr * dur)
        guard cuadros > 0, let b = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: cuadros),
              let canal = b.floatChannelData?[0] else { return nil }
        b.frameLength = cuadros
        let notas = tipo.notas
        let porNota = dur / Double(max(1, notas.count))
        for i in 0..<Int(cuadros) {
            let t = Double(i) / sr
            let indice = min(notas.count - 1, Int(t / porNota))
            let tLocal = t - Double(indice) * porNota
            // Ataque y caída suaves en cada nota, para que no haga clic.
            let envolvente = min(1.0, min(tLocal, porNota - tLocal) * 60.0)
            canal[i] = Float(sin(2.0 * .pi * notas[indice] * t) * max(0, envolvente) * 0.5)
        }
        return b
    }
}
