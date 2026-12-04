import SwiftUI

/// Ajustes de los avisos de sección y de frase.
struct VistaSecciones: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes

    var body: some View {
        @Bindable var ajustes = ajustes
        Form {
            Section {
                Toggle("Avisar cuando cambia la sección", isOn: $ajustes.seccionesActivo)
                    .ayuda(String(localized: "Avisa cuando empieza otra parte de la canción, como el drop o el breakdown. djay Pro 6 envía estas secciones."))
                Picker("Cómo avisar", selection: $ajustes.seccionesModo) {
                    ForEach(ModoAvisoSeccion.allCases) { Text($0.titulo).tag($0) }
                }
                .disabled(!ajustes.seccionesActivo)
                .ayuda(String(localized: "Elige si suena un tono, se dice el nombre de la sección, o las dos cosas."))
                Toggle("Decir también la sección que sigue", isOn: $ajustes.seccionesSiguiente)
                    .disabled(!ajustes.seccionesActivo || !ajustes.seccionesModo.conVoz)
                    .ayuda(String(localized: "Por ejemplo: «drop; después, groove». djay dice qué viene, pero no cuándo."))
                Button("Probar aviso de sección") { modelo.probarSeccion() }
                    .ayuda(String(localized: "Suena un aviso de ejemplo con los ajustes elegidos."))
            } header: {
                Text("Secciones").encabezado()
            } footer: {
                Text("Los nombres llegan de djay en inglés y se dicen como suenan en inglés. El aviso suena justo cuando empieza la sección.")
            }

            Section {
                Toggle("Beep al empezar cada frase", isOn: $ajustes.frasesActivo)
                    .ayuda(String(localized: "Un beep corto en el primer tiempo de cada frase, contada desde el inicio de la sección."))
                Picker("Largo de la frase", selection: $ajustes.frasesCompases) {
                    Text("8 compases").tag(8)
                    Text("16 compases").tag(16)
                }
                .disabled(!ajustes.frasesActivo)
                .ayuda(String(localized: "Cada cuántos compases suena el beep."))
                Toggle("Cuenta regresiva de cuatro tiempos", isOn: $ajustes.frasesCuenta)
                    .disabled(!ajustes.frasesActivo)
                    .ayuda(String(localized: "Cuatro clics en el último compás antes de la frase; el cuarto es más agudo."))
                Button("Probar beep de frase") { modelo.probarFrase() }
                    .ayuda(String(localized: "Suena el beep de frase, con la cuenta regresiva si está activada."))
            } header: {
                Text("Frases").encabezado()
            } footer: {
                Text("Las frases se cuentan desde el último cambio de sección, porque en muchas canciones el compás 1 no es el inicio de una frase. Al abrir la app con una canción sonando, los beeps empiezan en el siguiente cambio de sección.")
            }

            Section {
                Picker("Avisar de", selection: $ajustes.seccionesDiscos) {
                    ForEach(DiscosSecciones.allCases) { Text($0.titulo).tag($0) }
                }
                .ayuda(String(localized: "Con dos discos sonando en una mezcla, avisar solo del que más se oye evita avisos dobles."))
                Text(textoPrincipal)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Discos").encabezado()
            }
        }
        .formStyle(.grouped)
    }

    private var textoPrincipal: String {
        guard let n = modelo.discoPrincipal else { return String(localized: "Ahora no suena ningún disco.") }
        return String(localized: "El que más se oye ahora: \(Formato.nombreDisco(n)).")
    }
}
