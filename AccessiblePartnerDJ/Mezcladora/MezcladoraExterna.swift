import Foundation

/// Un control MIDI de un equipo: un fader o una perilla que manda mensajes de control (CC).
struct ControlMIDI: Hashable, Sendable {
    /// Nombre del equipo, como lo muestra macOS (por ejemplo, «XONE:96»).
    let fuente: String
    /// Canal MIDI, de 1 a 16.
    let canal: Int
    /// Número de control, de 0 a 127.
    let numero: Int

    /// Texto para guardarlo en los ajustes.
    var codificado: String { "\(fuente)\t\(canal)\t\(numero)" }

    init(fuente: String, canal: Int, numero: Int) {
        self.fuente = fuente
        self.canal = canal
        self.numero = numero
    }

    init?(codificado: String) {
        let partes = codificado.split(separator: "\t", omittingEmptySubsequences: false)
        guard partes.count == 3, !partes[0].isEmpty,
              let c = Int(partes[1]), (1...16).contains(c),
              let n = Int(partes[2]), (0...127).contains(n) else { return nil }
        fuente = String(partes[0])
        canal = c
        numero = n
    }

    /// Cómo lo dice la app: «XONE:96, control 3 del canal 16».
    var descripcion: String { String(localized: "\(fuente), control \(numero) del canal \(canal)") }
}

/// Lo que la app aprende de la mezcladora externa.
enum ObjetivoMezcla: String, CaseIterable, Identifiable, Sendable {
    case fader1, fader2, fader3, fader4, crossfader
    var id: String { rawValue }

    /// Número de disco del fader, o nil para el crossfader.
    var disco: Int? {
        switch self {
        case .fader1: return 1
        case .fader2: return 2
        case .fader3: return 3
        case .fader4: return 4
        case .crossfader: return nil
        }
    }

    static func fader(_ disco: Int) -> ObjetivoMezcla? {
        allCases.first { $0.disco == disco }
    }

    var titulo: String {
        if let n = disco { return String(localized: "Fader del \(Formato.nombreDisco(n))") }
        return String(localized: "Crossfader")
    }
}

/// Dónde se hace la mezcla.
enum ModoMezcla: String, CaseIterable, Identifiable, Sendable {
    /// djay mezcla: sus faders y su crossfader (o los de una controladora MIDI conectada a djay).
    case interno
    /// Cada disco sale por su canal de una mezcladora externa (Xone:96, Pioneer DJM...).
    case externo
    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .interno: return String(localized: "Interno: en djay, con o sin controladora")
        case .externo: return String(localized: "Externo: en una mezcladora, como la Xone:96 o una Pioneer DJM")
        }
    }

    var descripcion: String {
        switch self {
        case .interno:
            return String(localized: "djay hace la mezcla. Los faders y el crossfader de djay, o los de tu controladora MIDI conectada a djay, llegan por OSC: no hay que aprender nada.")
        case .externo:
            return String(localized: "Cada disco de djay sale por su propio canal de la mezcladora y los faders de djay quedan arriba. La app lee los faders de la mezcladora por MIDI y no hace caso a los de djay.")
        }
    }
}

/// A qué lado del crossfader está asignado un disco (en djay o en la mezcladora).
enum LadoCrossfader: String, CaseIterable, Identifiable, Sendable {
    case ninguno, a, b
    var id: String { rawValue }
    var titulo: String {
        switch self {
        case .ninguno: return String(localized: "Sin crossfader")
        case .a: return String(localized: "Lado A, izquierda")
        case .b: return String(localized: "Lado B, derecha")
        }
    }
}

/// Aprende qué control mueve la persona: el primero que recorre buena parte de su camino.
/// Un control que solo tiembla (ruido de un fader viejo) no cuenta. Es lógica pura.
struct AprendizMIDI: Sendable {
    /// Cuántos pasos (de 127) tiene que recorrer el control para quedar elegido.
    static let recorridoMinimo = 24

    private var vistos: [ControlMIDI: (minimo: Int, maximo: Int)] = [:]

    /// Registra un valor. Devuelve el control si ya recorrió lo suficiente.
    mutating func recibir(_ control: ControlMIDI, valor: Int) -> ControlMIDI? {
        var r = vistos[control] ?? (valor, valor)
        r.minimo = min(r.minimo, valor)
        r.maximo = max(r.maximo, valor)
        vistos[control] = r
        return r.maximo - r.minimo >= Self.recorridoMinimo ? control : nil
    }

    mutating func reiniciar() { vistos.removeAll() }
}

/// Convierte los valores MIDI de la mezcladora en la posición de cada fader. Es lógica pura.
enum MezcladoraExterna {

    /// Posición de 0 a 1 de un valor MIDI de 0 a 127.
    static func posicion(_ valor: Int) -> Double {
        min(1, max(0, Double(valor) / 127))
    }

    /// Cuánto deja pasar el crossfader a un lado (de 0 a 1). Posición 0: todo a la izquierda (A).
    /// Con la curva más suave de la Xone, el centro deja pasar los dos lados completos.
    static func gananciaCrossfader(posicion x: Double, lado: LadoCrossfader) -> Double {
        let p = min(1, max(0, x))
        switch lado {
        case .ninguno: return 1
        case .a: return p <= 0.5 ? 1 : max(0, (1 - p) * 2)
        case .b: return p >= 0.5 ? 1 : max(0, p * 2)
        }
    }

    /// Posición de 0 (lado A) a 1 (lado B) del crossfader de djay. Si djay lo envía de -1 a 1
    /// (`bipolar`), se convierte.
    static func posicionCrossfaderDjay(_ valor: Double, bipolar: Bool) -> Double {
        let p = bipolar ? (valor + 1) / 2 : valor
        return min(1, max(0, p))
    }

    /// Lo que la app sabe de la mezcla en cada vuelta.
    struct Entrada: Sendable {
        var modo: ModoMezcla = .interno
        /// Último valor de cada control MIDI de la mezcladora externa.
        var valores: [ControlMIDI: Int] = [:]
        /// Qué control es cada fader de la mezcladora externa.
        var asignaciones: [ObjetivoMezcla: ControlMIDI] = [:]
        /// Lado del crossfader de la mezcladora de cada disco.
        var lados: [Int: LadoCrossfader] = [:]
        /// Posición del crossfader de djay, de 0 (A) a 1 (B), si ya llegó.
        var crossfaderDjay: Double?
        /// Lado del crossfader de djay de cada disco.
        var ladosDjay: [Int: LadoCrossfader] = [:]
    }

    /// Pone en cada disco el fader y el crossfader que deciden si se oye, según el modo.
    /// - Interno: el fader y el crossfader de djay. Lo que llegue por MIDI no cuenta.
    /// - Externo: los de la mezcladora; los de djay no cuentan. Un fader sin asignar o que
    ///   todavía no se movió queda desconocido.
    static func aplicar(_ e: Entrada, a discos: inout [EstadoDisco]) {
        let externo = e.modo == .externo
        let crossfader = externo ? e.asignaciones[.crossfader].flatMap { e.valores[$0] }.map(posicion)
                                 : e.crossfaderDjay
        let lados = externo ? e.lados : e.ladosDjay
        for i in discos.indices {
            let n = discos[i].numero
            discos[i].modoExterno = externo
            if externo, let objetivo = ObjetivoMezcla.fader(n), let control = e.asignaciones[objetivo] {
                // Asignado: cuenta desde que se mueve; antes, la app no sabe dónde está.
                discos[i].faderMezcladora = e.valores[control].map(posicion)
            } else {
                discos[i].faderMezcladora = nil
            }
            let lado = lados[n] ?? .ninguno
            discos[i].gananciaCrossfader = crossfader.map { gananciaCrossfader(posicion: $0, lado: lado) } ?? 1
        }
    }
}
