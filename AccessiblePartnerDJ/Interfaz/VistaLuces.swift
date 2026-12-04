import SwiftUI

/// Luces con SoundSwitch: el ritmo y la mezcla de djay por OS2L, y escenas por MIDI.
struct VistaLuces: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes

    var body: some View {
        @Bindable var ajustes = ajustes
        Form {
            Section {
                Toggle("Enviar el ritmo y la mezcla a SoundSwitch", isOn: $ajustes.lucesOS2L)
                    .onChange(of: ajustes.lucesOS2L) { modelo.aplicarLuces() }
                    .ayuda(String(localized: "SoundSwitch recibe cada tiempo del disco que más se oye, su tempo y qué discos se oyen, y sus luces siguen la mezcla de djay."))
                Text(modelo.textoSoundSwitch)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                // El texto visible queda fuera del control; VoiceOver lee el control una sola vez.
                HStack {
                    Text("Adelantar los tiempos: \(textoAdelanto)")
                        .accessibilityHidden(true)
                    Spacer()
                    Stepper("Adelantar los tiempos", value: $ajustes.lucesAdelantoMs,
                            in: 0...(Ajustes.opcionesAdelantoLuces.last ?? 200), step: 10)
                        .labelsHidden()
                        .accessibilityValue(textoAdelanto)
                        .ayuda(String(localized: "Si las luces cambian un poco después del golpe, adelanta los tiempos. Flecha arriba o abajo cambia de 10 en 10 milisegundos."))
                }
                .disabled(!ajustes.lucesOS2L)
            } header: {
                Text("SoundSwitch").encabezado()
            } footer: {
                Text("En SoundSwitch, abre las preferencias, elige VirtualDJ como entrada con conexión automática y desactiva la mezcladora externa. djay no envía la ruta de las canciones, así que SoundSwitch sigue el ritmo con sus Autoloops y no con los guiones de luces de cada canción.")
            }

            Section {
                Toggle("Activar las escenas por MIDI", isOn: $ajustes.lucesMIDI)
                    .onChange(of: ajustes.lucesMIDI) { modelo.aplicarLuces() }
                    .ayuda(String(localized: "Crea el puerto MIDI «\(SalidaMIDILuces.nombrePuerto)» para disparar escenas de SoundSwitch."))
                if let error = modelo.errorLuces {
                    Text(error).foregroundStyle(.orange)
                }
                Toggle("Decir la escena al dispararla", isOn: $ajustes.lucesAnunciar)
                    .disabled(!ajustes.lucesMIDI)
                ForEach(0..<EscenasLuces.cantidad, id: \.self) { i in
                    HStack {
                        TextField("Nombre de la escena \(i + 1)", text: nombreBinding(i))
                            .ayuda(String(localized: "El nombre que dice la app al disparar esta escena."))
                        Button("Disparar \(nombre(i))") { modelo.disparar(escena: i) }
                            .disabled(!ajustes.lucesMIDI)
                    }
                }
            } header: {
                Text("Escenas").encabezado()
            } footer: {
                Text("En SoundSwitch, activa «\(SalidaMIDILuces.nombrePuerto)» como entrada MIDI. Para enseñarle una escena: haz clic derecho en una escena o un Autoloop de SoundSwitch y luego pulsa aquí el botón Disparar que le corresponde. \(textoAtajos)")
            }

            Section {
                ForEach(EfectoLuces.allCases) { efecto in
                    Toggle(efecto.titulo, isOn: efectoBinding(efecto))
                        .disabled(!ajustes.lucesMIDI)
                        .ayuda(String(localized: "Se enciende y se queda encendido hasta que lo apagues."))
                }
            } header: {
                Text("Efectos").encabezado()
            } footer: {
                Text("Enséñale cada efecto a SoundSwitch igual que las escenas: clic derecho en el efecto y luego activa aquí su casilla.")
            }

            Section {
                Toggle("Cambiar de escena con la sección", isOn: $ajustes.lucesAutomatico)
                    .disabled(!ajustes.lucesMIDI)
                    .ayuda(String(localized: "Cuando cambia la sección del disco que más se oye, dispara la escena elegida para esa sección."))
                ForEach(SeccionLuces.allCases) { seccion in
                    Picker("Escena en \(seccion.titulo)", selection: seccionBinding(seccion)) {
                        Text("Ninguna").tag(-1)
                        ForEach(0..<EscenasLuces.cantidad, id: \.self) { i in
                            Text(nombre(i)).tag(i)
                        }
                    }
                    .disabled(!ajustes.lucesMIDI || !ajustes.lucesAutomatico)
                }
            } header: {
                Text("Escenas automáticas").encabezado()
            } footer: {
                Text("Las secciones las marca djay en cada canción.")
            }
        }
        .formStyle(.grouped)
    }

    private var textoAdelanto: String {
        ajustes.lucesAdelantoMs == 0 ? String(localized: "sin adelanto") : String(localized: "\(ajustes.lucesAdelantoMs) milisegundos")
    }

    private func nombre(_ i: Int) -> String {
        let t = ajustes.lucesEscenas.indices.contains(i) ? ajustes.lucesEscenas[i].trimmingCharacters(in: .whitespaces) : ""
        return t.isEmpty ? EscenasLuces.nombrePorOmision(i) : t
    }

    private func nombreBinding(_ i: Int) -> Binding<String> {
        Binding(get: { ajustes.lucesEscenas.indices.contains(i) ? ajustes.lucesEscenas[i] : "" },
                set: { nuevo in
                    guard ajustes.lucesEscenas.indices.contains(i) else { return }
                    ajustes.lucesEscenas[i] = String(nuevo.prefix(40))
                })
    }

    private func efectoBinding(_ efecto: EfectoLuces) -> Binding<Bool> {
        Binding(get: { modelo.efectosLuces.contains(efecto) },
                set: { encendido in
                    if encendido != modelo.efectosLuces.contains(efecto) { modelo.alternar(efecto) }
                })
    }

    private func seccionBinding(_ seccion: SeccionLuces) -> Binding<Int> {
        Binding(get: { ajustes.lucesPorSeccion[seccion] ?? -1 },
                set: { ajustes.lucesPorSeccion[seccion] = $0 >= 0 ? $0 : nil })
    }

    private var textoAtajos: String {
        let mods = ajustes.atajosModificadores.titulo
        func atajo(_ a: AccionGlobal) -> String {
            let t = ajustes.atajosTeclas[a] ?? ""
            return t.isEmpty ? String(localized: "sin atajo") : "\(mods) + \(t)"
        }
        return String(localized: "Atajos globales: \(atajo(.escenaSiguiente)) dispara la siguiente escena; \(atajo(.estrobo)) enciende o apaga el estrobo; \(atajo(.apagon)) el apagón.")
    }
}
