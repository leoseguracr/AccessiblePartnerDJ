// Envía una tecla con Comando a la app que está al frente con CGEvent.
// Uso: teclascmd <codigo>
import CoreGraphics
import Foundation
let a = CommandLine.arguments
guard a.count >= 2, let codigo = CGKeyCode(a[1]) else { exit(2) }
let fuente = CGEventSource(stateID: .hidSystemState)
let cmd: CGKeyCode = 55
CGEvent(keyboardEventSource: fuente, virtualKey: cmd, keyDown: true)!.post(tap: .cghidEventTap)
usleep(30_000)
let abajo = CGEvent(keyboardEventSource: fuente, virtualKey: codigo, keyDown: true)!
abajo.flags = .maskCommand
abajo.post(tap: .cghidEventTap)
let arriba = CGEvent(keyboardEventSource: fuente, virtualKey: codigo, keyDown: false)!
arriba.flags = .maskCommand
arriba.post(tap: .cghidEventTap)
usleep(30_000)
CGEvent(keyboardEventSource: fuente, virtualKey: cmd, keyDown: false)!.post(tap: .cghidEventTap)
