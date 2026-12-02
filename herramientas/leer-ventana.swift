// Lee (sin tocar nada ni tomar el foco) el árbol de accesibilidad de la app y lo imprime.
// Uso: swift herramientas/leer-ventana.swift [pid]
import AppKit
import ApplicationServices

let argumentos = CommandLine.arguments
let pid: pid_t
if argumentos.count > 1, let p = Int32(argumentos[1]) {
    pid = p
} else if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.leocomunicaciones.AccessiblePartnerDJ" }) {
    pid = app.processIdentifier
} else {
    print("La app no está abierta."); exit(1)
}
guard AXIsProcessTrusted() else { print("Sin permiso de Accesibilidad para este proceso."); exit(2) }
let app = AXUIElementCreateApplication(pid)
func attr(_ e: AXUIElement, _ n: String) -> String? {
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success, let v else { return nil }
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    return nil
}
func kids(_ e: AXUIElement) -> [AXUIElement] {
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &v) == .success else { return [] }
    return (v as? [AXUIElement]) ?? []
}
var n = 0
func walk(_ e: AXUIElement, _ d: Int) {
    n += 1; if n > 3000 || d > 40 { return }
    let rol = attr(e, kAXRoleAttribute) ?? "?"
    if rol == "AXMenuBar" { return }
    let partes = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXHelpAttribute].compactMap { attr(e, $0) }.filter { !$0.isEmpty }
    let sub = attr(e, kAXSubroleAttribute).map { "/\($0)" } ?? ""
    if !partes.isEmpty || rol == "AXWindow" { print(String(repeating: "  ", count: min(d, 16)) + "[\(rol)\(sub)] " + partes.joined(separator: " | ")) }
    for k in kids(e) { walk(k, d + 1) }
}
walk(app, 0)
