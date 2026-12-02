// Envía teclas a la app que está al frente con CGEvent.
// Uso: teclas <codigo> <veces> <ms entre pulsaciones> [mantener]
// Con "mantener", simula la tecla mantenida: una pulsación y repeticiones automáticas.
import CoreGraphics
import Foundation
let a = CommandLine.arguments
guard a.count >= 4, let codigo = CGKeyCode(a[1]), let veces = Int(a[2]), let ms = UInt32(a[3]) else { exit(2) }
let mantener = a.count > 4
let fuente = CGEventSource(stateID: .hidSystemState)
// Inicio, Fin y las flechas llevan la marca de la tecla Función; las demás teclas, ninguna
// (si no, una C después de Inicio llegaba como Función + C y abría el Centro de control).
let conFuncion: Set<CGKeyCode> = [115, 116, 119, 121, 123, 124, 125, 126]
let marcas: CGEventFlags = conFuncion.contains(codigo) ? [.maskSecondaryFn] : []
for i in 0..<veces {
    let abajo = CGEvent(keyboardEventSource: fuente, virtualKey: codigo, keyDown: true)!
    abajo.flags = marcas
    if mantener && i > 0 { abajo.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
    abajo.post(tap: .cghidEventTap)
    if !mantener {
        let arriba = CGEvent(keyboardEventSource: fuente, virtualKey: codigo, keyDown: false)!
        arriba.flags = marcas
        arriba.post(tap: .cghidEventTap)
    }
    usleep(ms * 1000)
}
if mantener {
    let arriba = CGEvent(keyboardEventSource: fuente, virtualKey: codigo, keyDown: false)!
    arriba.flags = marcas
    arriba.post(tap: .cghidEventTap)
}
