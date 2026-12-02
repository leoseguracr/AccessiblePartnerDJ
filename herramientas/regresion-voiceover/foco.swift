// Dice qué elemento de accesibilidad tiene el foco del teclado en Accessible Partner DJ: "ROL: nombre".
// El nombre es la etiqueta (descripción o título) que lee VoiceOver; vacío si no tiene.
import AppKit
import ApplicationServices
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? {
    var v: AnyObject?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
}
guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.leocomunicaciones.AccessiblePartnerDJ").first else { print("sin la app"); exit(1) }
let ax = AXUIElementCreateApplication(app.processIdentifier)
guard let f = attr(ax, kAXFocusedUIElementAttribute) else { print("ninguno: "); exit(0) }
let e = f as! AXUIElement
let rol = attr(e, kAXRoleAttribute) as? String ?? "?"
let nombre = attr(e, kAXDescriptionAttribute) as? String ?? attr(e, kAXTitleAttribute) as? String ?? ""
print("\(rol): \(nombre)")
