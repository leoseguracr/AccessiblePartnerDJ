import AppKit
import ApplicationServices

/// Datos de la canción de un disco, leídos de la interfaz de djay Pro.
struct DatosCancion: Sendable, Equatable {
    var titulo = ""
    var artista = ""
    var duracion: Double?
    var bpm: Double?
    var pitch: Double?
    var tonalidad: Int?

    var vacio: Bool { titulo.isEmpty && (duracion ?? 0) <= 0 }

    /// Completa lo que falta en el disco. Lo que ya llegó por OSC no se toca: djay lo envía
    /// cuando cambia y es más preciso.
    func completar(_ d: inout EstadoDisco) {
        guard !vacio else { return }
        d.cargada = true
        if d.titulo.isEmpty { d.titulo = titulo }
        if d.artista.isEmpty { d.artista = artista }
        if d.duracion <= 0, let duracion, duracion > 0 { d.duracion = duracion }
        if d.bpm <= 1, let bpm, bpm > 1 { d.bpm = bpm }
        if d.bpmCancion <= 1, let bpm, bpm > 1 {
            let factor = 1 + (pitch ?? 0) / 100
            if factor > 0.1 { d.bpmCancion = bpm / factor }
        }
        if d.tonalidadCancion == nil, d.tonalidad == nil { d.tonalidadCancion = tonalidad }
    }
}

/// Saca los datos de cada disco de los textos de accesibilidad de djay Pro 6 (los mismos que lee
/// VoiceOver). Ejemplos reales, en español:
///   [AXStaticText] Título, Disco 1 | Montenegro (Original Mix)
///   [AXStaticText] Artista, Disco 1 | David Guetta
///   [AXStaticText] Duración, Disco 1 | 06:02
///   [AXButton] Tonalidad, Disco 1 | 5 A | Alterna entre las notaciones de tonalidad
///   [AXButton] 130.0, Disco 1 | 0% | Mostrar opciones
///   [AXPopUpButton]  0.0%, Disco 1 | 0% | Mostrar opciones
///   [AXSlider] Tempo, Disco 1 | 0%
enum LecturaDatosDjay {

    struct Elemento: Sendable {
        let rol: String
        let partes: [String]
    }

    static func analizar(_ elementos: [Elemento]) -> [Int: DatosCancion] {
        var datos: [Int: DatosCancion] = [:]
        var pitchDeslizador: [Int: Double] = [:]

        for e in elementos {
            guard let cabeza = e.partes.first, let n = LectorInterfazDjay.numeroDisco(en: cabeza) else { continue }
            let nombre = cabeza.components(separatedBy: ",").first?
                .trimmingCharacters(in: .whitespaces).lowercased() ?? ""
            let valor = e.partes.count > 1 ? e.partes[1].trimmingCharacters(in: .whitespaces) : ""
            var d = datos[n] ?? DatosCancion()

            switch nombre {
            case "título", "titulo", "title":
                if e.rol == "AXStaticText", d.titulo.isEmpty { d.titulo = valor }
            case "artista", "artist":
                if e.rol == "AXStaticText", d.artista.isEmpty { d.artista = valor }
            case "duración", "duracion", "duration":
                // El texto fijo es la duración total; el botón muestra el tiempo restante o el transcurrido.
                if e.rol == "AXStaticText", d.duracion == nil, !valor.hasPrefix("-"),
                   let t = LectorInterfazDjay.primerTiempo(en: valor), t > 0 {
                    d.duracion = t
                }
            case "tonalidad", "key":
                if d.tonalidad == nil { d.tonalidad = Tonalidad.desdeTexto(valor) }
            case "tempo":
                if e.rol == "AXSlider", let p = porcentaje(valor) { pitchDeslizador[n] = p }
            default:
                // El botón del BPM se llama con el número ("130.0, Disco 1") y el del pitch con
                // el porcentaje (" 0.0%, Disco 1").
                if nombre.hasSuffix("%") {
                    if d.pitch == nil, let p = porcentaje(nombre) { d.pitch = p }
                } else if e.rol == "AXButton", d.bpm == nil, let b = Double(nombre), b > 20, b < 400 {
                    d.bpm = b
                }
            }
            datos[n] = d
        }
        for (n, p) in pitchDeslizador where datos[n]?.pitch == nil {
            datos[n]?.pitch = p
        }
        return datos.filter { !$0.value.vacio }
    }

    static func porcentaje(_ texto: String) -> Double? {
        let limpio = texto.replacingOccurrences(of: "%", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "+", with: "")
            .trimmingCharacters(in: .whitespaces)
        return Double(limpio)
    }
}

/// Lee una vez, en su propia cola, los datos de las canciones en la interfaz de djay. Se usa
/// cuando la app se abre con canciones ya cargadas: djay solo envía por OSC el título, la
/// duración y el tempo cuando cambian, así que la app no los recibiría hasta la próxima canción.
/// Necesita el permiso de Accesibilidad; solo lee, no toca nada en djay.
final class CompletadorDjay: @unchecked Sendable {

    private let cola = DispatchQueue(label: "com.leocomunicaciones.AccessiblePartnerDJ.completar", qos: .utility)

    func leer(alTerminar: @escaping @MainActor @Sendable ([Int: DatosCancion]) -> Void) {
        cola.async {
            var resultado: [Int: DatosCancion] = [:]
            if AXIsProcessTrusted(), let app = NSWorkspace.shared.runningApplications.first(where: {
                LectorInterfazDjay.identificadoresDjay.contains($0.bundleIdentifier ?? "")
            }) {
                let raiz = AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(raiz, 1.0)
                var elementos: [LecturaDatosDjay.Elemento] = []
                var visitados = 0
                Self.recorrer(raiz, profundidad: 0, visitados: &visitados, en: &elementos)
                resultado = LecturaDatosDjay.analizar(elementos)
            }
            let final = resultado
            Task { @MainActor in alTerminar(final) }
        }
    }

    /// Lo que no tiene datos de los discos: los menús y la biblioteca (tablas con miles de filas).
    /// djay responde despacio a cada consulta mientras suena la música, así que se evita recorrerlos.
    private static let rolesOmitidos: Set<String> = ["AXMenuBar", "AXMenuBarItem", "AXMenu", "AXMenuItem",
                                                     "AXSplitGroup", "AXScrollArea", "AXTable", "AXOutline",
                                                     "AXList", "AXBrowser", "AXRow"]
    private static let atributos = [kAXRoleAttribute, kAXTitleAttribute, kAXDescriptionAttribute,
                                    kAXValueAttribute, kAXHelpAttribute, kAXChildrenAttribute]

    private static func recorrer(_ e: AXUIElement, profundidad: Int, visitados: inout Int,
                                 en elementos: inout [LecturaDatosDjay.Elemento]) {
        guard profundidad <= 12, visitados <= 4_000 else { return }
        visitados += 1
        // Todos los atributos en una sola consulta a djay.
        var valores: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(e, atributos as CFArray, [], &valores) == .success,
              let lista = valores as? [AnyObject], lista.count == 6 else { return }
        let rol = lista[0] as? String ?? ""
        if rolesOmitidos.contains(rol) { return }
        let partes = lista[1...4].compactMap(Self.texto).filter { !$0.isEmpty }
        if !partes.isEmpty { elementos.append(.init(rol: rol, partes: partes)) }
        for hijo in (lista[5] as? [AXUIElement]) ?? [] {
            recorrer(hijo, profundidad: profundidad + 1, visitados: &visitados, en: &elementos)
        }
    }

    private static func texto(_ valor: AnyObject) -> String? {
        if let s = valor as? String { return s }
        if let n = valor as? NSNumber { return n.stringValue }
        return nil
    }
}
