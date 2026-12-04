import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Lo que se puede hacer con un atajo global, aunque djay Pro esté al frente.
enum AccionGlobal: String, CaseIterable, Identifiable, Sendable {
    case decirTempos, decirRestante, queSuena, decirSeccion, repetir, callar, arrancarEquipos, detenerEquipos,
         cuadrar, decirMezcla, escenaSiguiente, estrobo, apagon, terminarSet
    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .decirTempos: return String(localized: "Decir los tempos")
        case .decirRestante: return String(localized: "Decir el tiempo restante")
        case .queSuena: return String(localized: "Decir qué suena")
        case .decirSeccion: return String(localized: "Decir la sección")
        case .repetir: return String(localized: "Repetir el último aviso")
        case .callar: return String(localized: "Callar los avisos")
        case .arrancarEquipos: return String(localized: "Arrancar o detener los equipos MIDI")
        case .detenerEquipos: return String(localized: "Detener los equipos MIDI ya")
        case .cuadrar: return String(localized: "Decir si el disco que entra está cuadrado")
        case .decirMezcla: return String(localized: "Decir qué se oye en la mezcla")
        case .escenaSiguiente: return String(localized: "Disparar la siguiente escena de luces")
        case .estrobo: return String(localized: "Encender o apagar el estrobo")
        case .apagon: return String(localized: "Encender o apagar el apagón de luces")
        case .terminarSet: return String(localized: "Terminar el set")
        }
    }

    var teclaPorOmision: String {
        switch self {
        case .decirTempos: return "T"
        case .decirRestante: return "R"
        case .queSuena: return "A"
        case .decirSeccion: return "S"
        case .repetir: return "U"
        case .callar: return "C"
        case .arrancarEquipos: return "P"
        case .detenerEquipos: return "X"
        case .cuadrar: return "F"
        case .decirMezcla: return "M"
        case .escenaSiguiente: return "L"
        case .estrobo: return "E"
        case .apagon: return "B"
        case .terminarSet: return "G"
        }
    }
}

/// Las teclas modificadoras de todos los atajos globales. Ninguna combinación usa Control + Opción,
/// que son las teclas de VoiceOver.
enum ModificadoresAtajo: String, CaseIterable, Identifiable, Sendable {
    case opcionMayusculasComando, controlMayusculasComando
    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .opcionMayusculasComando: return String(localized: "Opción + Mayúsculas + Comando")
        case .controlMayusculasComando: return String(localized: "Control + Mayúsculas + Comando")
        }
    }

    var carbon: UInt32 {
        switch self {
        case .opcionMayusculasComando: return UInt32(optionKey | shiftKey | cmdKey)
        case .controlMayusculasComando: return UInt32(controlKey | shiftKey | cmdKey)
        }
    }

    /// Los mismos modificadores con el formato de los menús de accesibilidad
    /// (bit 0 Mayúsculas, bit 1 Opción, bit 2 Control, bit 3 sin Comando).
    var menuAX: Int {
        switch self {
        case .opcionMayusculasComando: return 0b0011
        case .controlMayusculasComando: return 0b0101
        }
    }
}

/// Estado de un atajo, para mostrarlo y leerlo con VoiceOver.
enum EstadoAtajo: Equatable, Sendable {
    case sinAtajo
    case libre
    case repetido(con: AccionGlobal)
    case chocaConDjay(menu: String)
    case ocupado
    case desactivados
}

/// Registra los atajos globales en el sistema (funcionan con cualquier app al frente) y revisa que
/// no choquen con los menús de djay Pro ni con atajos que ya usa otra app.
@MainActor
final class AtajosGlobales {

    /// Letras posibles. La Q queda fuera: Opción + Mayúsculas + Comando + Q cierra la sesión del Mac.
    nonisolated static let teclasPosibles: [String] = "ABCDEFGHIJKLMNOPRSTUVWXYZ".map(String.init)

    nonisolated private static let firma: OSType = 0x4150444A // "APDJ"

    var alPulsar: ((AccionGlobal) -> Void)?
    private(set) var estados: [AccionGlobal: EstadoAtajo] = [:]

    private var registrados: [EventHotKeyRef] = []
    private var acciones: [UInt32: AccionGlobal] = [:]
    private var manejador: EventHandlerRef?

    /// Vuelve a registrar todos los atajos con los ajustes actuales.
    /// `atajosDjay` son los atajos de los menús de djay (letra y modificadores) con su ruta de menú.
    func aplicar(activos: Bool, modificadores: ModificadoresAtajo, teclas: [AccionGlobal: String],
                 atajosDjay: [AtajoMenu: String]) {
        quitarTodos()
        var nuevos: [AccionGlobal: EstadoAtajo] = [:]
        guard activos else {
            for a in AccionGlobal.allCases { nuevos[a] = .desactivados }
            estados = nuevos
            return
        }
        instalarManejador()
        var usadas: [String: AccionGlobal] = [:]
        for (i, accion) in AccionGlobal.allCases.enumerated() {
            let tecla = teclas[accion] ?? ""
            guard !tecla.isEmpty, let codigo = Self.codigo(de: tecla) else {
                nuevos[accion] = .sinAtajo
                continue
            }
            if let otra = usadas[tecla] {
                nuevos[accion] = .repetido(con: otra)
                continue
            }
            usadas[tecla] = accion
            if let menu = atajosDjay[AtajoMenu(letra: tecla, modificadores: modificadores.menuAX)] {
                // No se registra: djay perdería su propio atajo.
                nuevos[accion] = .chocaConDjay(menu: menu)
                continue
            }
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.firma, id: UInt32(i + 1))
            let estado = RegisterEventHotKey(codigo, modificadores.carbon, id, GetApplicationEventTarget(), 0, &ref)
            if estado == noErr, let ref {
                registrados.append(ref)
                acciones[UInt32(i + 1)] = accion
                nuevos[accion] = .libre
            } else {
                nuevos[accion] = .ocupado
            }
        }
        estados = nuevos
    }

    func quitarTodos() {
        for ref in registrados { UnregisterEventHotKey(ref) }
        registrados.removeAll()
        acciones.removeAll()
    }

    private func pulsado(_ id: UInt32) {
        guard let accion = acciones[id] else { return }
        alPulsar?(accion)
    }

    private func instalarManejador() {
        guard manejador == nil else { return }
        var tipo = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let yo = Unmanaged.passUnretained(self).toOpaque()
        // El sistema llama a este manejador en el hilo principal (el destino es la propia app).
        InstallEventHandler(GetApplicationEventTarget(), { _, evento, datos -> OSStatus in
            guard let evento, let datos else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let estado = GetEventParameter(evento, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard estado == noErr, id.signature == AtajosGlobales.firma else { return OSStatus(eventNotHandledErr) }
            let numero = id.id
            let instancia = Unmanaged<AtajosGlobales>.fromOpaque(datos).takeUnretainedValue()
            if Thread.isMainThread {
                MainActor.assumeIsolated { instancia.pulsado(numero) }
            } else {
                Task { @MainActor in instancia.pulsado(numero) }
            }
            return noErr
        }, 1, &tipo, yo, &manejador)
    }

    /// Código de tecla físico (posición ANSI; las letras están en el mismo sitio en el teclado español).
    nonisolated static func codigo(de letra: String) -> UInt32? {
        let tabla: [String: Int] = [
            "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D, "E": kVK_ANSI_E,
            "F": kVK_ANSI_F, "G": kVK_ANSI_G, "H": kVK_ANSI_H, "I": kVK_ANSI_I, "J": kVK_ANSI_J,
            "K": kVK_ANSI_K, "L": kVK_ANSI_L, "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O,
            "P": kVK_ANSI_P, "Q": kVK_ANSI_Q, "R": kVK_ANSI_R, "S": kVK_ANSI_S, "T": kVK_ANSI_T,
            "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X, "Y": kVK_ANSI_Y,
            "Z": kVK_ANSI_Z
        ]
        return tabla[letra.uppercased()].map { UInt32($0) }
    }

    /// Texto del estado de un atajo, para la pantalla y para VoiceOver.
    nonisolated static func descripcion(_ estado: EstadoAtajo?) -> String {
        switch estado {
        case .sinAtajo, .none: return String(localized: "Sin atajo")
        case .libre: return String(localized: "Funciona")
        case .repetido(let otra): return String(localized: "La misma letra ya está en «\(otra.titulo)»")
        case .chocaConDjay(let menu): return String(localized: "Choca con djay Pro: \(menu). Elige otra letra")
        case .ocupado: return String(localized: "Otra app o el sistema ya usa esta combinación. Elige otra letra")
        case .desactivados: return String(localized: "Atajos globales desactivados")
        }
    }
}

/// Un atajo de menú: letra en mayúscula y modificadores con el formato de accesibilidad.
struct AtajoMenu: Hashable, Sendable {
    let letra: String
    let modificadores: Int
}

/// Lee los atajos de los menús de djay Pro por accesibilidad, en su propia cola. Solo lee.
enum LectorAtajosDjay {
    private static let cola = DispatchQueue(label: "com.leocomunicaciones.AccessiblePartnerDJ.atajosdjay", qos: .utility)

    static func leer(alTerminar: @escaping @MainActor @Sendable ([AtajoMenu: String]) -> Void) {
        cola.async {
            var resultado: [AtajoMenu: String] = [:]
            if AXIsProcessTrusted(), let app = NSWorkspace.shared.runningApplications.first(where: {
                LectorInterfazDjay.identificadoresDjay.contains($0.bundleIdentifier ?? "")
            }) {
                let raiz = AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(raiz, 1.0)
                if let barra = valor(raiz, kAXMenuBarAttribute), CFGetTypeID(barra) == AXUIElementGetTypeID() {
                    recorrer(unsafeDowncast(barra, to: AXUIElement.self), ruta: "", profundidad: 0, en: &resultado)
                }
            }
            let final = resultado
            Task { @MainActor in alTerminar(final) }
        }
    }

    private static func valor(_ e: AXUIElement, _ atributo: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(e, atributo as CFString, &v) == .success ? v : nil
    }

    private static func recorrer(_ e: AXUIElement, ruta: String, profundidad: Int, en resultado: inout [AtajoMenu: String]) {
        guard profundidad < 6 else { return }
        for hijo in (valor(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
            let titulo = valor(hijo, kAXTitleAttribute) as? String ?? ""
            if let letra = valor(hijo, "AXMenuItemCmdChar") as? String, letra.count == 1 {
                let mods = (valor(hijo, "AXMenuItemCmdModifiers") as? Int) ?? 0
                resultado[AtajoMenu(letra: letra.uppercased(), modificadores: mods)] = ruta + titulo
            }
            let siguiente = titulo.isEmpty ? ruta : ruta + titulo + ", "
            recorrer(hijo, ruta: siguiente, profundidad: profundidad + 1, en: &resultado)
        }
    }
}
