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
                Toggle("Decir el porcentaje de pitch", isOn: $ajustes.tempoIncluirPitch)
                    .disabled(!ajustes.tempoActivo)
                Toggle("Comparar con el otro disco que suena", isOn: $ajustes.tempoComparar)
                    .disabled(!ajustes.tempoActivo)
                Toggle("Tono antes del aviso", isOn: $ajustes.tempoTono)
                    .disabled(!ajustes.tempoActivo)
                Picker("Esperar después de mover el pitch", selection: $ajustes.tempoEspera) {
                    ForEach(Ajustes.opcionesEspera, id: \.self) { s in
                        Text("\(Formato.numero(s, decimales: 1)) segundos").tag(s)
                    }
                }
                .disabled(!ajustes.tempoActivo)
                Picker("Decimales del BPM", selection: $ajustes.tempoDecimales) {
                    Text("Uno").tag(1)
                    Text("Dos").tag(2)
                }
            } header: {
                Text("Avisos de tempo").accessibilityAddTraits(.isHeader)
            } footer: {
                Text("El aviso suena cuando sueltas el pitch, no mientras lo mueves. Por ejemplo: «Disco 2, 126,5 BPM, más 2,1 por ciento, 0,4 más rápido que Disco 1». No avisa al cargar una canción.")
            }

            Section {
                Button("Decir los tempos ahora") { modelo.decirTempos() }
                    .help("Comando + T")
            }
        }
        .formStyle(.grouped)
    }
}
