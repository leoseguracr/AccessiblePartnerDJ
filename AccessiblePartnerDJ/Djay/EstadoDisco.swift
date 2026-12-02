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
        "\(cargada)|\(titulo)|\(artista)|\(Int(duracion.rounded()))"
    }

    var tieneCancion: Bool { cargada || duracion > 0 || restanteDirecto != nil }
}

/// Traduce las direcciones OSC de djay Pro 6 a cambios en el estado de los discos.
///
/// Direcciones (manual de djay Pro para Mac): `/djay/turntableN/song/...`,
/// `/djay/turntableN/playback/...`, `/djay/mixer/turntableN/...`, con N de 1 a 4.
enum DecodificadorDjay {

    /// Aplica un valor. Devuelve el número de disco afectado, o nil si la dirección no es de un disco.
    @discardableResult
    static func aplicar(direccion: String, valor: ValorOSC, a discos: inout [EstadoDisco]) -> Int? {
        let partes = direccion.split(separator: "/", omittingEmptySubsequences: true)
        guard partes.count >= 3, partes[0] == "djay" else { return nil }

        if partes[1] == "mixer" {
            guard partes.count >= 4, let n = numeroDisco(partes[2]), let i = indice(n, discos) else { return nil }
            switch partes[3] {
            case "lineFader": if let v = valor.numero { discos[i].fader = v }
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
        d = EstadoDisco(numero: numero)
        d.fader = fader
        d.nivel = nivel
    }
}

/// Tonalidades según la numeración de djay: los pares son mayores desde Do, subiendo de semitono
/// en semitono; los impares son la relativa menor de la mayor anterior.
enum Tonalidad {
    private static let notas = ["Do", "Re bemol", "Re", "Mi bemol", "Mi", "Fa",
                                "Fa sostenido", "Sol", "La bemol", "La", "Si bemol", "Si"]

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

    static func nombre(_ numero: Int?) -> String? {
        guard let n = numero, n >= 0, n < 24 else { return nil }
        let raizMayor = n / 2
        if n % 2 == 0 {
            return "\(notas[raizMayor]) mayor"
        }
        let raizMenor = (raizMayor + 9) % 12
        return "\(notas[raizMenor]) menor"
    }
}
