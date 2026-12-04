import SwiftUI

/// Reloj MIDI para equipos de hardware (cajas de ritmos, sintetizadores) y su arranque a tiempo.
struct VistaReloj: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes

    var body: some View {
        @Bindable var ajustes = ajustes
        let estado = modelo.estadoReloj
        Form {
            Section {
                Toggle("Enviar reloj MIDI a los equipos conectados", isOn: $ajustes.relojActivo)
                    .onChange(of: ajustes.relojActivo) { modelo.aplicarReloj() }
                    .ayuda(String(localized: "Los equipos MIDI de hardware conectados, como una caja de ritmos, siguen el tempo de djay."))
                Text(textoEquipos(estado))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                // El texto visible queda fuera del control; VoiceOver lee el control una sola vez.
                HStack {
                    Text("Adelantar el reloj: \(textoAdelanto)")
                        .accessibilityHidden(true)
                    Spacer()
                    Stepper("Adelantar el reloj", value: $ajustes.relojAdelantoMs,
                            in: Ajustes.opcionesAdelanto[0]...(Ajustes.opcionesAdelanto.last ?? 100), step: 5)
                        .labelsHidden()
                        .accessibilityValue(textoAdelanto)
                        .onChange(of: ajustes.relojAdelantoMs) { modelo.aplicarReloj() }
                        .ayuda(String(localized: "Si la caja de ritmos suena un poco después que djay, adelanta el reloj. Flecha arriba o abajo cambia de 5 en 5 milisegundos."))
                }
                .disabled(!ajustes.relojActivo)
                if let error = estado.error {
                    Text(error).foregroundStyle(.orange)
                }
            } header: {
                Text("Reloj MIDI").encabezado()
            } footer: {
                Text("El reloj va a todos los equipos MIDI conectados por USB o por otra interfaz de hardware. No va a otras apps ni al controlador de luces SoundSwitch.")
            }

            Section {
                Toggle("Seguir a djay por Ableton Link", isOn: $ajustes.relojLink)
                    .onChange(of: ajustes.relojLink) { modelo.aplicarReloj() }
                    .ayuda(String(localized: "Con Ableton Link activado también en djay, el reloj sigue el tempo y el compás exactos de djay."))
                Text(textoLink(estado))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if ajustes.relojLink, let error = estado.errorLink {
                    Text(error).foregroundStyle(.orange)
                }
            } header: {
                Text("Tempo").encabezado()
            } footer: {
                Text("En djay, Ableton Link se activa en el botón del volumen principal, en la barra superior. La app se une a Link solo cuando djay ya está en la sesión, para no cambiarle el tempo a djay. La primera vez, macOS pide permiso para usar la red local: hay que permitirlo.")
            }

            Section {
                Picker("Cuándo arrancar o detener", selection: $ajustes.relojMomento) {
                    ForEach(MomentoDisparo.allCases) { Text($0.titulo).tag($0) }
                }
                .ayuda(String(localized: "Al pulsar el atajo, los equipos no arrancan en ese instante sino justo en este momento de la música."))
                Picker("Largo de la frase", selection: $ajustes.frasesCompases) {
                    Text("8 compases").tag(8)
                    Text("16 compases").tag(16)
                }
                .disabled(ajustes.relojMomento != .frase)
                .ayuda(String(localized: "Es el mismo ajuste de la pantalla Secciones y frases."))
                Button(tituloBoton(estado)) { modelo.arrancarODetenerEquipos() }
                    .disabled(!ajustes.relojActivo)
                    .ayuda(String(localized: "Hace lo mismo que el atajo global. Si hay un disparo esperando, lo cancela."))
                Button("Detener los equipos ya") { modelo.detenerEquiposYa() }
                    .disabled(!ajustes.relojActivo)
                    .ayuda(String(localized: "Detiene los equipos en este instante, sin esperar."))
                Text(textoEstado(estado))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Arranque").encabezado()
            } footer: {
                Text(textoAtajos)
            }
        }
        .formStyle(.grouped)
    }

    private var textoAdelanto: String {
        let n = ajustes.relojAdelantoMs
        if n == 0 { return String(localized: "sin adelanto") }
        return n > 0 ? String(localized: "\(n) milisegundos antes") : String(localized: "\(-n) milisegundos después")
    }

    private func textoEquipos(_ e: EstadoReloj) -> String {
        if e.destinos.isEmpty { return String(localized: "No hay equipos MIDI conectados.") }
        return String(localized: "Reciben el reloj: ") + e.destinos.joined(separator: ", ") + "."
    }

    private func textoLink(_ e: EstadoReloj) -> String {
        let tempo = e.tempo > 20 ? String(localized: " Tempo del reloj: \(Formato.numero(e.tempo, decimales: 1)) BPM.") : ""
        guard e.linkActivo else {
            return String(localized: "Ableton Link apagado: el tempo sale del disco que más se oye en djay.") + tempo
        }
        switch e.pares {
        case 0:
            return String(localized: "Ableton Link activado, sin otras apps conectadas: el tempo sale del disco que más se oye en djay, y el compás se ajusta al arrancar.") + tempo
        case 1:
            return String(localized: "Ableton Link activado, con 1 app conectada: el reloj sigue su tempo y su compás.") + tempo
        default:
            return String(localized: "Ableton Link activado, con \(e.pares) apps conectadas: el reloj sigue su tempo y su compás.") + tempo
        }
    }

    private func tituloBoton(_ e: EstadoReloj) -> String {
        if e.disparo != nil { return String(localized: "Cancelar el disparo") }
        return e.enMarcha ? String(localized: "Detener los equipos") : String(localized: "Arrancar los equipos")
    }

    private func textoEstado(_ e: EstadoReloj) -> String {
        guard e.enviando else { return String(localized: "Reloj apagado.") }
        switch e.disparo {
        case .arrancar: return String(localized: "Esperando el momento para arrancar.")
        case .detener: return String(localized: "Esperando el momento para detener.")
        case nil: return e.enMarcha ? String(localized: "Equipos en marcha.") : String(localized: "Equipos detenidos; ya reciben el tempo.")
        }
    }

    private var textoAtajos: String {
        let mods = ajustes.atajosModificadores.titulo
        func atajo(_ a: AccionGlobal) -> String {
            let t = ajustes.atajosTeclas[a] ?? ""
            return t.isEmpty ? String(localized: "sin atajo") : "\(mods) + \(t)"
        }
        return String(localized: "Atajos globales: \(atajo(.arrancarEquipos)) arranca o detiene; \(atajo(.detenerEquipos)) detiene ya. Se cambian en Ajustes, Atajos.")
    }
}
