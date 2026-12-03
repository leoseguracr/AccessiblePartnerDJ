// Envía Opción + Mayúsculas + Comando + una tecla, como un atajo global, a la app que esté al frente.
// Uso: teclasatajo <codigo> [control]   (con "control", usa Control + Mayúsculas + Comando)
import CoreGraphics
import Foundation
let a = CommandLine.arguments
guard a.count >= 2, let codigo = CGKeyCode(a[1]) else { exit(2) }
let conControl = a.count > 2
let fuente = CGEventSource(stateID: .hidSystemState)
let mods: [CGKeyCode] = [55, 56, conControl ? 59 : 58]
let marcas: CGEventFlags = conControl ? [.maskCommand, .maskShift, .maskControl] : [.maskCommand, .maskShift, .maskAlternate]
for m in mods { CGEvent(keyboardEventSource: fuente, virtualKey: m, keyDown: true)?.post(tap: .cghidEventTap); usleep(20_000) }
if let abajo = CGEvent(keyboardEventSource: fuente, virtualKey: codigo, keyDown: true) { abajo.flags = marcas; abajo.post(tap: .cghidEventTap) }
usleep(30_000)
if let arriba = CGEvent(keyboardEventSource: fuente, virtualKey: codigo, keyDown: false) { arriba.flags = marcas; arriba.post(tap: .cghidEventTap) }
usleep(20_000)
for m in mods.reversed() { CGEvent(keyboardEventSource: fuente, virtualKey: m, keyDown: false)?.post(tap: .cghidEventTap); usleep(20_000) }
