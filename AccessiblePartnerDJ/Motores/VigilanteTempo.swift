import Foundation

/// Decide cuándo avisar un cambio de tempo: espera a que la persona suelte el pitch
/// (sin cambios durante un rato) y solo avisa si el tempo cambió de verdad.
/// No avisa al cargar una canción. Es lógica pura, con el reloj inyectado.
struct VigilanteTempo {

    struct Configuracion: Equatable {
        var activo = true
        var espera: TimeInterval = 0.8
        var cambioMinimo: Double = 0.05
        var discos: Set<Int> = [1, 2, 3, 4]
    }

    struct Aviso: Equatable {
        let disco: Int
        let bpm: Double
    }

    private struct Seguimiento {
        var identidad = ""
        var ultimoBPM: Double = 0
        var ultimoCambio: Date = .distantPast
        var avisado: Double = 0
        var pendiente = false
    }

    private var seguimiento: [Int: Seguimiento] = [:]

    mutating func revisar(_ discos: [EstadoDisco], ahora: Date, configuracion c: Configuracion) -> [Aviso] {
        var avisos: [Aviso] = []
        for d in discos {
            var s = seguimiento[d.numero] ?? Seguimiento()
            defer { seguimiento[d.numero] = s }

            guard d.tieneCancion, d.bpm > 1 else {
                s = Seguimiento()
                continue
            }

            // Solo se completó un dato de la misma canción: se sigue con lo que se llevaba.
            if s.identidad != d.identidadCancion, s.avisado != 0, d.esLaMismaCancion(que: s.identidad) {
                s.identidad = d.identidadCancion
            }
            // Canción nueva (o primera lectura): se toma su tempo como punto de partida, sin avisar.
            if s.identidad != d.identidadCancion || s.avisado == 0 {
                s = Seguimiento(identidad: d.identidadCancion, ultimoBPM: d.bpm,
                                ultimoCambio: ahora, avisado: d.bpm, pendiente: false)
                continue
            }

            if abs(d.bpm - s.ultimoBPM) > 0.0005 {
                s.ultimoBPM = d.bpm
                s.ultimoCambio = ahora
                s.pendiente = true
            }

            guard s.pendiente, ahora.timeIntervalSince(s.ultimoCambio) >= c.espera else { continue }
            s.pendiente = false

            // Volvió al mismo tempo (por ejemplo, tras empujar el plato): no hay nada que decir.
            guard abs(d.bpm - s.avisado) >= c.cambioMinimo else { continue }
            s.avisado = d.bpm
            if c.activo, c.discos.contains(d.numero) {
                avisos.append(Aviso(disco: d.numero, bpm: d.bpm))
            }
        }
        return avisos
    }
}
