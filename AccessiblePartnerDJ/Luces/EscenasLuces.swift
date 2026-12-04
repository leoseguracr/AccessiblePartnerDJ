import Foundation

/// Escenas y efectos de luces que la app dispara por MIDI, y las escenas automáticas por sección.
/// Es lógica pura.
enum EscenasLuces {
    /// Cuántas escenas se pueden nombrar y disparar.
    static let cantidad = 8
    /// Nota MIDI de la escena 1; las demás siguen (36 a 43).
    static let notaPrimeraEscena: UInt8 = 36

    static func nota(escena: Int) -> UInt8? {
        guard (0..<cantidad).contains(escena) else { return nil }
        return notaPrimeraEscena + UInt8(escena)
    }

    static func nombrePorOmision(_ escena: Int) -> String { String(localized: "Escena \(escena + 1)") }
}

/// Efectos que se encienden y se apagan (en SoundSwitch suelen funcionar mientras se mantienen).
enum EfectoLuces: String, CaseIterable, Identifiable, Sendable {
    case estrobo, apagon, humo
    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .estrobo: return String(localized: "Estrobo")
        case .apagon: return String(localized: "Apagón")
        case .humo: return String(localized: "Humo")
        }
    }

    var nota: UInt8 {
        switch self {
        case .estrobo: return 48
        case .apagon: return 49
        case .humo: return 50
        }
    }
}

/// Secciones de djay que pueden disparar una escena sola.
enum SeccionLuces: String, CaseIterable, Identifiable, Sendable {
    case intro, groove, buildup, drop, breakdown, outro
    var id: String { rawValue }

    /// Como la escribe djay.
    var titulo: String {
        switch self {
        case .intro: return String(localized: "Intro")
        case .groove: return String(localized: "Groove")
        case .buildup: return String(localized: "Buildup")
        case .drop: return String(localized: "Drop")
        case .breakdown: return String(localized: "Breakdown")
        case .outro: return String(localized: "Outro")
        }
    }

    /// La sección que corresponde a un nombre de djay («Build Up», «drop»...), si es una de estas.
    static func de(_ nombre: String) -> SeccionLuces? {
        let clave = nombre.lowercased().filter { $0.isLetter }
        return SeccionLuces(rawValue: clave)
    }
}

/// Dispara la escena que corresponde cuando cambia la sección del disco que más se oye.
struct AutomataLuces: Sendable {
    private var ultimo: (disco: Int, seccion: SeccionLuces?)?

    /// Devuelve la escena a disparar, o nada si no cambió la sección o no tiene escena.
    mutating func revisar(principal: Int?, seccion: String, mapa: [SeccionLuces: Int]) -> Int? {
        guard let principal else {
            ultimo = nil
            return nil
        }
        let actual = SeccionLuces.de(seccion)
        if let u = ultimo, u.disco == principal, u.seccion == actual { return nil }
        ultimo = (principal, actual)
        guard let actual, let escena = mapa[actual], (0..<EscenasLuces.cantidad).contains(escena) else { return nil }
        return escena
    }

    mutating func reiniciar() { ultimo = nil }
}
