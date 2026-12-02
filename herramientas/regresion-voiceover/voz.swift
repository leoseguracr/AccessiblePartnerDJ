// Escucha lo que dice VoiceOver (su última frase) durante N segundos, muestreando muy seguido.
// Uso: voz <segundos> [texto]. Con texto, termina con 0 en cuanto VoiceOver lo dice (sin
// importar mayúsculas), y con 1 si no lo dijo. Imprime cada frase nueva.
import Foundation
let argumentos = CommandLine.arguments
let segundos = Double(argumentos.count > 1 ? argumentos[1] : "2") ?? 2
let buscado = argumentos.count > 2 ? argumentos[2].lowercased() : nil
let script = NSAppleScript(source: "tell application \"VoiceOver\" to return content of last phrase")!
let inicio = Date()
var ultima = ""
while Date().timeIntervalSince(inicio) < segundos {
    var error: NSDictionary?
    let texto = script.executeAndReturnError(&error).stringValue ?? ""
    if texto != ultima {
        print("    VoiceOver: \(texto.prefix(150))")
        ultima = texto
        if let buscado, texto.lowercased().contains(buscado) { exit(0) }
    }
    usleep(20_000)
}
exit(buscado == nil ? 0 : 1)
