import Foundation

/// Lo que se sabe de un disco de djay Pro en este momento.
struct EstadoDisco: Sendable, Equatable {
    let numero: Int

    var cargada = false
    var titulo = ""
    var artista = ""
    var album = ""
    var genero = ""
    var duracion: Double = 0
    var bpmCancion: Double = 0
    var tonalidadCancion: Int?

    var sonando = false
    var bpm: Double = 0
    var tonalidad: Int?
    var tiempo: Double = 0
    var compas: Double = 0
    var tiempoDelCompas: Double = 0
    var fase: Double = 0
    var faseCompas: Double = 0
    var seccion = ""
    var seccionSiguiente = ""

    var fader: Double = 1
    var nivel: Double = -300
    /// Fader de una mezcladora externa que djay maneja por MIDI (djay lo envía aparte).
    var faderExternoDjay: Double?
    /// Fader del canal de este disco en la mezcladora externa (Xone:96), leído por MIDI.
    /// Nil si no está asignado o todavía no se movió.
    var faderMezcladora: Double?
    /// Cuánto deja pasar el crossfader que corresponde al modo (1 si no se usa).
    var gananciaCrossfader: Double = 1
    /// La mezcla se hace en una mezcladora externa (los faders de djay no cuentan).
    var modoExterno = false

    // Loops, efectos y Neural Mix (djay los envía solo al cambiar).
    var loopActivo: Bool?
    var loopTiempos: Double?
    /// Dónde empieza y termina el loop, en segundos de la canción (djay los envía al activarlo).
    var loopInicio: Double?
    var loopFin: Double?

    /// Largo del loop en tiempos. djay no envía `beats` al activar el loop pero sí su inicio y su
    /// fin: con el tempo original de la canción se saca el largo (1,71 s a 140 BPM son 4 tiempos).
    var tiemposDelLoop: Double? {
        if let i = loopInicio, let f = loopFin, f > i, bpmCancion > 20 {
            return Self.redondearTiempos((f - i) * bpmCancion / 60)
        }
        return loopTiempos
    }

    /// Redondea un largo de loop: tiempos enteros, o medio, un cuarto, un octavo...
    static func redondearTiempos(_ t: Double) -> Double? {
        guard t.isFinite, t > 0.01 else { return nil }
        if t >= 0.75 { return max(1, t.rounded()) }
        // Fracciones: la potencia de dos más cercana (1/2, 1/4, 1/8, 1/16, 1/32).
        let n = (log2(1 / t)).rounded()
        return 1 / pow(2, min(5, max(1, n)))
    }
    /// Efectos por ranura (1, 2, 3...).
    var efectos: [Int: EfectoDisco] = [:]
    /// Partes de Neural Mix por nombre, como las envía djay (por ejemplo «Vocals»).
    var partesNeural: [String: ParteNeural] = [:]

    /// Tiempo restante leído directamente de la interfaz (respaldo para djay 5).
    var restanteDirecto: Double?

    init(numero: Int) { self.numero = numero }

    /// Segundos que le quedan a la canción, si se conocen.
    var restante: Double? {
        if let r = restanteDirecto { return r }
        guard duracion > 0 else { return nil }
        return max(0, duracion - tiempo)
    }

    /// Porcentaje de pitch: cuánto se aleja el tempo actual del tempo original de la canción.
    var pitchPorcentaje: Double? {
        guard bpmCancion > 1, bpm > 1 else { return nil }
        return (bpm / bpmCancion - 1) * 100
    }

    /// Identifica la canción cargada, para saber cuándo cambia.
    var identidadCancion: String {
        "\(cargada)|\(titulo)|\(artista)|\(duracionEntera)"
    }

    private var duracionEntera: Int { duracion.isFinite ? Int(duracion.rounded()) : 0 }

    /// La identidad anterior es esta misma canción con algún dato que todavía faltaba: djay, o la
    /// lectura de su pantalla, completan después el artista, el título o la duración. No es una
    /// canción nueva y los vigilantes no deben olvidar lo que llevaban (un tempo a medio avisar,
    /// el aviso de fin ya dicho). La anterior debe tener al menos el título o la duración.
    func esLaMismaCancion(que anterior: String) -> Bool {
        if anterior == identidadCancion { return true }
        for c in [cargada, false] {
            for t in [titulo, ""] {
                for a in [artista, ""] {
                    for d in [duracionEntera, 0] where !t.isEmpty || d != 0 {
                        if anterior == "\(c)|\(t)|\(a)|\(d)" { return true }
                    }
                }
            }
        }
        return false
    }

    var tieneCancion: Bool { cargada || duracion > 0 || restanteDirecto != nil }

    /// El fader que de verdad decide si el disco se oye, si se conoce.
    /// - Modo interno: el de djay (o el de una mezcladora que djay maneje por MIDI).
    /// - Modo externo: el de la mezcladora leído por MIDI, o el que djay reciba de ella.
    ///   Nil mientras no esté asignado o no se haya movido.
    var faderConocido: Double? {
        modoExterno ? (faderMezcladora ?? faderExternoDjay) : (faderExternoDjay ?? fader)
    }

    /// El fader que decide si el disco se oye. Si no se conoce se supone arriba, para no
    /// dar por cerrado un disco que tal vez se oye.
    var faderEfectivo: Double {
        min(1, max(0, faderConocido ?? 1))
    }

    /// El disco suena por la mezcla (fader y crossfader abiertos).
    var abiertoEnMezcla: Bool { faderEfectivo * gananciaCrossfader > 0.03 }

    /// El fader está abierto pero el crossfader corta el disco.
    var cortadoPorCrossfader: Bool { faderEfectivo > 0.03 && !abiertoEnMezcla }
}

/// Un efecto de djay en un disco.
struct EfectoDisco: Sendable, Equatable {
    var tipo = ""
    var activo = false
}

/// Una parte de Neural Mix (voces, armonía, batería, bajo).
struct ParteNeural: Sendable, Equatable {
    var solo = false
    var silenciada = false
}

/// Traduce las direcciones OSC de djay Pro 6 a cambios en el estado de los discos.
///
/// Direcciones (manual de djay Pro para Mac): `/djay/turntableN/song/...`,
/// `/djay/turntableN/playback/...`, `/djay/mixer/turntableN/...`, con N de 1 a 4.
enum DecodificadorDjay {

    /// Largo de un loop en tiempos. djay lo envía como texto («4»); se aceptan también fracciones
    /// («1/2») por si llegan así los loops cortos.
    static func tiempos(_ valor: ValorOSC) -> Double? {
        if let n = valor.numero, n.isFinite, n > 0 { return n }
        guard let s = valor.texto else { return nil }
        let partes = s.split(separator: "/").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard partes.count == 2, let a = partes[0], let b = partes[1], a > 0, b > 0 else { return nil }
        return a / b
    }

    /// El crossfader de djay (`/djay/mixer/crossfader`), si la dirección es esa.
    static func crossfader(direccion: String, valor: ValorOSC) -> Double? {
        guard direccion == "/djay/mixer/crossfader" || direccion == "djay/mixer/crossfader" else { return nil }
        return valor.numero
    }

    /// Aplica un valor. Devuelve el número de disco afectado, o nil si la dirección no es de un disco.
    @discardableResult
    static func aplicar(direccion: String, valor: ValorOSC, a discos: inout [EstadoDisco]) -> Int? {
        let partes = direccion.split(separator: "/", omittingEmptySubsequences: true)
        guard partes.count >= 3, partes[0] == "djay" else { return nil }

        if partes[1] == "mixer" {
            guard partes.count >= 4, let n = numeroDisco(partes[2]), let i = indice(n, discos) else { return nil }
            switch partes[3] {
            case "lineFader": if let v = valor.numero { discos[i].fader = v }
            case "externalLineFader": if let v = valor.numero { discos[i].faderExternoDjay = v }
            case "meter": if let v = valor.numero { discos[i].nivel = v }
            default: break
            }
            return n
        }

        guard let n = numeroDisco(partes[1]), let i = indice(n, discos), partes.count >= 4 else { return nil }
        let grupo = partes[2]
        let clave = partes[3]

        switch grupo {
        case "song":
            switch clave {
            case "loaded":
                if let v = valor.booleano {
                    discos[i].cargada = v
                    if !v { vaciar(&discos[i]) }
                }
            case "duration": if let v = valor.numero { discos[i].duracion = max(0, v) }
            case "title": discos[i].titulo = valor.texto ?? ""
            case "artist": discos[i].artista = valor.texto ?? ""
            case "album": discos[i].album = valor.texto ?? ""
            case "genre": discos[i].genero = valor.texto ?? ""
            case "key": discos[i].tonalidadCancion = valor.numero.map { Int($0) }
            case "bpm": if let v = valor.numero { discos[i].bpmCancion = v }
            default: break
            }
        case "playback":
            switch clave {
            case "playing": if let v = valor.booleano { discos[i].sonando = v }
            case "bpm": if let v = valor.numero { discos[i].bpm = v }
            case "key": discos[i].tonalidad = valor.numero.map { Int($0) }
            case "time": if let v = valor.numero { discos[i].tiempo = max(0, v) }
            case "bar": if let v = valor.numero { discos[i].compas = v }
            case "beat": if let v = valor.numero { discos[i].tiempoDelCompas = v }
            case "phase": if let v = valor.numero { discos[i].fase = v }
            case "barPhase": if let v = valor.numero { discos[i].faseCompas = v }
            case "segment":
                guard partes.count >= 5 else { break }
                if partes[4] == "type" { discos[i].seccion = valor.texto ?? "" }
                if partes[4] == "upcomingType" { discos[i].seccionSiguiente = valor.texto ?? "" }
            default: break
            }
        case "loop":
            switch clave {
            case "active": discos[i].loopActivo = valor.booleano
            case "beats": discos[i].loopTiempos = Self.tiempos(valor)
            case "inTime": discos[i].loopInicio = valor.numero
            case "outTime": discos[i].loopFin = valor.numero
            default: break
            }
        case "fx":
            // /djay/turntableN/fx/M/active o /type
            guard partes.count >= 5, let ranura = Int(clave) else { break }
            var efecto = discos[i].efectos[ranura] ?? EfectoDisco()
            switch partes[4] {
            case "active": if let v = valor.booleano { efecto.activo = v }
            case "type": efecto.tipo = valor.texto ?? ""
            default: break
            }
            discos[i].efectos[ranura] = efecto
        case "neuralmix":
            // /djay/turntableN/neuralmix/Parte/solo o /mute (la ecualización de Neural Mix no se usa).
            guard partes.count >= 5, clave != "eq" else { break }
            var parte = discos[i].partesNeural[String(clave)] ?? ParteNeural()
            switch partes[4] {
            case "solo": if let v = valor.booleano { parte.solo = v }
            case "mute": if let v = valor.booleano { parte.silenciada = v }
            default: break
            }
            discos[i].partesNeural[String(clave)] = parte
        default:
            break
        }
        return n
    }

    static func numeroDisco(_ s: Substring) -> Int? {
        guard s.hasPrefix("turntable") else { return nil }
        return Int(s.dropFirst("turntable".count))
    }

    private static func indice(_ n: Int, _ discos: [EstadoDisco]) -> Int? {
        discos.firstIndex { $0.numero == n }
    }

    private static func vaciar(_ d: inout EstadoDisco) {
        let numero = d.numero
        let fader = d.fader
        let nivel = d.nivel
        let externoDjay = d.faderExternoDjay
        let mezcladora = d.faderMezcladora
        let crossfader = d.gananciaCrossfader
        let modoExterno = d.modoExterno
        let efectos = d.efectos
        let partesNeural = d.partesNeural
        d = EstadoDisco(numero: numero)
        d.efectos = efectos
        d.partesNeural = partesNeural
        d.fader = fader
        d.nivel = nivel
        d.faderExternoDjay = externoDjay
        d.faderMezcladora = mezcladora
        d.gananciaCrossfader = crossfader
        d.modoExterno = modoExterno
    }
}

/// Tonalidades según la numeración de djay: los pares son mayores desde Do, subiendo de semitono
/// en semitono; los impares son la relativa menor de la mayor anterior.
enum Tonalidad {
    /// Los nombres de las notas en el idioma de la app (en inglés se usan las letras).
    private static let notasEspanol = ["Do", "Re bemol", "Re", "Mi bemol", "Mi", "Fa",
                                       "Fa sostenido", "Sol", "La bemol", "La", "Si bemol", "Si"]
    private static let notasIngles = ["C", "D flat", "D", "E flat", "E", "F",
                                      "F sharp", "G", "A flat", "A", "B flat", "B"]
    private static var notas: [String] { Idioma.esEspanol ? notasEspanol : notasIngles }

    /// Convierte la tonalidad que muestra djay en su interfaz a la numeración de djay.
    /// Acepta las tres notaciones de djay: Camelot ("5 A", "8B"), Open Key ("1d", "10m")
    /// y la musical ("Am", "C#m", "Eb").
    static func desdeTexto(_ texto: String) -> Int? {
        let t = texto.replacingOccurrences(of: " ", with: "")
        guard !t.isEmpty else { return nil }
        let letra = t.last.map { String($0).lowercased() } ?? ""
        if let n = Int(t.dropLast()), (1...12).contains(n) {
            switch letra {
            case "b": return 2 * mod12((n - 8) * 7)            // Camelot mayor: 8B = Do mayor
            case "a": return 2 * mod12((n - 8) * 7) + 1        // Camelot menor: 8A = La menor
            case "d": return 2 * mod12((n - 1) * 7)            // Open Key mayor: 1d = Do mayor
            case "m": return 2 * mod12((n - 1) * 7) + 1        // Open Key menor: 1m = La menor
            default: return nil
            }
        }
        // Notación musical.
        let raices: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        var resto = Substring(t)
        guard let primera = resto.first.map({ Character($0.uppercased()) }), var raiz = raices[primera] else { return nil }
        resto = resto.dropFirst()
        if let a = resto.first, a == "#" || a == "♯" { raiz += 1; resto = resto.dropFirst() }
        else if let a = resto.first, a == "b" || a == "♭" { raiz -= 1; resto = resto.dropFirst() }
        let menor = resto.lowercased().hasPrefix("m") && !resto.lowercased().hasPrefix("maj")
        guard resto.isEmpty || resto.lowercased() == "m" || resto.lowercased() == "min" || resto.lowercased() == "maj" else { return nil }
        return menor ? 2 * mod12(raiz + 3) + 1 : 2 * mod12(raiz)
    }

    private static func mod12(_ v: Int) -> Int { ((v % 12) + 12) % 12 }

    /// Posición en la rueda de Camelot: Do mayor es 8 B y La menor es 8 A.
    static func camelot(_ numero: Int?) -> (numero: Int, letra: String)? {
        guard let n = numero, n >= 0, n < 24 else { return nil }
        let raizMayor = n / 2
        return (mod12(raizMayor * 7 + 7) + 1, n % 2 == 0 ? "B" : "A")
    }

    /// Cómo combinan dos tonalidades según la rueda de Camelot.
    enum Relacion: Sendable, Equatable {
        case misma, relativa, vecina, choca
        /// «Combina con el Disco 1», etc.
        func frase(con otro: String) -> String {
            switch self {
            case .misma: return String(localized: "Misma tonalidad que el \(otro)")
            case .relativa: return String(localized: "Combina con el \(otro): es su relativa")
            case .vecina: return String(localized: "Combina con el \(otro)")
            case .choca: return String(localized: "No combina con el \(otro)")
            }
        }
    }

    static func relacion(_ a: Int?, _ b: Int?) -> Relacion? {
        guard let x = camelot(a), let y = camelot(b) else { return nil }
        if x == y { return .misma }
        if x.numero == y.numero { return .relativa }
        let distancia = abs(x.numero - y.numero)
        if x.letra == y.letra, distancia == 1 || distancia == 11 { return .vecina }
        return .choca
    }

    static func nombre(_ numero: Int?) -> String? {
        guard let n = numero, n >= 0, n < 24 else { return nil }
        let raizMayor = n / 2
        if n % 2 == 0 {
            return String(localized: "\(notas[raizMayor]) mayor")
        }
        let raizMenor = (raizMayor + 9) % 12
        return String(localized: "\(notas[raizMenor]) menor")
    }
}
