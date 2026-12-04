import SwiftUI

/// Ayudas de mezcla: modo interno (djay mezcla) o externo (mezcladora como la Xone:96), faders,
/// crossfader, alertas, aviso al cargar, efectos, loops, Neural Mix y la ayuda para cuadrar.
struct VistaMezcla: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes

    var body: some View {
        @Bindable var ajustes = ajustes
        Form {
            Section {
                Picker("Dónde se hace la mezcla", selection: $ajustes.modoMezcla) {
                    ForEach(ModoMezcla.allCases) { Text($0.titulo).tag($0) }
                }
                .ayuda(String(localized: "Interno si mezclas en djay, con o sin controladora. Externo si cada disco sale por su canal de una mezcladora."))
            } header: {
                Text("Modo de mezcla").encabezado()
            } footer: {
                Text(ajustes.modoMezcla.descripcion)
            }

            if ajustes.modoMezcla == .interno {
                seccionesInterno
            } else {
                seccionesExterno
            }

            seccionesAyudas
        }
        .formStyle(.grouped)
        .onChange(of: ajustes.modoMezcla) { modelo.aplicarModoMezcla() }
    }

    /// Modo interno: el crossfader de djay.
    @ViewBuilder private var seccionesInterno: some View {
        Section {
            Text("Crossfader de djay: \(modelo.textoCrossfaderDjay)")
            ForEach(1...4, id: \.self) { n in
                Picker("Crossfader de djay del \(Formato.nombreDisco(n))", selection: ladoBinding(n, djay: true)) {
                    ForEach(LadoCrossfader.allCases) { Text($0.titulo).tag($0) }
                }
                .ayuda(String(localized: "El lado del crossfader al que está asignado este disco en djay."))
            }
        } header: {
            Text("Crossfader de djay").encabezado()
        } footer: {
            Text("djay no avisa a qué lado del crossfader está asignado cada disco: elige aquí lo mismo que en djay. Con Sin crossfader, el crossfader no afecta a ese disco.")
        }
    }

    /// Modo externo: faders y crossfader de la mezcladora, leídos por MIDI.
    @ViewBuilder private var seccionesExterno: some View {
            Section {
                Text(textoEquipos)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if let error = modelo.errorMIDI {
                    Text(error).foregroundStyle(.orange)
                }
                ForEach(ObjetivoMezcla.allCases) { objetivo in
                    FilaFader(objetivo: objetivo)
                }
            } header: {
                Text("Mezcladora externa").encabezado()
            } footer: {
                Text("Conecta la mezcladora a la Mac por USB. En la Xone:96 mandan MIDI los faders de los canales 1 a 4 y el crossfader; los faders A y B no. La mezcladora no avisa dónde está un fader hasta que se mueve: al empezar, mueve cada fader una vez. Mientras no se sepa dónde está un fader, la app no da ese disco por cerrado.")
            }

            Section {
                ForEach(1...4, id: \.self) { n in
                    Picker("Crossfader de la mezcladora del \(Formato.nombreDisco(n))", selection: ladoBinding(n, djay: false)) {
                        ForEach(LadoCrossfader.allCases) { Text($0.titulo).tag($0) }
                    }
                    .ayuda(String(localized: "El lado al que está asignado en la mezcladora el canal de este disco."))
                }
            } header: {
                Text("Crossfader de la mezcladora").encabezado()
            } footer: {
                Text("Los interruptores de asignación del crossfader de la Xone:96 no mandan MIDI: elige aquí el mismo lado. Si no usas el crossfader, déjalo en Sin crossfader.")
            }
    }

    /// Ayudas que sirven en los dos modos.
    @ViewBuilder private var seccionesAyudas: some View {
        @Bindable var ajustes = ajustes
            Section {
                Toggle("Avisar si hay silencio en la pista", isOn: $ajustes.alertaSilencio)
                    .ayuda(String(localized: "Avisa si hay discos sonando pero ninguno se oye, porque sus faders están abajo o el crossfader los corta, durante más de 2 segundos."))
                Toggle("Avisar si un disco satura", isOn: $ajustes.alertaSaturacion)
                    .ayuda(String(localized: "Avisa si la señal de un disco que se oye llega al máximo de djay."))
                Toggle("Avisar si la pista termina sin otro disco listo", isOn: $ajustes.alertaRelevo)
                    .ayuda(String(localized: "Avisa si al disco que más se oye le queda poco y ningún otro disco tiene una canción cargada."))
                Picker("Cuándo revisar el relevo", selection: $ajustes.segundosRelevo) {
                    ForEach(Ajustes.opcionesRelevo, id: \.self) { s in
                        Text("\(s) segundos antes del final").tag(s)
                    }
                }
                .disabled(!ajustes.alertaRelevo)
                .ayuda(String(localized: "Cuánto antes del final se revisa si hay otro disco listo."))
            } header: {
                Text("Alertas").encabezado()
            }

            Section {
                Toggle("Decir los datos de la canción al cargarla", isOn: $ajustes.anunciarCarga)
                    .ayuda(String(localized: "Título, artista, tempo, tonalidad y duración."))
                Toggle("Decir si la tonalidad combina", isOn: $ajustes.cargaCompatibilidad)
                    .disabled(!ajustes.anunciarCarga)
                    .ayuda(String(localized: "Compara con el disco que más se oye, según la rueda de Camelot."))
            } header: {
                Text("Al cargar una canción").encabezado()
            }

            Section {
                Toggle("Avisar los loops", isOn: $ajustes.anunciarLoops)
                    .ayuda(String(localized: "Por ejemplo: «Disco 1: loop de 4 tiempos»."))
                Toggle("Avisar los efectos", isOn: $ajustes.anunciarEfectos)
                    .ayuda(String(localized: "Por ejemplo: «Disco 2: Echo activado». Los nombres de los efectos llegan de djay en inglés. Si djay todavía no mandó el nombre, la app dice el número: «Disco 2: efecto 1 activado»."))
                Toggle("Avisar los cambios de Neural Mix", isOn: $ajustes.anunciarNeural)
                    .ayuda(String(localized: "Por ejemplo: «Disco 1: sin voces» o «solo batería»."))
            } header: {
                Text("Efectos, loops y Neural Mix").encabezado()
            }

            Section {
                Button("Decir si el disco que entra está cuadrado") { modelo.decirCuadre() }
                    .ayuda(String(localized: "Compara el otro disco que suena con el que más se oye: diferencia de tempo y si sus tiempos van adelantados o atrasados, en milisegundos."))
                Button("Decir qué se oye en la mezcla") { modelo.decirMezcla() }
                    .ayuda(String(localized: "Dice qué discos se oyen y cuáles suenan con el fader abajo."))
                Toggle("Avisos de cada disco por su lado", isOn: $ajustes.avisosPorLado)
                    .ayuda(String(localized: "La voz de los discos 1 y 3 suena por la izquierda y la de los discos 2 y 4 por la derecha."))
            } header: {
                Text("Ayudas").encabezado()
            } footer: {
                Text(textoAtajos)
            }
    }

    private var textoEquipos: String {
        if modelo.fuentesMIDI.isEmpty { return String(localized: "No hay equipos MIDI conectados.") }
        return String(localized: "Equipos MIDI conectados: ") + modelo.fuentesMIDI.joined(separator: ", ") + "."
    }

    private func ladoBinding(_ n: Int, djay: Bool) -> Binding<LadoCrossfader> {
        Binding(get: { (djay ? ajustes.ladosDjay[n] : ajustes.mezclaLados[n]) ?? .ninguno },
                set: { if djay { ajustes.ladosDjay[n] = $0 } else { ajustes.mezclaLados[n] = $0 } })
    }

    private var textoAtajos: String {
        let mods = ajustes.atajosModificadores.titulo
        func atajo(_ a: AccionGlobal) -> String {
            let t = ajustes.atajosTeclas[a] ?? ""
            return t.isEmpty ? String(localized: "sin atajo") : "\(mods) + \(t)"
        }
        return String(localized: "Atajos globales: \(atajo(.cuadrar)) dice si el disco que entra está cuadrado; \(atajo(.decirMezcla)) dice qué se oye. Se cambian en Ajustes, Atajos.")
    }
}

/// Un fader de la mezcladora: su estado y los botones para aprenderlo u olvidarlo.
private struct FilaFader: View {
    @Environment(ModeloApp.self) private var modelo
    let objetivo: ObjetivoMezcla

    var body: some View {
        let aprendiendo = modelo.aprendiendo == objetivo
        VStack(alignment: .leading, spacing: 6) {
            Text("\(objetivo.titulo): \(modelo.textoFader(objetivo))")
            if let control = modelo.descripcionControl(objetivo) {
                Text(control)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack {
                if aprendiendo {
                    Button("Cancelar el aprendizaje") { modelo.cancelarAprendizaje() }
                } else {
                    Button("Aprender el \(objetivo.titulo.lowercased())") { modelo.aprender(objetivo) }
                        .ayuda(String(localized: "Después de pulsarlo, mueve ese fader de la mezcladora de arriba abajo."))
                }
                Button("Olvidar el \(objetivo.titulo.lowercased())") { modelo.olvidar(objetivo) }
                    .disabled(modelo.descripcionControl(objetivo) == nil)
            }
        }
    }
}
