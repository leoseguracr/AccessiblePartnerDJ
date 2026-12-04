import SwiftUI

/// Ajustes del aviso de fin de pista.
struct VistaFinPista: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes

    var body: some View {
        @Bindable var ajustes = ajustes
        Form {
            Section {
                Toggle("Avisar cuando una canción está por terminar", isOn: $ajustes.finPistaActivo)
                    .ayuda(String(localized: "Avisa cuando a una canción le quedan los segundos elegidos."))
                // El texto visible queda fuera del control; VoiceOver lee el control una sola vez:
                // su nombre y el valor en segundos.
                HStack {
                    Text("Primer aviso: \(ajustes.segundosAviso) segundos antes del final")
                        .accessibilityHidden(true)
                    Spacer()
                    Stepper("Primer aviso", value: $ajustes.segundosAviso, in: 5...300, step: 5)
                        .labelsHidden()
                        .accessibilityValue("\(ajustes.segundosAviso) segundos antes del final")
                        .ayuda(String(localized: "Flecha arriba o abajo cambia de 5 en 5 segundos."))
                }
                .disabled(!ajustes.finPistaActivo)
                Toggle("Segundo aviso, más cerca del final", isOn: $ajustes.segundoAvisoActivo)
                    .disabled(!ajustes.finPistaActivo)
                    .ayuda(String(localized: "Otro aviso cuando falta todavía menos, por ejemplo a los 10 segundos."))
                // El texto visible queda fuera del control; VoiceOver lee el control una sola vez:
                // su nombre y el valor en segundos.
                HStack {
                    Text("Segundo aviso: \(ajustes.segundosSegundoAviso) segundos antes del final")
                        .accessibilityHidden(true)
                    Spacer()
                    Stepper("Segundo aviso", value: $ajustes.segundosSegundoAviso, in: 3...120, step: 1)
                        .labelsHidden()
                        .accessibilityValue("\(ajustes.segundosSegundoAviso) segundos antes del final")
                        .ayuda(String(localized: "Flecha arriba o abajo cambia de 1 en 1 segundo."))
                }
                .disabled(!ajustes.finPistaActivo || !ajustes.segundoAvisoActivo)
                if ajustes.segundoAvisoActivo, ajustes.segundosSegundoAviso >= ajustes.segundosAviso {
                    Text("El segundo aviso debe ser menor que el primero para sonar.")
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("Aviso de fin de pista").accessibilityAddTraits(.isHeader)
            } footer: {
                Text("Funciona con los cuatro discos y aunque djay muestre el tiempo transcurrido.")
            }

            Section {
                Toggle("Voz", isOn: $ajustes.vozActiva)
                    .ayuda(String(localized: "Dice el aviso con voz. Sin voz, solo suena el tono."))
                Toggle("Tono antes de la voz", isOn: $ajustes.tonoActivo)
                    .ayuda(String(localized: "Un tono corto antes del aviso hablado."))
                TextField("Frase del aviso", text: $ajustes.plantilla)
                    .ayuda(String(localized: "Escribe disco entre corchetes donde va el nombre del disco, y segundos entre corchetes donde van los segundos."))
                Text("Escribe [disco] donde va el nombre del disco y [segundos] donde van los segundos. Por ejemplo: «[disco], quedan [segundos] segundos».")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Volver a la frase original") { ajustes.plantilla = Formato.plantillaFinPista }
                    .disabled(ajustes.plantilla == Formato.plantillaFinPista)
                    .ayuda(String(localized: "Vuelve a la frase «[disco], quedan [segundos] segundos»."))
            } header: {
                Text("Cómo avisar").accessibilityAddTraits(.isHeader)
            }

            Section {
                Button("Probar aviso") { modelo.probarFinPista() }
                    .ayuda(String(localized: "Suena un aviso de ejemplo con los ajustes elegidos."))
            }
        }
        .formStyle(.grouped)
    }
}
