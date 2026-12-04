import SwiftUI

/// Ajustes de los avisos de tempo y pitch.
struct VistaTempo: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes

    var body: some View {
        @Bindable var ajustes = ajustes
        Form {
            Section {
                Toggle("Avisar cuando cambia el tempo de un disco", isOn: $ajustes.tempoActivo)
                    .ayuda(String(localized: "Dice el nuevo tempo cuando sueltas el pitch de un disco."))
                Toggle("Decir el porcentaje de pitch", isOn: $ajustes.tempoIncluirPitch)
                    .disabled(!ajustes.tempoActivo)
                    .ayuda(String(localized: "Agrega cuánto subiste o bajaste el pitch, por ejemplo «más 2,1 por ciento»."))
                Toggle("Comparar con el otro disco que suena", isOn: $ajustes.tempoComparar)
                    .disabled(!ajustes.tempoActivo)
                    .ayuda(String(localized: "Agrega si quedó más rápido o más lento que el otro disco que suena, y por cuánto."))
                Toggle("Tono antes del aviso", isOn: $ajustes.tempoTono)
                    .disabled(!ajustes.tempoActivo)
                    .ayuda(String(localized: "Un tono corto antes de decir el tempo."))
                Picker("Esperar después de mover el pitch", selection: $ajustes.tempoEspera) {
                    ForEach(Ajustes.opcionesEspera, id: \.self) { s in
                        Text("\(Formato.numero(s, decimales: 1)) segundos").tag(s)
                    }
                }
                .disabled(!ajustes.tempoActivo)
                .ayuda(String(localized: "Cuánto espera la app después de que dejas de mover el pitch para decir el tempo."))
                Picker("Decimales del BPM", selection: $ajustes.tempoDecimales) {
                    Text("Uno").tag(1)
                    Text("Dos").tag(2)
                }
                .ayuda(String(localized: "Con cuántos decimales se dice el tempo."))
            } header: {
                Text("Avisos de tempo").accessibilityAddTraits(.isHeader)
            } footer: {
                Text("El aviso suena cuando sueltas el pitch, no mientras lo mueves. Por ejemplo: «Disco 2, 126,5 BPM, más 2,1 por ciento, 0,4 más rápido que Disco 1». No avisa al cargar una canción.")
            }

            Section {
                Button("Decir los tempos ahora") { modelo.decirTempos() }
                    .ayuda(String(localized: "Dice el tempo de cada disco con canción. Atajo: Comando + T."))
            }
        }
        .formStyle(.grouped)
    }
}
