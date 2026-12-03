// Envía una tecla con modificadores a la app que está al frente.
// Uso: teclamod <codigo> [shift] [cmd] [ctrl] [alt]
import CoreGraphics
import Foundation
let a = CommandLine.arguments
guard a.count >= 2, let codigo = CGKeyCode(a[1]) else { exit(2) }
let nombres = Set(a.dropFirst(2))
var marcas: CGEventFlags = []
var mods: [CGKeyCode] = []
if nombres.contains("shift") { marcas.insert(.maskShift); mods.append(56) }
if nombres.contains("cmd") { marcas.insert(.maskCommand); mods.append(55) }
if nombres.contains("ctrl") { marcas.insert(.maskControl); mods.append(59) }
if nombres.contains("alt") { marcas.insert(.maskAlternate); mods.append(58) }
// Las flechas, Inicio y Fin llevan la marca de la tecla Función.
if [115, 116, 119, 121, 123, 124, 125, 126].contains(codigo) { marcas.insert(.maskSecondaryFn) }
let fuente = CGEventSource(stateID: .hidSystemState)
for m in mods { CGEvent(keyboardEventSource: fuente, virtualKey: m, keyDown: true)?.post(tap: .cghidEventTap); usleep(20_000) }
if let abajo = CGEvent(keyboardEventSource: fuente, virtualKey: codigo, keyDown: true) { abajo.flags = marcas; abajo.post(tap: .cghidEventTap) }
usleep(30_000)
if let arriba = CGEvent(keyboardEventSource: fuente, virtualKey: codigo, keyDown: false) { arriba.flags = marcas; arriba.post(tap: .cghidEventTap) }
usleep(20_000)
for m in mods.reversed() { CGEvent(keyboardEventSource: fuente, virtualKey: m, keyDown: false)?.post(tap: .cghidEventTap); usleep(20_000) }
