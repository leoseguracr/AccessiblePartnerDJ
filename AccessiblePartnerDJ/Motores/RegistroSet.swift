import Foundation

/// Una canción del set: la que más se oyó desde `hora` durante al menos `RegistroSet.minimoAudible`.
struct CancionSet: Sendable, Equatable {
    var hora: Date
    var disco: Int
    var titulo: String
    var artista: String
    var bpm: Double
    var tonalidad: Int?
}

/// Un set: desde la primera canción que se oye hasta que djay calla un rato o se termina a mano.
struct SetDJ: Sendable, Equatable {
    var inicio: Date
    var fin: Date?
    var canciones: [CancionSet] = []
    /// Segundos que se suman a cada capítulo para cuadrar con el video: positivo si el video
    /// empezó antes que la música, negativo si empezó después.
    var desfase = 0
    /// Nombre del archivo donde se guarda (lo elige el modelo al empezar el set).
    var archivo = ""
}

/// Anota las canciones del set. Una canción entra cuando es la que más se oye (el disco principal,
/// que ya tiene su propia histéresis) durante al menos 30 segundos seguidos, así no se anotan las
/// que solo se escuchan en los audífonos ni las que se sueltan un momento. Es lógica pura, con el
/// reloj inyectado.
struct RegistroSet {

    static let minimoAudible: TimeInterval = 30
    /// Sin ningún disco sonando durante este tiempo, el set termina solo.
    static let silencioParaTerminar: TimeInterval = 5 * 60
    /// Tope de canciones por set, por si algo se descontrola.
    static let maximoCanciones = 2_000

    enum Evento: Equatable {
        case empezo(SetDJ)
        case cancion(CancionSet)
        /// djay mandó el nombre de una canción ya anotada sin nombre: se completó en su lugar.
        case completo(CancionSet)
        case termino(SetDJ)
    }

    /// Lo último que se anotó en un disco. Mientras el disco tenga esa misma canción no se vuelve
    /// a anotar, aunque deje de ser el que más se oye y vuelva a serlo durante una mezcla larga.
    private struct Anotada {
        var identidad: String
        var duracion: Int
        /// Su posición en el set en curso (nil cuando ese set ya terminó).
        var indice: Int?
    }

    /// El set en curso.
    private(set) var actual: SetDJ?
    /// El último set terminado.
    private(set) var ultimo: SetDJ?

    private var candidato: (identidad: String, disco: Int, desde: Date)?
    private var anotadas: [Int: Anotada] = [:]
    /// La última canción anotada, en cualquier disco (la misma canción en los dos discos no se repite).
    private var ultimaIdentidad: String?
    private var ultimoSonido: Date?

    /// El set que se muestra: el que está en curso o, si no hay, el último.
    var mostrado: SetDJ? { actual ?? ultimo }

    mutating func revisar(_ discos: [EstadoDisco], principal: Int?, ahora: Date) -> [Evento] {
        var eventos = revisarCambiosDeCancion(discos)
        let d = principal.flatMap { n in discos.first { $0.numero == n && $0.sonando && $0.tieneCancion } }
        if d != nil { ultimoSonido = ahora }

        if actual != nil, let u = ultimoSonido, ahora.timeIntervalSince(u) >= Self.silencioParaTerminar,
           let terminado = terminar(en: u) {
            eventos.append(.termino(terminado))
        }

        guard let d else {
            candidato = nil
            return eventos
        }
        let identidad = d.identidadCancion
        if candidato?.identidad != identidad || candidato?.disco != d.numero {
            candidato = (identidad, d.numero, ahora)
        }
        guard let c = candidato, ahora.timeIntervalSince(c.desde) >= Self.minimoAudible,
              anotadas[d.numero]?.identidad != identidad, identidad != ultimaIdentidad else { return eventos }

        ultimaIdentidad = identidad
        if actual == nil {
            actual = SetDJ(inicio: c.desde)
            if let s = actual { eventos.append(.empezo(s)) }
        }
        guard var s = actual, s.canciones.count < Self.maximoCanciones else { return eventos }
        let cancion = CancionSet(hora: c.desde, disco: d.numero, titulo: d.titulo, artista: d.artista,
                                 bpm: d.bpm, tonalidad: d.tonalidad ?? d.tonalidadCancion)
        s.canciones.append(cancion)
        actual = s
        anotadas[d.numero] = Anotada(identidad: identidad, duracion: Self.duracion(d), indice: s.canciones.count - 1)
        eventos.append(.cancion(cancion))
        return eventos
    }

    /// Un disco que cambió de canción ya se puede volver a anotar. Si solo llegó el nombre de la
    /// misma canción (djay a veces lo manda después), se completa la que ya estaba anotada.
    private mutating func revisarCambiosDeCancion(_ discos: [EstadoDisco]) -> [Evento] {
        var eventos: [Evento] = []
        for d in discos {
            guard let a = anotadas[d.numero], a.identidad != d.identidadCancion else { continue }
            if let i = a.indice, var s = actual, s.canciones.indices.contains(i),
               s.canciones[i].titulo.isEmpty, s.canciones[i].artista.isEmpty,
               !(d.titulo.isEmpty && d.artista.isEmpty), d.tieneCancion, Self.duracion(d) == a.duracion {
                s.canciones[i].titulo = d.titulo
                s.canciones[i].artista = d.artista
                actual = s
                if ultimaIdentidad == a.identidad { ultimaIdentidad = d.identidadCancion }
                anotadas[d.numero] = Anotada(identidad: d.identidadCancion, duracion: a.duracion, indice: i)
                eventos.append(.completo(s.canciones[i]))
            } else {
                anotadas[d.numero] = nil
            }
        }
        return eventos
    }

    private static func duracion(_ d: EstadoDisco) -> Int {
        d.duracion.isFinite ? Int(d.duracion.rounded()) : 0
    }

    /// Termina el set en curso (a mano o al cerrar la app). Devuelve el set terminado.
    /// La canción que suena no vuelve a empezar un set nuevo: hace falta otra canción.
    @discardableResult
    mutating func terminar(en fin: Date) -> SetDJ? {
        guard var s = actual else { return nil }
        s.fin = max(fin, s.inicio)
        actual = nil
        ultimo = s
        candidato = nil
        ultimoSonido = nil
        // Las canciones que suenan quedan como anotadas: la misma no empieza otro set.
        for n in anotadas.keys { anotadas[n]?.indice = nil }
        return s
    }

    /// Fija el nombre del archivo del set en curso.
    mutating func fijarArchivo(_ nombre: String) {
        actual?.archivo = nombre
    }

    /// Cambia el desfase del set mostrado y lo devuelve.
    mutating func fijarDesfase(_ segundos: Int) -> SetDJ? {
        let valor = min(TextoSet.desfaseMaximo, max(-TextoSet.desfaseMaximo, segundos))
        if actual != nil {
            actual?.desfase = valor
            return actual
        }
        ultimo?.desfase = valor
        return ultimo
    }
}

/// Textos del set: capítulos para YouTube, el archivo y lo que lee VoiceOver.
enum TextoSet {

    static let desfaseMaximo = 3_600
    /// YouTube necesita al menos tres capítulos, el primero en 00:00, de 10 segundos o más.
    static let minimoCapitulos = 3
    static let separacionMinima = 10

    private static var local: Locale { Idioma.locale }

    /// "Artista - Título", como se escribe en una descripción de YouTube.
    static func nombre(_ c: CancionSet) -> String {
        let a = limpio(c.artista), t = limpio(c.titulo)
        switch (a.isEmpty, t.isEmpty) {
        case (false, false): return "\(a) - \(t)"
        case (true, false): return t
        case (false, true): return a
        case (true, true): return String(localized: "Canción sin título")
        }
    }

    /// Los segundos de cada capítulo, desde el inicio del video. El primero siempre es 0 (lo pide
    /// YouTube); los demás llevan el desfase y quedan al menos 10 segundos después del anterior.
    static func segundosCapitulos(_ s: SetDJ) -> [Int] {
        var resultado: [Int] = []
        for (i, c) in s.canciones.enumerated() {
            if i == 0 { resultado.append(0); continue }
            let crudo = Int(c.hora.timeIntervalSince(s.inicio).rounded(.down)) + s.desfase
            resultado.append(max(crudo, (resultado.last ?? 0) + separacionMinima))
        }
        return resultado
    }

    /// "04:12", o "1:04:12" cuando el set pasa de una hora (entonces todos llevan la hora).
    static func tiempo(_ segundos: Int, conHoras: Bool) -> String {
        let s = max(0, segundos)
        if conHoras { return String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60) }
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    /// Las líneas de capítulos: "00:00 Artista - Título".
    static func capitulos(_ s: SetDJ) -> [String] {
        let segundos = segundosCapitulos(s)
        let conHoras = (segundos.last ?? 0) >= 3600
        return zip(segundos, s.canciones).map { "\(tiempo($0, conHoras: conHoras)) \(nombre($1))" }
    }

    /// Lo que se copia para pegar en la descripción de YouTube.
    static func textoYouTube(_ s: SetDJ) -> String {
        capitulos(s).joined(separator: "\n")
    }

    /// "Set 3 de diciembre de 2026, 21.30.txt" (los dos puntos no van en nombres de archivo).
    static func nombreArchivo(_ s: SetDJ) -> String {
        String(localized: "Set \(fecha(s.inicio)), \(formato("HH.mm", s.inicio)).txt")
    }

    /// "3 de diciembre de 2026"; en inglés, "December 3, 2026".
    static func fecha(_ d: Date) -> String {
        formato(Idioma.esEspanol ? "d 'de' MMMM 'de' yyyy" : "MMMM d, yyyy", d)
    }

    static func hora(_ d: Date, segundos: Bool = false) -> String {
        formato(segundos ? "HH:mm:ss" : "HH:mm", d)
    }

    /// "15 segundos" o "menos 1 minuto 5 segundos"; "sin desfase" con 0.
    static func desfaseHablado(_ segundos: Int) -> String {
        if segundos == 0 { return String(localized: "sin desfase") }
        let texto = Formato.tiempoHablado(Double(abs(segundos)))
        return segundos > 0 ? texto : String(localized: "menos \(texto)")
    }

    static func cantidad(_ n: Int) -> String { n == 1 ? String(localized: "1 canción") : String(localized: "\(n) canciones") }

    /// "Set del 3 de diciembre de 2026, de 21:30 a 23:12, 14 canciones".
    static func resumen(_ s: SetDJ) -> String {
        let dia = fecha(s.inicio), desde = hora(s.inicio), canciones = cantidad(s.canciones.count)
        if let fin = s.fin {
            return String(localized: "Set del \(dia), de \(desde) a \(hora(fin)), \(canciones)")
        }
        return String(localized: "Set del \(dia), de \(desde) en curso, \(canciones)")
    }

    /// Una línea del detalle: "21:30:05, Disco 1, Artista - Título, 128 BPM, 8 A".
    static func detalle(_ c: CancionSet) -> String {
        var partes = [hora(c.hora, segundos: true), Formato.nombreDisco(c.disco), nombre(c)]
        if c.bpm > 20, c.bpm < 400 {
            // "128 BPM" si es entero; "124,5 BPM" si no.
            let r = (c.bpm * 10).rounded() / 10
            partes.append("\(Formato.bpm(r, decimales: r == r.rounded() ? 0 : 1)) BPM")
        }
        if let k = Tonalidad.camelot(c.tonalidad) { partes.append("\(k.numero) \(k.letra)") }
        return partes.joined(separator: ", ")
    }

    /// El archivo completo.
    static func archivo(_ s: SetDJ) -> String {
        var lineas = [resumen(s) + ".", String(localized: "Desfase del video: \(desfaseHablado(s.desfase))."), ""]
        lineas.append(String(localized: "Capítulos para YouTube:"))
        lineas.append(contentsOf: capitulos(s))
        if s.canciones.count < minimoCapitulos {
            lineas.append(String(localized: "(YouTube necesita al menos \(minimoCapitulos) capítulos para mostrarlos.)"))
        }
        lineas.append("")
        lineas.append(String(localized: "Detalle con la hora de cada canción:"))
        lineas.append(contentsOf: s.canciones.map(detalle))
        return lineas.joined(separator: "\n") + "\n"
    }

    private static func limpio(_ t: String) -> String {
        t.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func formato(_ patron: String, _ d: Date) -> String {
        let f = DateFormatter()
        // Las horas van siempre en 24 horas; solo el nombre del mes depende del idioma.
        f.locale = patron.contains("MMMM") ? local : Idioma.posix
        f.timeZone = .current
        f.dateFormat = patron
        return f.string(from: d)
    }
}
