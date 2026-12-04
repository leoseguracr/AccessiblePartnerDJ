import Foundation

/// Avisa los cambios de sección (Drop, Breakdown...), el primer tiempo de cada frase y una cuenta
/// regresiva opcional en el último compás antes de la frase.
///
/// Lo que djay envía (comprobado con djay Pro 6 real):
/// - `segment/type` y `segment/upcomingType` llegan solo cuando cambian, justo en el tiempo 1 del
///   compás en que empieza la sección. No dicen cuándo termina.
/// - Las secciones duran múltiplos de 8 compases, pero la cuadrícula no empieza en el compás 1. Por eso
///   las frases se cuentan desde el último cambio de sección natural, no con compás % 8.
/// - Al saltar o mover la posición, también en pausa, llegan cambios en ráfaga: solo se avisa con el
///   disco sonando y la posición avanzando sin saltos.
struct VigilanteSecciones {

    struct Configuracion: Sendable, Equatable {
        var secciones: Bool
        var frases: Bool
        var compasesFrase: Int
        var cuenta: Bool
        /// Solo el disco que más se oye; si no, todos los que suenan.
        var soloPrincipal: Bool
        var discos: Set<Int>
    }

    enum Evento: Sendable, Equatable {
        case seccion(disco: Int, tipo: String, siguiente: String)
        case frase(disco: Int)
        case cuenta(disco: Int, tiempo: Int)
    }

    private struct Pista {
        var identidad = ""
        var seccion = ""
        /// Compás donde empezó la última sección natural: el punto de partida de las frases.
        var inicio: Int?
        var ultimoTiempo: Double?
        var ultimaHora: Date?
        var ultimoSalto = Date.distantPast
        var ultimaFrase: Int?
        var ultimaCuenta: (compas: Int, tiempo: Int)?
        /// Beep de frase en espera de una vuelta: djay manda la sección nueva justo después del compás,
        /// y si llega, suena solo el tono de sección (si no, sonaban los dos encimados).
        var frasePendiente = false
        /// Nivel suavizado en dB, para elegir el disco que más se oye.
        var nivel: Double = -120
    }

    private var pistas: [Int: Pista] = [:]
    private(set) var principal: Int?
    private var candidato: (disco: Int, desde: Date)?

    /// Margen sin saltos que hace falta para fiarse de un cambio de sección.
    static let calma: TimeInterval = 0.5

    mutating func revisar(_ discos: [EstadoDisco], ahora: Date, configuracion c: Configuracion) -> [Evento] {
        actualizarNiveles(discos)
        elegirPrincipal(discos, ahora: ahora, configuracion: c)

        var eventos: [Evento] = []
        for d in discos {
            var p = pistas[d.numero] ?? Pista()
            defer { pistas[d.numero] = p }

            // Solo se completó un dato de la misma canción: no es una canción nueva.
            if d.identidadCancion != p.identidad, d.esLaMismaCancion(que: p.identidad) {
                p.identidad = d.identidadCancion
            }
            // Canción nueva: se olvida todo, y su primera sección se toma sin avisar.
            if d.identidadCancion != p.identidad {
                let nivel = p.nivel
                p = Pista()
                p.identidad = d.identidadCancion
                p.seccion = d.seccion
                p.nivel = nivel
            }

            // ¿La posición avanzó con normalidad desde la vuelta anterior?
            if let t0 = p.ultimoTiempo, let h0 = p.ultimaHora {
                let dt = d.tiempo - t0
                let dh = max(0, ahora.timeIntervalSince(h0))
                if dt < -0.05 || dt > dh * 2 + 0.25 { p.ultimoSalto = ahora }
            }
            p.ultimoTiempo = d.tiempo
            p.ultimaHora = ahora
            let fluido = d.sonando && ahora.timeIntervalSince(p.ultimoSalto) >= Self.calma
            let permitido = c.discos.contains(d.numero) && (!c.soloPrincipal || principal == d.numero)

            let compas = Int(d.compas.rounded(.down))
            let tiempo = Int(d.tiempoDelCompas.rounded(.down))
            var huboSeccion = false
            let fraseEnEspera = p.frasePendiente
            p.frasePendiente = false

            if d.seccion != p.seccion {
                p.seccion = d.seccion
                // Natural: suena sin saltos y llega en el tiempo 1 del compás.
                if fluido, tiempo == 1, !d.seccion.isEmpty {
                    p.inicio = compas
                    p.ultimaFrase = compas
                    huboSeccion = true
                    if c.secciones, permitido {
                        eventos.append(.seccion(disco: d.numero, tipo: d.seccion, siguiente: d.seccionSiguiente))
                    }
                }
            }

            if fraseEnEspera, !huboSeccion, c.frases, permitido, fluido {
                eventos.append(.frase(disco: d.numero))
            }

            guard c.frases, permitido, fluido, !huboSeccion, let inicio = p.inicio, compas >= 1 else { continue }
            let n = max(1, c.compasesFrase)
            let relativo = ((compas - inicio) % n + n) % n

            if relativo == 0, tiempo == 1, p.ultimaFrase != compas {
                p.ultimaFrase = compas
                p.frasePendiente = true
            } else if c.cuenta, relativo == n - 1, (1...4).contains(tiempo),
                      p.ultimaCuenta.map({ $0.compas != compas || $0.tiempo != tiempo }) ?? true {
                p.ultimaCuenta = (compas, tiempo)
                eventos.append(.cuenta(disco: d.numero, tiempo: tiempo))
            }
        }
        return eventos
    }

    /// Compases que faltan para el primer tiempo de la próxima frase del disco, desde `posicion`
    /// (compases con fracción). Nulo si todavía no hubo un cambio de sección en la canción, que es
    /// desde donde se cuentan las frases.
    func compasesHastaFrase(de disco: Int, posicion: Double, compasesFrase: Int) -> Double? {
        guard let inicio = pistas[disco]?.inicio, posicion.isFinite else { return nil }
        let n = Double(max(1, compasesFrase))
        var relativo = (posicion - Double(inicio)).truncatingRemainder(dividingBy: n)
        if relativo < 0 { relativo += n }
        return n - relativo
    }

    /// La sección conocida de un disco (vacía si djay aún no la envió).
    func seccion(de disco: Int) -> String { pistas[disco]?.seccion ?? "" }

    // MARK: - Disco que más se oye

    /// Nivel que se oye: el medidor del canal, bajado según el fader del disco (el de la mezcladora
    /// externa si se conoce) y el crossfader.
    static func nivelAudible(_ d: EstadoDisco) -> Double {
        guard d.sonando else { return -120 }
        let fader = d.faderEfectivo * min(1, max(0, d.gananciaCrossfader))
        guard fader > 0.001 else { return -120 }
        return max(-120, d.nivel) + 20 * log10(fader)
    }

    private mutating func actualizarNiveles(_ discos: [EstadoDisco]) {
        for d in discos {
            var p = pistas[d.numero] ?? Pista()
            // Suavizado de unos 300 ms a 30 vueltas por segundo.
            p.nivel += (Self.nivelAudible(d) - p.nivel) * 0.1
            pistas[d.numero] = p
        }
    }

    /// El disco que más se oye cambia solo si otro lo supera por 3 dB durante 1,5 segundos, o si
    /// el actual deja de sonar: así no salta de uno a otro en medio de una mezcla pareja.
    private mutating func elegirPrincipal(_ discos: [EstadoDisco], ahora: Date, configuracion c: Configuracion) {
        let sonando = discos.filter { $0.sonando && c.discos.contains($0.numero) }
        guard !sonando.isEmpty else {
            principal = nil
            candidato = nil
            return
        }
        let niveles = pistas.mapValues(\.nivel)
        let nivel = { (n: Int) -> Double in niveles[n] ?? -120 }
        guard let mejor = sonando.max(by: { nivel($0.numero) < nivel($1.numero) })?.numero else { return }
        guard let actual = principal, sonando.contains(where: { $0.numero == actual }) else {
            principal = mejor
            candidato = nil
            return
        }
        guard mejor != actual, nivel(mejor) > nivel(actual) + 3 else {
            candidato = nil
            return
        }
        if let cand = candidato, cand.disco == mejor {
            if ahora.timeIntervalSince(cand.desde) >= 1.5 {
                principal = mejor
                candidato = nil
            }
        } else {
            candidato = (mejor, ahora)
        }
    }
}
