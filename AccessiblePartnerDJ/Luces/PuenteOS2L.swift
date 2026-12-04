import Foundation

/// Arma los mensajes OS2L para SoundSwitch con lo que la app sabe de djay. Es lógica pura.
///
/// SoundSwitch no tiene integración con djay, pero sí con VirtualDJ por OS2L (JSON por TCP, un
/// mensaje por línea). La app le habla como VirtualDJ:
/// - `{"evt":"subscribed","trigger":"deck 1 get_bpm","value":128}` y parecidos con el estado de
///   cada disco (los nombres de VirtualDJ);
/// - `deck N get_time elapsed absolute` (milisegundos) y `deck N get_beatpos` (tiempos) unas 30
///   veces por segundo mientras el disco suena. SoundSwitch 2.11.2 sigue el ritmo con estos dos:
///   el mensaje `beat` no lo lee (medido con la luz real el 3 de diciembre de 2026);
/// - `{"evt":"beat",...}` en cada tiempo del disco que más se oye, el mensaje estándar de OS2L,
///   para otros programas de luces.
/// djay no envía la ruta del archivo: la app manda una ruta armada con el artista y el título, que
/// cambia con cada canción. SoundSwitch no la encuentra en su biblioteca y sigue el ritmo con sus
/// Autoloops, sin los guiones de luces por canción.
struct PuenteOS2L: Sendable {

    /// Mensajes que manda VirtualDJ al conectarse, en orden, con la pausa (en milisegundos) que
    /// va antes de cada grupo. Tomado del puente rkbx_os2l, que copia lo que envía VirtualDJ.
    static func saludo() -> [(pausaMs: Int, lineas: [String])] {
        let discos = 1...4
        let tamanos = ["0.03125", "0.0625", "0.125", "0.25", "0.5", "0.75", "1", "2", "4"]
        func s(_ disparador: String, _ valor: Valor) -> String { subscrito(disparador, valor) }
        return [
            (0, discos.map { s("deck \($0) get_text '%SOUNDSWITCH_ID'", .texto("")) }),
            (30, discos.map { s("deck \($0) level", .numero(1)) } + [s("crossfader", .numero(0.5))]),
            (50, discos.map { s("deck \($0) get_bpm", .numero(120)) }),
            (50, discos.map { s("deck \($0) play", .texto("off")) } + discos.map { s("deck \($0) loop", .texto("off")) }),
            (50, discos.map { s("deck \($0) get_loop", .numero(8)) }),
            (50, discos.map { d in
                let opciones = tamanos.map { "deck \(d) loop_roll \($0) ? constant \($0)" }.joined(separator: " : ")
                return s(opciones + " : constant 0", .numero(0))
            }),
            (50, discos.map { s("deck \($0) get_text '%SOUNDSWITCH_ID'", .texto("{00000000-0000-0000-0000-000000000000}")) })
        ]
    }

    enum Valor: Equatable, Sendable {
        case numero(Double)
        case texto(String)

        var json: String {
            switch self {
            case .numero(let v): return PuenteOS2L.numero(v)
            case .texto(let t): return PuenteOS2L.comillas(t)
            }
        }
    }

    /// Un tiempo que hay que enviar: el mensaje y cuánto falta para que suene.
    struct Tiempo: Equatable, Sendable {
        var linea: String
        var falta: TimeInterval
        var posicion: Int
    }

    /// Lo que se sabe de un disco para SoundSwitch.
    struct Disco: Equatable, Sendable {
        var numero: Int
        var sonando: Bool
        var bpm: Double
        /// Cuánto se oye, de 0 a 1: el fader por el crossfader (según el modo de mezcla).
        var nivel: Double
        var loop: Bool
        var tiemposLoop: Double?
        /// Ruta que se manda como `get_filepath` (vacía si no hay canción).
        var ruta: String

        init(numero: Int, sonando: Bool, bpm: Double, nivel: Double, loop: Bool, tiemposLoop: Double?, ruta: String = "") {
            self.numero = numero
            self.sonando = sonando
            self.bpm = bpm
            self.nivel = nivel
            self.loop = loop
            self.tiemposLoop = tiemposLoop
            self.ruta = ruta
        }

        init(_ d: EstadoDisco) {
            self.init(numero: d.numero, sonando: d.sonando, bpm: d.bpm,
                      nivel: min(1, max(0, d.faderEfectivo * d.gananciaCrossfader)),
                      loop: d.loopActivo ?? false, tiemposLoop: d.tiemposDelLoop,
                      ruta: d.tieneCancion ? PuenteOS2L.ruta(artista: d.artista, titulo: d.titulo, disco: d.numero) : "")
        }
    }

    /// Dónde va un disco en su canción, para `get_time` y `get_beatpos`.
    struct Posicion: Equatable, Sendable {
        var numero: Int
        var sonando: Bool
        /// Segundos desde el inicio de la canción.
        var segundos: Double
        /// Tiempos desde el inicio de la canción, con decimales (en un múltiplo de 4 empieza un compás).
        var tiempos: Double
        var bpm: Double
    }

    /// Tiempo mínimo entre dos posiciones de un disco que suena. La vuelta del modelo es de 33 ms,
    /// así que sale unas 30 veces por segundo: algo más que las 25 que pide SoundSwitch.
    static let intervaloPosicion: TimeInterval = 0.03

    /// Ruta inventada para una canción de djay: SoundSwitch la usa para saber que cambió la canción.
    static func ruta(artista: String, titulo: String, disco: Int) -> String {
        func limpio(_ t: String) -> String {
            t.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let a = limpio(artista), t = limpio(titulo)
        let nombre = [a, t].filter { !$0.isEmpty }.joined(separator: " - ")
        return "/djay/" + (nombre.isEmpty ? "Disco \(disco)" : nombre) + ".mp3"
    }

    /// Cuánto antes del tiempo se puede programar su envío: un poco más que una vuelta del modelo.
    static let ventana: TimeInterval = 0.05

    // Estado de la conexión actual (se vacía al reconectar).
    private var enviados: [String: Valor] = [:]
    private var ultimoTiempo: Int?
    private var ultimoBpm: Double?
    private var ultimoPrincipal: Int?
    private var cambioPendiente = true
    private var ultimaPosicion: [Int: Date] = [:]

    /// Olvida lo enviado: después de reconectar se manda todo otra vez.
    mutating func reiniciar() {
        enviados = [:]
        ultimaPosicion = [:]
        ultimoTiempo = nil
        ultimoBpm = nil
        ultimoPrincipal = nil
        cambioPendiente = true
    }

    /// Los valores de los discos que cambiaron desde el último envío.
    mutating func valores(_ discos: [Disco]) -> [String] {
        var lineas: [String] = []
        func poner(_ disparador: String, _ valor: Valor, cambioMinimo: Double = 0) {
            if let anterior = enviados[disparador] {
                switch (anterior, valor) {
                case let (.numero(a), .numero(b)) where abs(a - b) < max(cambioMinimo, 1e-9): return
                case let (.texto(a), .texto(b)) where a == b: return
                default: break
                }
            }
            enviados[disparador] = valor
            lineas.append(Self.subscrito(disparador, valor))
        }
        for d in discos where (1...4).contains(d.numero) {
            let n = d.numero
            poner("deck \(n) play", .texto(d.sonando ? "on" : "off"))
            if d.bpm.isFinite, d.bpm > 20, d.bpm < 400 {
                poner("deck \(n) get_bpm", .numero((d.bpm * 10_000).rounded() / 10_000), cambioMinimo: 0.005)
            }
            poner("deck \(n) level", .numero((min(1, max(0, d.nivel)) * 10_000).rounded() / 10_000), cambioMinimo: 0.002)
            poner("deck \(n) loop", .texto(d.loop ? "on" : "off"))
            if d.loop, let t = d.tiemposLoop, t.isFinite, t > 0 {
                poner("deck \(n) get_loop", .numero(t))
            }
            poner("deck \(n) get_filepath", .texto(d.ruta))
            poner("deck \(n) get_firstbeat", .numero(0))
        }
        return lineas
    }

    /// El tiempo y la posición en tiempos de cada disco: cada `intervaloPosicion` mientras suena,
    /// y una vez al detenerse o al moverse estando detenido.
    /// - `adelanto`: segundos que se adelanta la posición de los discos que suenan (para la demora
    ///   de las luces), igual que el mensaje `beat`.
    mutating func posiciones(_ discos: [Posicion], ahora: Date, adelanto: TimeInterval = 0) -> [String] {
        var lineas: [String] = []
        for d in discos where (1...4).contains(d.numero) && d.segundos.isFinite && d.tiempos.isFinite {
            var segundos = max(0, d.segundos)
            var tiempos = d.tiempos
            if d.sonando {
                if let u = ultimaPosicion[d.numero], ahora.timeIntervalSince(u) < Self.intervaloPosicion - 0.002,
                   ahora >= u { continue }
                ultimaPosicion[d.numero] = ahora
                if adelanto > 0 {
                    segundos += adelanto
                    if d.bpm.isFinite, d.bpm > 20, d.bpm < 400 { tiempos += adelanto * d.bpm / 60 }
                }
            } else {
                ultimaPosicion[d.numero] = nil
            }
            let ms = Valor.numero((segundos * 1000).rounded())
            let pos = Valor.numero((tiempos * 1000).rounded() / 1000)
            let tTiempo = "deck \(d.numero) get_time elapsed absolute", tPos = "deck \(d.numero) get_beatpos"
            // Detenido: solo si cambió (para no repetir lo mismo 25 veces por segundo).
            if !d.sonando, enviados[tTiempo] == ms, enviados[tPos] == pos { continue }
            enviados[tTiempo] = ms
            enviados[tPos] = pos
            lineas.append(Self.subscrito(tTiempo, ms))
            lineas.append(Self.subscrito(tPos, pos))
        }
        return lineas
    }

    /// Revisa el tiempo del disco principal. Devuelve el mensaje del siguiente tiempo cuando falta
    /// menos que `ventana` para que suene (para enviarlo justo a su hora), o nada.
    /// - `posicion`: tiempos recorridos desde el inicio de la canción, con decimales
    ///   (el compás por 4 más la fase); en un múltiplo de 4 empieza un compás.
    /// - `adelanto`: segundos que el mensaje sale antes del tiempo (para la demora de las luces).
    mutating func tiempo(principal: Int?, posicion: Double?, bpm: Double, adelanto: TimeInterval = 0) -> Tiempo? {
        guard let principal, let posicion, posicion.isFinite, bpm.isFinite, bpm > 20, bpm < 400 else {
            // Nada suena: se vuelve a sincronizar cuando arranque.
            ultimoTiempo = nil
            cambioPendiente = true
            return nil
        }
        let porSegundo = bpm / 60
        let p = posicion + adelanto * porSegundo
        let actual = Int(p.rounded(.down))
        if principal != ultimoPrincipal || ultimoBpm.map({ abs($0 - bpm) > 0.01 }) ?? true {
            cambioPendiente = true
        }
        ultimoPrincipal = principal
        ultimoBpm = bpm
        // `ultimoTiempo` es el último tiempo enviado o programado. Mientras el programado no llega,
        // la posición va un tiempo por detrás: es normal.
        // Primera vez, salto o vuelta atrás (otra canción, cue, scratch): se toma la posición
        // actual como punto de partida y se espera al siguiente tiempo.
        guard let ultimo = ultimoTiempo, (ultimo - 1)...(ultimo + 1) ~= actual else {
            ultimoTiempo = actual
            cambioPendiente = true
            return nil
        }
        if actual == ultimo - 1 { return nil }
        if actual == ultimo + 1 {
            // Ya pasó el tiempo sin enviarlo (la vuelta llegó tarde): se envía ahora.
            ultimoTiempo = actual
            return armar(actual, bpm: bpm, falta: 0)
        }
        let siguiente = actual + 1
        let falta = (Double(siguiente) - p) / porSegundo
        guard falta <= Self.ventana else { return nil }
        ultimoTiempo = siguiente
        return armar(siguiente, bpm: bpm, falta: max(0, falta))
    }

    private mutating func armar(_ posicion: Int, bpm: Double, falta: TimeInterval) -> Tiempo {
        let cambio = cambioPendiente
        cambioPendiente = false
        let linea = "{\"evt\":\"beat\",\"change\":\(cambio),\"pos\":\(posicion),\"bpm\":\(Self.numero((bpm * 10_000).rounded() / 10_000)),\"strength\":0}"
        return Tiempo(linea: linea, falta: falta, posicion: posicion)
    }

    // MARK: - JSON

    static func subscrito(_ disparador: String, _ valor: Valor) -> String {
        "{\"evt\":\"subscribed\",\"trigger\":\(comillas(disparador)),\"value\":\(valor.json)}"
    }

    /// Un número como lo escribe VirtualDJ: entero si no tiene decimales.
    static func numero(_ v: Double) -> String {
        guard v.isFinite else { return "0" }
        if v == v.rounded(), abs(v) < 1e9 { return String(Int(v)) }
        return String(v)
    }

    /// Texto entre comillas, con los caracteres especiales escapados como pide JSON.
    static func comillas(_ t: String) -> String {
        var r = "\""
        for c in t.unicodeScalars {
            switch c {
            case "\"": r += "\\\""
            case "\\": r += "\\\\"
            case "\n": r += "\\n"
            case "\r": r += "\\r"
            case "\t": r += "\\t"
            default:
                if c.value < 0x20 { r += String(format: "\\u%04x", c.value) } else { r.unicodeScalars.append(c) }
            }
        }
        return r + "\""
    }
}
