import SwiftUI

/// Menú del ícono de la barra de menús (menú estándar, accesible con VoiceOver).
struct MenuBarra: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(\.openWindow) private var abrirVentana

    var body: some View {
        Text(modelo.conectado ? String(localized: "Conectado con djay") : String(localized: "Sin conexión con djay"))

        ForEach(modelo.discosVista.filter(\.sonando)) { d in
            Text(resumen(d))
        }

        Divider()

        Button("Abrir Accessible Partner DJ") {
            abrirVentana(id: VentanaPrincipal.identificador)
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("Decir tempos") { modelo.decirTempos() }
        Button("Decir tiempo restante") { modelo.decirRestante() }
        Button("Decir qué suena") { modelo.decirQueSuena() }
        Button("Decir la sección") { modelo.decirSeccion() }

        Divider()

        SettingsLink {
            Text("Ajustes…")
        }
        Button("Salir de Accessible Partner DJ") { NSApp.terminate(nil) }
            .keyboardShortcut("q", modifiers: .command)
    }

    private func resumen(_ d: EstadoDisco) -> String {
        var partes = [Formato.nombreDisco(d.numero)]
        if let r = d.restante { partes.append(String(localized: "quedan \(Formato.tiempoCorto(r))")) }
        if d.bpm > 1 { partes.append("\(Formato.bpm(d.bpm, decimales: 1)) BPM") }
        return partes.joined(separator: ", ")
    }
}

extension EstadoDisco: Identifiable {
    var id: Int { numero }
}
