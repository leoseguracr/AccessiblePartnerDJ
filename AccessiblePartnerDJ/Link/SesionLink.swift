import Foundation

/// Envoltorio mínimo de Ableton Link (interfaz en C `abl_link`).
///
/// Las funciones de Link que se usan aquí son seguras entre hilos según su documentación:
/// activar, contar pares, leer el reloj y capturar o confirmar el estado "de app". Cada hilo usa
/// su propio `Estado`. Por eso la clase se marca `@unchecked Sendable`.
/// El dueño debe detener cualquier hilo que la use antes de soltarla (Link se destruye en `deinit`).
final class SesionLink: @unchecked Sendable {

    private let link: abl_link

    init(tempo: Double = 120) {
        link = abl_link_create(tempo)
    }

    deinit {
        abl_link_enable(link, false)
        abl_link_destroy(link)
    }

    var activo: Bool { abl_link_is_enabled(link) }

    func activar(_ si: Bool) {
        guard abl_link_is_enabled(link) != si else { return }
        abl_link_enable(link, si)
    }

    /// Cuántas otras apps (djay, Ableton Live...) están en la sesión de Link.
    var pares: Int { Int(abl_link_num_peers(link)) }

    /// Hora del reloj de Link en microsegundos (el mismo reloj del sistema que usa CoreMIDI).
    var ahora: Int64 { abl_link_clock_micros(link) }

    /// Una instantánea de la línea de tiempo de Link. No se comparte entre hilos.
    final class Estado {
        fileprivate let s: abl_link_session_state
        init() { s = abl_link_create_session_state() }
        deinit { abl_link_destroy_session_state(s) }

        var tempo: Double { abl_link_tempo(s) }

        func tiempo(enMicros t: Int64, cuanto: Double) -> Double {
            abl_link_beat_at_time(s, t, cuanto)
        }

        func micros(enTiempo beat: Double, cuanto: Double) -> Int64 {
            abl_link_time_at_beat(s, beat, cuanto)
        }

        func fijarTempo(_ bpm: Double, desde t: Int64) {
            abl_link_set_tempo(s, bpm, t)
        }

        /// Hace que `beat` caiga en la hora `t`. Solo se usa sin otras apps en la sesión.
        func forzar(tiempo beat: Double, enMicros t: Int64, cuanto: Double) {
            abl_link_force_beat_at_time(s, beat, t, cuanto)
        }
    }

    func capturar(_ e: Estado) { abl_link_capture_app_session_state(link, e.s) }
    func confirmar(_ e: Estado) { abl_link_commit_app_session_state(link, e.s) }
}
