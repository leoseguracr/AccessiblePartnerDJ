// Acciona un control de djay Pro por accesibilidad, sin tomar el foco ni mover el cursor de VoiceOver.
// Uso: djay pulsar "<descripción>"            (por ejemplo "Reproducir / Pausa, Disco 1")
//      djay subir|bajar "<descripción>" [veces] (AXIncrement / AXDecrement en un deslizador)
//      djay leer "<descripción>"               (imprime el valor)
import AppKit
import ApplicationServices
let a = CommandLine.arguments
guard a.count >= 3 else { print("uso: djay pulsar|subir|bajar|leer <descripción> [veces]"); exit(2) }
let accion = a[1], buscado = a[2], veces = a.count > 3 ? Int(a[3]) ?? 1 : 1
guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == "djay Pro" }) else { print("djay no está abierto"); exit(1) }
let raiz = AXUIElementCreateApplication(app.processIdentifier)
func texto(_ e: AXUIElement, _ n: String) -> String? {
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success, let v else { return nil }
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    return nil
}
var pendientes = [raiz], vistos = 0, hallado: AXUIElement?
while !pendientes.isEmpty, vistos < 30_000 {
    let e = pendientes.removeFirst(); vistos += 1
    if texto(e, kAXDescriptionAttribute) == buscado || texto(e, kAXTitleAttribute) == buscado { hallado = e; break }
    var v: CFTypeRef?
    if AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &v) == .success, let hijos = v as? [AXUIElement] {
        pendientes.append(contentsOf: hijos)
    }
}
guard let e = hallado else { print("no encontré «\(buscado)»"); exit(1) }
switch accion {
case "pulsar": print(AXUIElementPerformAction(e, kAXPressAction as CFString) == .success ? "pulsado" : "falló")
case "subir", "bajar":
    let ax = accion == "subir" ? kAXIncrementAction : kAXDecrementAction
    for _ in 0..<veces { _ = AXUIElementPerformAction(e, ax as CFString); usleep(60_000) }
    print("valor: \(texto(e, kAXValueAttribute) ?? "?")")
default: print("valor: \(texto(e, kAXValueAttribute) ?? "?")")
}
