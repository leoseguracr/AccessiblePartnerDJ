import Foundation

/// Qué hacen los equipos MIDI en el momento del disparo.
enum OrdenEquipos: Sendable, Equatable {
    case arrancar, detener
}

/// En qué momento arrancan o se detienen los equipos MIDI.
enum MomentoDisparo: String, CaseIterable, Identifiable, Sendable {
    case tiempo, compas, frase
    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .tiempo: return String(localized: "En el siguiente tiempo")
        case .compas: return String(localized: "En el siguiente compás")
        case .frase: return String(localized: "En la siguiente frase")
        }
    }

    /// Cuántos tiempos (negras) mide la cuadrícula del momento.
    var cuanto: Double { self == .tiempo ? 1 : CalculoDisparo.tiemposPorCompas }
}

/// Lo que se sabe de djay en este momento, del disco que más se oye.
struct PosicionDjay: Sendable, Equatable {
    /// Posición en compases, con fracción (djay numera los compases desde 1).
    var compas: Double
    var bpm: Double
    /// Compases que faltan para la próxima frase, si ya se conoce dónde empiezan las frases.
    var compasesHastaFrase: Double?
}

/// Cuándo se dispara la orden, en la línea de tiempo de Link.
struct PlanDisparo: Sendable, Equatable {
    /// Tiempo (negra) de Link en que se dispara. Múltiplo de 4 para compás y frase.
    var tiempo: Double
    /// Si no es nulo, antes del disparo la línea de tiempo propia se mueve para que `tiempo`
    /// caiga a esta hora (microsegundos de Link). Solo sin otras apps en la sesión de Link.
    var realinearEn: Int64?
    /// El momento que de verdad se usó (la frase pasa a compás si todavía no se conoce).
    var momento: MomentoDisparo
    /// Tiempos que faltan desde ahora.
    var tiemposFaltantes: Double

    /// El pulso de reloj (24 por negra) del disparo.
    var pulso: Int64 { Int64((tiempo * 24).rounded()) }

    var compasesFaltantes: Int {
        max(1, Int((tiemposFaltantes / CalculoDisparo.tiemposPorCompas).rounded(.up)))
    }
}

/// Calcula el momento exacto del disparo. Funciones puras, sin estado, para poder probarlas.
enum CalculoDisparo {

    static let tiemposPorCompas: Double = 4
    /// Margen mínimo antes del disparo, para que el hilo del reloj alcance a programarlo.
    static let margenSegundos: Double = 0.06

    /// Planea el disparo.
    /// - Parameters:
    ///   - tiempoAhora: tiempo de Link ahora, con cuanto 4.
    ///   - compartido: hay otras apps en la sesión de Link (por ejemplo djay): manda su cuadrícula.
    ///   - djay: posición del disco que más se oye, si suena.
    static func planear(momento: MomentoDisparo, orden: OrdenEquipos, tiempoAhora: Double, ahoraMicros: Int64,
                        tempoLink: Double, compartido: Bool, djay: PosicionDjay?, compasesFrase: Int) -> PlanDisparo {
        let frase = Double(max(1, compasesFrase)) * tiemposPorCompas
        var real = momento
        var hastaDjay: Double?
        if let p = djay, p.bpm > 20 {
            let margen = margenSegundos * p.bpm / 60
            hastaDjay = tiemposHasta(momento, djay: p, margen: margen, compasesFrase: compasesFrase)
            if hastaDjay == nil {
                real = .compas
                hastaDjay = tiemposHasta(.compas, djay: p, margen: margen, compasesFrase: compasesFrase)
            }
        } else if momento == .frase {
            real = .compas
        }

        // Solos en Link y arrancando: la cuadrícula propia se alinea con el compás de djay.
        if !compartido, orden == .arrancar, let p = djay, p.bpm > 20, let h = hastaDjay {
            let objetivo = siguienteMultiplo(tiempoAhora + h, de: real.cuanto)
            let micros = ahoraMicros + Int64((h * 60 / p.bpm * 1_000_000).rounded())
            return PlanDisparo(tiempo: objetivo, realinearEn: micros, momento: real, tiemposFaltantes: h)
        }

        // Cuadrícula de Link (la de djay si está en la sesión).
        let margen = margenSegundos * max(20, tempoLink) / 60
        var objetivo: Double
        if real == .frase, let h = hastaDjay {
            // La posición de djay por OSC llega con unos milisegundos de atraso: se ajusta al compás más cercano.
            objetivo = ((tiempoAhora + h) / tiemposPorCompas).rounded() * tiemposPorCompas
            while objetivo < tiempoAhora + margen { objetivo += frase }
        } else {
            objetivo = siguienteMultiplo(tiempoAhora + margen, de: real.cuanto)
        }
        return PlanDisparo(tiempo: objetivo, realinearEn: nil, momento: real, tiemposFaltantes: objetivo - tiempoAhora)
    }

    /// Tiempos que faltan, según djay, hasta el momento elegido (al menos `margen`).
    /// Nulo para la frase si todavía no se sabe dónde empiezan las frases.
    static func tiemposHasta(_ momento: MomentoDisparo, djay p: PosicionDjay, margen: Double, compasesFrase: Int) -> Double? {
        let frase = Double(max(1, compasesFrase)) * tiemposPorCompas
        switch momento {
        case .tiempo:
            let pos = p.compas * tiemposPorCompas
            var hasta = pos.rounded(.up) - pos
            while hasta < margen { hasta += 1 }
            return hasta
        case .compas:
            var hasta = (p.compas.rounded(.up) - p.compas) * tiemposPorCompas
            while hasta < margen { hasta += tiemposPorCompas }
            return hasta
        case .frase:
            guard let c = p.compasesHastaFrase, c.isFinite, c >= 0 else { return nil }
            var hasta = c * tiemposPorCompas
            while hasta < margen { hasta += frase }
            return hasta
        }
    }

    static func siguienteMultiplo(_ x: Double, de q: Double) -> Double {
        guard q > 0 else { return x }
        return (x / q).rounded(.up) * q
    }

    /// Lo que se dice al armar el disparo.
    static func avisoArmado(_ orden: OrdenEquipos, plan: PlanDisparo, pedido: MomentoDisparo) -> String {
        let verbo = orden == .arrancar ? String(localized: "Arranca") : String(localized: "Se detiene")
        var texto: String
        switch plan.momento {
        case .tiempo: texto = String(localized: "\(verbo) en el siguiente tiempo")
        case .compas: texto = String(localized: "\(verbo) en el siguiente compás")
        case .frase:
            let n = plan.compasesFaltantes
            texto = n <= 1 ? String(localized: "\(verbo) en la próxima frase, en el siguiente compás")
                           : String(localized: "\(verbo) en la próxima frase, en \(n) compases")
        }
        if pedido == .frase, plan.momento != .frase {
            texto = String(localized: "Todavía no hubo un cambio de sección para contar las frases. ") + texto
        }
        return texto + "."
    }
}
