import SwiftUI

/// La lista del set: las canciones que más se oyeron, con capítulos para YouTube.
struct VistaSet: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes
    /// La canción elegida en la lista (su posición).
    @State private var elegida: Int?

    var body: some View {
        @Bindable var ajustes = ajustes
        VStack(spacing: 0) {
            Form {
                Section {
                    Text(textoEstado)
                    if let s = modelo.setMostrado, !s.archivo.isEmpty {
                        Text("Archivo: \(s.archivo), en Música, \(GuardadoSets.nombreCarpeta).")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    if let error = modelo.errorSet {
                        Text(error).foregroundStyle(.orange)
                    }
                    HStack {
                        Button("Terminar el set") { modelo.terminarSet() }
                            .disabled(!modelo.setEnCurso)
                            .ayuda(String(localized: "Cierra el set ahora y guarda el archivo. \(textoAtajo)"))
                        Button("Copiar para YouTube") { modelo.copiarParaYouTube() }
                            .disabled(cantidad == 0)
                            .ayuda(String(localized: "Copia los capítulos, una línea por canción, para pegarlos en la descripción del video."))
                        Button("Abrir la carpeta de registros") { modelo.abrirCarpetaSets() }
                            .ayuda(String(localized: "Abre en el Finder la carpeta Música, \(GuardadoSets.nombreCarpeta)."))
                    }
                    // El texto visible queda fuera del control; VoiceOver lee el control una sola vez.
                    HStack {
                        Text("Desfase del video: \(textoDesfase)")
                            .accessibilityHidden(true)
                        Spacer()
                        TextField("Desfase del video en segundos", value: desfase, format: .number)
                            .labelsHidden()
                            .frame(width: 70)
                            .multilineTextAlignment(.trailing)
                            .ayuda(String(localized: "Escribe los segundos y pulsa Retorno. \(ayudaDesfase)"))
                        Stepper("Desfase del video", value: desfase,
                                in: -TextoSet.desfaseMaximo...TextoSet.desfaseMaximo)
                            .labelsHidden()
                            .accessibilityValue(textoDesfase)
                            .ayuda(String(localized: "Flecha arriba o abajo cambia de 1 en 1 segundo. \(ayudaDesfase)"))
                    }
                    .disabled(modelo.setMostrado == nil)
                } header: {
                    Text("Set").encabezado()
                }

                Section {
                    Toggle("Anotar las canciones del set", isOn: $ajustes.registroSetActivo)
                        .ayuda(String(localized: "Una canción se anota cuando es la que más se oye durante 30 segundos seguidos. El set termina solo tras 5 minutos sin música."))
                } footer: {
                    Text("Necesita OSC de djay. Cada set se guarda como texto en Música, \(GuardadoSets.nombreCarpeta), y se vuelve a escribir con cada canción nueva.")
                }
            }
            .formStyle(.grouped)
            .frame(minHeight: 250, idealHeight: 320, maxHeight: 360)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Canciones").font(.headline).encabezado()
                    .padding(.horizontal)
                    .padding(.top, 8)
                if cantidad == 0 {
                    Text("Todavía no hay canciones. El set empieza solo cuando una canción se oye 30 segundos seguidos.")
                        .foregroundStyle(.secondary)
                        .padding()
                    Spacer()
                } else {
                    // Cada fila es un solo texto (sin botones dentro): con las flechas VoiceOver
                    // dice la canción entera.
                    List(selection: $elegida) {
                        ForEach(filas, id: \.posicion) { fila in
                            Text(fila.visible)
                                .accessibilityLabel(fila.hablado)
                                .tag(fila.posicion)
                        }
                    }
                    .accessibilityLabel("Canciones del set")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private struct Fila {
        let posicion: Int
        let visible: String
        let hablado: String
    }

    private var cantidad: Int { modelo.setMostrado?.canciones.count ?? 0 }

    private var filas: [Fila] {
        guard let s = modelo.setMostrado else { return [] }
        let capitulos = TextoSet.capitulos(s)
        return s.canciones.enumerated().map { i, c in
            let capitulo = capitulos.indices.contains(i) ? capitulos[i] : TextoSet.nombre(c)
            let detalle = TextoSet.detalle(c)
            return Fila(posicion: i,
                        visible: "\(i + 1). \(capitulo)  (\(detalle))",
                        hablado: "\(i + 1). \(capitulo). \(detalle)")
        }
    }

    private var textoEstado: String {
        guard let s = modelo.setMostrado else {
            return ajustes.registroSetActivo ? String(localized: "Sin set todavía.") : String(localized: "El registro del set está apagado.")
        }
        if modelo.setEnCurso {
            return String(localized: "Set en curso desde las \(TextoSet.hora(s.inicio)), \(TextoSet.cantidad(s.canciones.count)).")
        }
        return String(localized: "Último set: \(TextoSet.resumen(s)).")
    }

    private var desfase: Binding<Int> {
        Binding(get: { modelo.setMostrado?.desfase ?? 0 },
                set: { modelo.cambiarDesfaseSet($0) })
    }

    private var textoDesfase: String {
        TextoSet.desfaseHablado(modelo.setMostrado?.desfase ?? 0)
    }

    private var ayudaDesfase: String {
        String(localized: "Se suma a cada capítulo menos el primero: positivo si empezaste a grabar el video antes que la música, negativo si empezaste después.")
    }

    private var textoAtajo: String {
        let t = ajustes.atajosTeclas[.terminarSet] ?? ""
        return t.isEmpty ? "" : String(localized: "Atajo global: \(ajustes.atajosModificadores.titulo) + \(t).")
    }
}
