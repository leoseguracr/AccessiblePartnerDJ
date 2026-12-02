import AppKit
import ApplicationServices

/// Lectura del tiempo restante en la interfaz de djay Pro con la API de Accesibilidad.
/// Es el método de Finish Song y queda como respaldo para djay 5, que no envía OSC.
/// Solo lee los textos que djay ya expone (los mismos que lee VoiceOver), por ejemplo:
///   [AXButton] Remaining time, Disco 1 | -05:06 | Toggles elapsed/remaining time
///   [AXButton] Play / Pause, Disco 2 | Activo
final class LectorInterfazDjay: @unchecked Sendable {

    struct Lectura: Sendable, Equatable {
        let disco: Int
        let restante: Double?
        let sonando: Bool?
    }

    struct Resultado: Sendable, Equatable {
        var permiso = false
        var djayAbierto = false
        var lecturas: [Lectura] = []
        /// Discos que muestran el tiempo transcurrido en vez del restante.
        var discosEnTranscurrido: Set<Int> = []
    }

    static let identificadoresDjay: Set<String> = [
        "com.algoriddim.djay-iphone-free",
        "com.algoriddim.djay-pro-mac",
        "com.algoriddim.djay-pro",
        "com.algoriddim.djay-mac"
    ]

    private let cola = DispatchQueue(label: "com.leocomunicaciones.AccessiblePartnerDJ.interfaz")
    // Solo dentro de `cola`.
    private var appEnCache: AXUIElement?
    private var pidEnCache: pid_t = 0
    private var temporizador: DispatchSourceTimer?

    private let alLeer: @MainActor @Sendable (Resultado) -> Void

    init(alLeer: @escaping @MainActor @Sendable (Resultado) -> Void) {
        self.alLeer = alLeer
    }

    // MARK: - Permiso

    static func tienePermiso() -> Bool { AXIsProcessTrusted() }

    /// Muestra el diálogo del sistema para pedir el permiso de Accesibilidad.
    static func pedirPermiso() {
        let clave = "AXTrustedCheckOptionPrompt"
        _ = AXIsProcessTrustedWithOptions([clave: true] as CFDictionary)
    }

    static func djayAbierto() -> Bool {
        NSWorkspace.shared.runningApplications.contains { identificadoresDjay.contains($0.bundleIdentifier ?? "") }
    }

    // MARK: - Ciclo

    func iniciar() {
        cola.async { [self] in
            guard temporizador == nil else { return }
            let t = DispatchSource.makeTimerSource(queue: cola)
            t.schedule(deadline: .now() + 0.3, repeating: 0.5, leeway: .milliseconds(100))
            t.setEventHandler { [weak self] in self?.leerUnaVez() }
            t.resume()
            temporizador = t
        }
    }

    func detener() {
        cola.async { [self] in
            temporizador?.cancel()
            temporizador = nil
            appEnCache = nil
            pidEnCache = 0
        }
    }

    // MARK: - Lectura (dentro de la cola)

    private func leerUnaVez() {
        var r = Resultado()
        r.permiso = AXIsProcessTrusted()
        let app = NSWorkspace.shared.runningApplications.first {
            Self.identificadoresDjay.contains($0.bundleIdentifier ?? "")
        }
        r.djayAbierto = app != nil
        if r.permiso, let app, let elemento = elementoApp(pid: app.processIdentifier) {
            leer(elemento, en: &r)
        } else {
            appEnCache = nil
            pidEnCache = 0
        }
        let aviso = alLeer
        let final = r
        Task { @MainActor in aviso(final) }
    }

    private func elementoApp(pid: pid_t) -> AXUIElement? {
        if let a = appEnCache, pidEnCache == pid { return a }
        let a = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(a, 1.0)
        appEnCache = a
        pidEnCache = pid
        return a
    }

    private func leer(_ app: AXUIElement, en r: inout Resultado) {
        var restantes: [Int: Double] = [:]
        var sonando: [Int: Bool] = [:]
        var transcurrido: Set<Int> = []
        var visitados = 0

        recorrer(app, profundidad: 0, visitados: &visitados) { texto in
            let segmentos = texto.components(separatedBy: " | ")
            guard let cabezaOriginal = segmentos.first else { return }
            let cabeza = cabezaOriginal.lowercased()

            if cabeza.contains("play"), cabeza.contains("pause"), let n = Self.numeroDisco(en: cabezaOriginal) {
                let todo = texto.lowercased()
                sonando[n] = todo.contains("activo") || todo.contains("active") || todo.contains("playing")
                return
            }
            // Solo el primer segmento: la ayuda "Toggles elapsed/remaining time" siempre dice "remaining".
            guard cabeza.contains("time") || cabeza.contains("tiempo"), let n = Self.numeroDisco(en: cabezaOriginal) else { return }
            if cabeza.contains("remaining") || cabeza.contains("restante") {
                if restantes[n] == nil, let s = Self.primerTiempo(en: texto) { restantes[n] = s }
            } else if cabeza.contains("elapsed") || cabeza.contains("transcurrid") {
                transcurrido.insert(n)
            }
        }

        let discos = Set(restantes.keys).union(sonando.keys)
        r.lecturas = discos.sorted().map { Lectura(disco: $0, restante: restantes[$0], sonando: sonando[$0]) }
        r.discosEnTranscurrido = transcurrido.subtracting(restantes.keys)
    }

    private static let rolesOmitidos: Set<String> = ["AXMenuBar", "AXMenuBarItem", "AXMenu", "AXMenuItem"]

    private func recorrer(_ e: AXUIElement, profundidad: Int, visitados: inout Int, alTexto: (String) -> Void) {
        guard profundidad <= 45, visitados <= 9_000 else { return }
        visitados += 1
        if Self.rolesOmitidos.contains(atributo(e, kAXRoleAttribute) ?? "") { return }
        let partes = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXHelpAttribute]
            .compactMap { atributo(e, $0) }
            .filter { !$0.isEmpty }
        if !partes.isEmpty { alTexto(partes.joined(separator: " | ")) }
        for hijo in hijos(e) {
            recorrer(hijo, profundidad: profundidad + 1, visitados: &visitados, alTexto: alTexto)
        }
    }

    private func atributo(_ e: AXUIElement, _ nombre: String) -> String? {
        var valor: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, nombre as CFString, &valor) == .success, let valor else { return nil }
        if let s = valor as? String { return s }
        if let n = valor as? NSNumber { return n.stringValue }
        return nil
    }

    private func hijos(_ e: AXUIElement) -> [AXUIElement] {
        var valor: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &valor) == .success,
              let lista = valor as? [AXUIElement] else { return [] }
        return lista
    }

    // MARK: - Textos

    static func primerTiempo(en texto: String) -> Double? {
        guard let re = try? NSRegularExpression(pattern: "-?\\d{1,2}:\\d{2}(?::\\d{2})?") else { return nil }
        let rango = NSRange(texto.startIndex..., in: texto)
        guard let m = re.firstMatch(in: texto, range: rango), let r = Range(m.range, in: texto) else { return nil }
        let partes = texto[r].replacingOccurrences(of: "-", with: "").split(separator: ":").compactMap { Int($0) }
        switch partes.count {
        case 2: return Double(partes[0] * 60 + partes[1])
        case 3: return Double(partes[0] * 3_600 + partes[1] * 60 + partes[2])
        default: return nil
        }
    }

    static func numeroDisco(en texto: String) -> Int? {
        guard let re = try? NSRegularExpression(pattern: "(?:deck|disco|platine|piatto|plato|bandeja|prato)\\s*#?\\s*(\\d+)",
                                                options: [.caseInsensitive]) else { return nil }
        let rango = NSRange(texto.startIndex..., in: texto)
        guard let m = re.firstMatch(in: texto, range: rango), m.numberOfRanges >= 2,
              let r = Range(m.range(at: 1), in: texto) else { return nil }
        return Int(texto[r])
    }
}
