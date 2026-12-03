import SwiftUI

/// Delegado de la aplicación: arranca el modelo al abrir y garantiza que salir siempre funcione.
@MainActor
final class DelegadoApp: NSObject, NSApplicationDelegate {
    let modelo = ModeloApp()

    func applicationDidFinishLaunching(_ notification: Notification) {
        modelo.iniciar()
    }

    /// Cerrar la ventana no cierra la app: los avisos siguen funcionando.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Vigilante de cierre: si algo se traba al detener, la app sale igual a los 3 segundos.
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 3) {
            exit(0)
        }
        modelo.detener()
        return .terminateNow
    }
}

@main
struct AccessiblePartnerDJApp: App {
    @NSApplicationDelegateAdaptor(DelegadoApp.self) private var delegado

    var body: some Scene {
        Window("Accessible Partner DJ", id: VentanaPrincipal.identificador) {
            VentanaPrincipal()
                .environment(delegado.modelo)
                .environment(delegado.modelo.ajustes)
        }
        .defaultSize(width: 820, height: 600)
        .commands {
            ComandosApp(modelo: delegado.modelo)
        }

        Window("Acerca de Accessible Partner DJ", id: VistaAcerca.identificador) {
            VistaAcerca()
        }
        .windowResizability(.contentSize)

        Settings {
            VistaAjustes()
                .environment(delegado.modelo)
                .environment(delegado.modelo.ajustes)
        }

        MenuBarExtra(isInserted: Binding(
            get: { delegado.modelo.ajustes.mostrarEnBarraMenus },
            set: { delegado.modelo.ajustes.mostrarEnBarraMenus = $0 }
        )) {
            MenuBarra()
                .environment(delegado.modelo)
        } label: {
            Label("Accessible Partner DJ", systemImage: "headphones")
        }
        .menuBarExtraStyle(.menu)
    }
}

/// Menús de la app: Ver (secciones) y Avisos.
struct ComandosApp: Commands {
    let modelo: ModeloApp
    @Environment(\.openWindow) private var abrirVentana

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("Acerca de Accessible Partner DJ") { abrirVentana(id: VistaAcerca.identificador) }
        }
        CommandGroup(replacing: .newItem) {}

        CommandGroup(before: .sidebar) {
            ForEach(Array(Seccion.allCases.enumerated()), id: \.element) { indice, seccion in
                Button(seccion.titulo) { modelo.seccion = seccion }
                    .keyboardShortcut(KeyEquivalent(Character(String(indice + 1))), modifiers: .command)
            }
            Divider()
        }

        CommandMenu("Avisos") {
            Button("Decir tempos") { modelo.decirTempos() }
                .keyboardShortcut("t", modifiers: .command)
            Button("Decir tiempo restante") { modelo.decirRestante() }
                .keyboardShortcut("r", modifiers: .command)
            Button("Decir qué suena") { modelo.decirQueSuena() }
            Button("Decir la sección") { modelo.decirSeccion() }
            Button("Repetir el último aviso") { modelo.repetirUltimo() }
            Divider()
            Button("Probar aviso de fin de pista") { modelo.probarFinPista() }
            Button("Probar aviso de sección") { modelo.probarSeccion() }
            Button("Callar avisos") { modelo.anunciador.callar() }
                .keyboardShortcut(".", modifiers: .command)
        }
    }
}
