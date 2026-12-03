import AVFoundation
import Observation
import os

/// Un aviso que la app quiere decir.
struct Anuncio: Sendable, Equatable {
    enum Prioridad: Int, Sendable, Comparable {
        case consulta = 0
        case informativa = 1
        case seccion = 2
        case tempo = 3
        case finPista = 4

        static func < (a: Prioridad, b: Prioridad) -> Bool { a.rawValue < b.rawValue }
    }

    var texto: String?
    var tono: TipoTono?
    /// Avisos con la misma categoría se reemplazan (por ejemplo, el tempo del mismo disco).
    var categoria: String
    var prioridad: Prioridad
    /// Si llega a esta hora sin haber empezado a sonar, ya no vale y se descarta
    /// (un cambio de sección dicho ocho segundos tarde confunde más de lo que ayuda).
    var vence: Date? = nil
    /// De −1 (izquierda) a 1 (derecha); 0 es al centro.
    var lado: Float = 0
}

/// Ordena y dice los avisos: uno a la vez, los más importantes primero, y sin repetir
/// avisos viejos que ya no valen (un tempo nuevo reemplaza al anterior del mismo disco).
@MainActor
@Observable
final class Anunciador {

    @ObservationIgnored private let salida: SalidaAudio
    @ObservationIgnored private let ajustes: Ajustes
    @ObservationIgnored private let sintetizador = AVSpeechSynthesizer()
    @ObservationIgnored private let registro = Logger(subsystem: "com.leocomunicaciones.AccessiblePartnerDJ", category: "anuncios")

    @ObservationIgnored private var pendientes: [Anuncio] = []
    @ObservationIgnored private var actual: (anuncio: Anuncio, generacion: Int)?
    @ObservationIgnored private var vigilante: Task<Void, Never>?

    /// El último texto dicho, para mostrarlo (y para las pruebas).
    private(set) var ultimoTexto = ""

    /// Si es falso no se dice nada (por ejemplo, durante las pruebas automatizadas).
    @ObservationIgnored var habilitado = true

    init(salida: SalidaAudio, ajustes: Ajustes) {
        self.salida = salida
        self.ajustes = ajustes
    }

    func decir(_ anuncio: Anuncio) {
        guard habilitado, anuncio.texto != nil || anuncio.tono != nil else { return }
        pendientes.removeAll { $0.categoria == anuncio.categoria }

        if let a = actual {
            if a.anuncio.categoria == anuncio.categoria || anuncio.prioridad > a.anuncio.prioridad {
                // El nuevo reemplaza o es más importante: se corta el que suena.
                cortarActual()
            }
        }
        // Inserta respetando la prioridad y el orden de llegada.
        let posicion = pendientes.firstIndex { $0.prioridad < anuncio.prioridad } ?? pendientes.endIndex
        pendientes.insert(anuncio, at: posicion)
        siguiente()
    }

    /// Un tono suelto, fuera de la cola de avisos: suena al instante y no corta la voz
    /// (los beeps de frase y la cuenta regresiva, que deben caer justo en el tiempo).
    func tono(_ tipo: TipoTono) {
        guard habilitado else { return }
        registro.debug("Tono: \(String(describing: tipo), privacy: .public)")
        salida.tono(tipo, volumen: Float(ajustes.volumen))
    }

    /// Quita un aviso que aún no suena (por ejemplo, el tempo viejo de un disco que ahora se dice junto con otro).
    func quitarPendiente(categoria: String) {
        pendientes.removeAll { $0.categoria == categoria }
    }

    /// Corta todo lo que suena y lo pendiente.
    func callar() {
        pendientes.removeAll()
        cortarActual()
    }

    // MARK: - Interno

    private func cortarActual() {
        guard actual != nil else { return }
        actual = nil
        vigilante?.cancel()
        vigilante = nil
        sintetizador.stopSpeaking(at: .immediate)
        salida.detenerVoz()
    }

    private func siguiente() {
        guard actual == nil else { return }
        let ahora = Date()
        pendientes.removeAll { anuncio in
            guard let vence = anuncio.vence, vence < ahora else { return false }
            registro.notice("Aviso vencido [\(anuncio.categoria, privacy: .public)]: \(anuncio.texto ?? "", privacy: .public)")
            return true
        }
        guard !pendientes.isEmpty else { return }
        let anuncio = pendientes.removeFirst()
        let g = salida.nuevaGeneracion()
        actual = (anuncio, g)
        ultimoTexto = anuncio.texto ?? ultimoTexto
        registro.notice("Aviso [\(anuncio.categoria, privacy: .public)]: \(anuncio.texto ?? "(solo tono)", privacy: .public)")
        let volumen = Float(ajustes.volumen)
        let salida = self.salida

        if let tono = anuncio.tono {
            salida.encolarTonoEnVoz(tono, generacion: g, volumen: volumen, lado: anuncio.lado)
        }

        let alTerminar: @MainActor @Sendable () -> Void = { [weak self] in self?.termino(g) }

        if let texto = anuncio.texto, !texto.isEmpty {
            let u = AVSpeechUtterance(string: texto)
            u.voice = voz()
            u.rate = Float(ajustes.velocidadVoz)
            u.volume = 1
            sintetizador.write(u) { bufer in
                guard let pcm = bufer as? AVAudioPCMBuffer else { return }
                if pcm.frameLength == 0 {
                    salida.cerrarVoz(generacion: g, alTerminar: alTerminar)
                } else {
                    salida.encolarVoz(pcm, generacion: g, volumen: volumen, lado: anuncio.lado)
                }
            }
        } else {
            salida.cerrarVoz(generacion: g, alTerminar: alTerminar)
        }

        // Vigilante: si algo se traba, el anuncio no bloquea los siguientes.
        vigilante = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled else { return }
            self?.termino(g, forzado: true)
        }
    }

    private func termino(_ g: Int, forzado: Bool = false) {
        guard let a = actual, a.generacion == g else { return }
        if forzado {
            sintetizador.stopSpeaking(at: .immediate)
            salida.detenerVoz()
        }
        actual = nil
        vigilante?.cancel()
        vigilante = nil
        siguiente()
    }

    private func voz() -> AVSpeechSynthesisVoice? {
        if !ajustes.vozIdentificador.isEmpty, let v = AVSpeechSynthesisVoice(identifier: ajustes.vozIdentificador) {
            return v
        }
        return AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
    }
}
