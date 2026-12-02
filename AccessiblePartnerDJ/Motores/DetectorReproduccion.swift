import Foundation

/// Sabe si un disco suena mirando si avanza su posición, que djay envía sin parar por OSC.
/// djay solo envía "playing" cuando cambia: si la app se abre con un disco ya sonando, ese dato
/// no llega. La posición sí, así que esta es la forma fiable. Es lógica pura, con el reloj inyectado.
struct DetectorReproduccion {

    /// Cuánto puede pasar sin avanzar antes de considerar que el disco está en pausa.
    static let ventana: TimeInterval = 0.5

    private struct Seguimiento {
        var tiempo: Double
        var ultimoAvance: Date?
    }

    private var seguimiento: [Int: Seguimiento] = [:]

    mutating func actualizar(_ discos: inout [EstadoDisco], ahora: Date) {
        for i in discos.indices {
            let d = discos[i]
            var s = seguimiento[d.numero] ?? Seguimiento(tiempo: d.tiempo, ultimoAvance: nil)
            let avance = d.tiempo - s.tiempo
            // Un avance pequeño hacia adelante es reproducción; un salto grande es buscar en la canción.
            if avance > 0.002, avance < 1.5 { s.ultimoAvance = ahora }
            s.tiempo = d.tiempo
            seguimiento[d.numero] = s
            discos[i].sonando = s.ultimoAvance.map { ahora.timeIntervalSince($0) < Self.ventana } ?? false
        }
    }
}
