import AppKit
import SwiftUI
import AVFoundation

/// Ventana de Ajustes (Comando + coma), con una barra lateral como la de Ajustes del Sistema.
///
/// No usa pestañas: en las pestañas de Ajustes de SwiftUI, el foco del teclado cae en el ícono de la
/// pestaña elegida y VoiceOver solo decía "botón". La lista lateral se lee bien y se recorre con flechas.
struct VistaAjustes: View {
    enum Pagina: String, CaseIterable, Identifiable {
        case general, voz, conexion, atajos

        var id: String { rawValue }

        var titulo: String {
            switch self {
            case .general: return String(localized: "General")
            case .voz: return String(localized: "Voz y sonido")
            case .conexion: return String(localized: "Conexión con djay")
            case .atajos: return String(localized: "Atajos globales")
            }
        }

        var simbolo: String {
            switch self {
            case .general: return "gearshape"
            case .voz: return "speaker.wave.2"
            case .conexion: return "cable.connector"
            case .atajos: return "command"
            }
        }
    }

    @State private var pagina: Pagina = .general
    @FocusState private var listaEnfocada: Bool

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<Pagina?>(get: { pagina }, set: { if let p = $0 { pagina = p } })) {
                ForEach(Pagina.allCases) { p in
                    Label(p.titulo, systemImage: p.simbolo).tag(p)
                }
            }
            .accessibilityLabel("Secciones de ajustes")
            .focused($listaEnfocada)
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            switch pagina {
            case .general: AjustesGeneral()
            case .voz: AjustesVoz()
            case .conexion: AjustesConexion()
            case .atajos: AjustesAtajos()
            }
        }
        .navigationTitle(pagina.titulo)
        .frame(width: 720, height: 540)
        .defaultFocus($listaEnfocada, true)
        .task {
            // La ventana de Ajustes pone el foco en su primer control al abrirse; se lleva a la lista
            // justo después.
            try? await Task.sleep(for: .milliseconds(200))
            listaEnfocada = true
        }
    }
}

// MARK: - General

private struct AjustesGeneral: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes

    var body: some View {
        @Bindable var ajustes = ajustes
        Form {
            Section {
                Picker("Apariencia", selection: $ajustes.apariencia) {
                    ForEach(Apariencia.allCases) { Text($0.titulo).tag($0) }
                }
                .onChange(of: ajustes.apariencia) { modelo.aplicarApariencia() }
                .ayuda(String(localized: "Modo claro, modo oscuro, o automático para seguir el modo que tenga el sistema en cada momento."))
                Toggle("Mostrar en la barra de menús", isOn: $ajustes.mostrarEnBarraMenus)
                    .ayuda(String(localized: "Muestra un ícono de audífonos en la barra de menús, con los avisos más usados."))
                Toggle("Abrir al iniciar sesión", isOn: Binding(
                    get: { modelo.abrirAlIniciarSesion },
                    set: { modelo.cambiarAbrirAlIniciarSesion($0) }
                ))
                .ayuda(String(localized: "La app se abre sola cuando inicias sesión en la Mac."))
                Toggle("Anunciar cuando se conecta o se pierde djay", isOn: $ajustes.anunciarConexion)
                    .ayuda(String(localized: "Dice «Conectado con djay» al empezar a recibir datos y avisa si se pierden."))
            } header: {
                Text("General").accessibilityAddTraits(.isHeader)
            }

            Section {
                ForEach(1...4, id: \.self) { n in
                    Toggle("Vigilar el \(Formato.nombreDisco(n).lowercased())", isOn: Binding(
                        get: { ajustes.discos.contains(n) },
                        set: { activo in
                            if activo { ajustes.discos.insert(n) } else { ajustes.discos.remove(n) }
                        }
                    ))
                    .ayuda(String(localized: "Si está desmarcado, la app no avisa nada de este disco."))
                }
            } header: {
                Text("Discos que vigila la app").accessibilityAddTraits(.isHeader)
            } footer: {
                Text("Los avisos de fin de pista y de tempo solo suenan para los discos marcados.")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Voz y sonido

private struct AjustesVoz: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes
    @State private var voces: [AVSpeechSynthesisVoice] = []
    @State private var salidas: [DispositivoSalida] = []

    var body: some View {
        @Bindable var ajustes = ajustes
        Form {
            Section {
                Picker("Voz", selection: $ajustes.vozIdentificador) {
                    Text("Voz del sistema").tag("")
                    ForEach(voces, id: \.identifier) { v in
                        Text("\(v.name), \(Idioma.locale.localizedString(forIdentifier: v.language) ?? v.language)")
                            .tag(v.identifier)
                    }
                }
                .ayuda(String(localized: "La voz que dice los avisos. Puede ser distinta de la de VoiceOver."))
                Slider(value: $ajustes.velocidadVoz,
                       in: Double(AVSpeechUtteranceMinimumSpeechRate)...Double(AVSpeechUtteranceMaximumSpeechRate)) {
                    Text("Velocidad")
                }
                .accessibilityValue(Formato.velocidadHablada(ajustes.velocidadVoz))
                .ayuda(String(localized: "Qué tan rápido hablan los avisos."))
                Slider(value: $ajustes.volumen, in: 0...1) {
                    Text("Volumen")
                }
                .accessibilityValue("\(Int((ajustes.volumen * 100).rounded())) por ciento")
                .ayuda(String(localized: "Volumen de los avisos y los tonos, sin cambiar el volumen del sistema."))
                Button("Probar la voz") { modelo.probarVoz() }
                    .ayuda(String(localized: "Dice una frase de ejemplo con la voz, la velocidad y el volumen elegidos."))
            } header: {
                Text("Voz de los avisos").accessibilityAddTraits(.isHeader)
            }

            Section {
                Picker("Salida", selection: $ajustes.salidaUID) {
                    Text("Salida del sistema").tag("")
                    ForEach(salidas) { s in
                        Text(s.nombre).tag(s.uid)
                    }
                    if !ajustes.salidaUID.isEmpty, !salidas.contains(where: { $0.uid == ajustes.salidaUID }) {
                        Text("Dispositivo desconectado").tag(ajustes.salidaUID)
                    }
                }
                .onChange(of: ajustes.salidaUID) { modelo.cambiarSalida() }
                .ayuda(String(localized: "Por dónde suenan los avisos. Si el dispositivo se desconecta, los avisos van por la salida del sistema."))
                Text(textoSalida)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Actualizar la lista de salidas") { salidas = DispositivosAudio.salidas() }
                    .ayuda(String(localized: "Vuelve a buscar dispositivos de audio, por ejemplo si acabas de conectar unos audífonos."))
            } header: {
                Text("Salida de audio").accessibilityAddTraits(.isHeader)
            } footer: {
                Text("Elige tus audífonos de monitor para que los avisos no salgan por la sala. VoiceOver sigue saliendo por la salida del sistema.")
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: cargar)
    }

    private var textoSalida: String {
        switch modelo.estadoSalida {
        case .sinIniciar: return String(localized: "La salida se prepara con el primer aviso.")
        case .lista(let nombre): return String(localized: "Los avisos suenan por: \(nombre).")
        case .respaldo: return String(localized: "La salida elegida no está disponible; los avisos van por la salida del sistema.")
        case .error(let m): return String(localized: "No se pudo abrir la salida de audio: \(m)")
        }
    }

    private func cargar() {
        let idioma = Idioma.codigo
        voces = AVSpeechSynthesisVoice.speechVoices().sorted { a, b in
            let aPropio = a.language.hasPrefix(idioma), bPropio = b.language.hasPrefix(idioma)
            if aPropio != bPropio { return aPropio }
            return (a.language, a.name) < (b.language, b.name)
        }
        salidas = DispositivosAudio.salidas()
    }
}

// MARK: - Conexión con djay

private struct AjustesConexion: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes
    @State private var puertoTexto = ""

    var body: some View {
        @Bindable var ajustes = ajustes
        Form {
            Section {
                Text(modelo.textoConexion)
                    .fixedSize(horizontal: false, vertical: true)
                LabeledContent("Mensajes por segundo", value: String(modelo.mensajesPorSegundo))
            } header: {
                Text("Estado").accessibilityAddTraits(.isHeader)
            }

            Section {
                Text("1. En djay Pro, abre los ajustes con Comando + coma.")
                Text("2. Ve a Avanzado.")
                Text("3. Activa «Activar OSC».")
                Text("4. En dirección IP escribe 127.0.0.1.")
                Text("5. En puerto escribe \(String(ajustes.puertoOSC)).")
            } header: {
                Text("Cómo activar OSC en djay Pro 6").accessibilityAddTraits(.isHeader)
            }

            Section {
                HStack {
                    TextField("Puerto", text: $puertoTexto)
                        .frame(maxWidth: 120)
                        .onSubmit(aplicar)
                        .ayuda(String(localized: "Número de puerto entre 1024 y 65535. Debe ser el mismo que pusiste en djay."))
                    Button("Aplicar", action: aplicar)
                        .disabled(puertoValido == nil || puertoValido == ajustes.puertoOSC)
                        .ayuda(String(localized: "Empieza a escuchar en el puerto escrito."))
                }
                if puertoValido == nil {
                    Text("El puerto debe ser un número entre 1024 y 65535.")
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("Puerto de escucha").accessibilityAddTraits(.isHeader)
            } footer: {
                Text("Debe ser el mismo puerto que escribiste en djay. La app solo escucha en esta Mac.")
            }

            Section {
                if modelo.permisoAccesibilidad {
                    Text("Permiso de Accesibilidad concedido.")
                } else {
                    Text("Falta el permiso de Accesibilidad.")
                        .foregroundStyle(.orange)
                    Button("Dar permiso de Accesibilidad") { modelo.pedirPermisoAccesibilidad() }
                        .ayuda(String(localized: "Abre el aviso de macOS para dar permiso de Accesibilidad a esta app."))
                }
            } header: {
                Text("Canciones ya cargadas").accessibilityAddTraits(.isHeader)
            } footer: {
                Text("djay solo envía el título, la duración y el tempo de una canción al cargarla. Si abres esta app con canciones ya cargadas, la app los lee una vez de la pantalla de djay. Para eso necesita el permiso de Accesibilidad. Solo lee: no toca nada en djay.")
            }

            Section {
                Toggle("Avisar el tiempo restante en versiones anteriores a djay Pro 6", isOn: $ajustes.respaldoAccesibilidad)
                    .onChange(of: ajustes.respaldoAccesibilidad) { modelo.cambiarRespaldo() }
                    .ayuda(String(localized: "Solo para versiones de djay anteriores a la 6: la app lee el tiempo restante en la pantalla de djay."))
                if ajustes.respaldoAccesibilidad, !modelo.permisoAccesibilidad {
                    Text("Para esto también hace falta el permiso de Accesibilidad.")
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("Versiones anteriores a djay Pro 6").accessibilityAddTraits(.isHeader)
            } footer: {
                Text("Este soporte solo sirve para avisar el tiempo restante en versiones de djay anteriores a la 6, nada más.")
            }
        }
        .formStyle(.grouped)
        .onAppear { puertoTexto = String(ajustes.puertoOSC) }
    }

    private var puertoValido: Int? {
        guard let p = Int(puertoTexto.trimmingCharacters(in: .whitespaces)), (1024...65535).contains(p) else { return nil }
        return p
    }

    private func aplicar() {
        guard let p = puertoValido else { return }
        ajustes.puertoOSC = p
        modelo.aplicarPuerto()
    }
}

// MARK: - Atajos globales

private struct AjustesAtajos: View {
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes

    var body: some View {
        @Bindable var ajustes = ajustes
        Form {
            Section {
                Toggle("Usar atajos globales", isOn: $ajustes.atajosActivos)
                    .onChange(of: ajustes.atajosActivos) { modelo.actualizarAtajos() }
                    .ayuda(String(localized: "Los atajos funcionan aunque djay Pro u otra app esté al frente."))
                Picker("Teclas de los atajos", selection: $ajustes.atajosModificadores) {
                    ForEach(ModificadoresAtajo.allCases) { Text($0.titulo).tag($0) }
                }
                .onChange(of: ajustes.atajosModificadores) { modelo.actualizarAtajos() }
                .disabled(!ajustes.atajosActivos)
                .ayuda(String(localized: "Las teclas que se mantienen pulsadas junto con la letra. Ninguna opción usa Control + Opción, que son las teclas de VoiceOver."))
            } header: {
                Text("Atajos globales").encabezado()
            } footer: {
                Text("La app revisa los menús de djay Pro y avisa si una combinación ya la usa djay u otra app. Una combinación que choca no se activa, para que djay no pierda su atajo.")
            }

            Section {
                ForEach(AccionGlobal.allCases) { accion in
                    VStack(alignment: .leading, spacing: 4) {
                        Picker(accion.titulo, selection: tecla(accion)) {
                            Text("Sin atajo").tag("")
                            ForEach(AtajosGlobales.teclasPosibles, id: \.self) { Text($0).tag($0) }
                        }
                        .accessibilityValue(valorHablado(accion))
                        .ayuda(String(localized: "Elige la letra que se pulsa con \(ajustes.atajosModificadores.titulo)."))
                        Text(AtajosGlobales.descripcion(modelo.estadosAtajos[accion]))
                            .font(.callout)
                            .foregroundStyle(colorEstado(modelo.estadosAtajos[accion]))
                            .accessibilityHidden(true)
                    }
                    .disabled(!ajustes.atajosActivos)
                }
            } header: {
                Text("Letra de cada atajo").encabezado()
            }
        }
        .formStyle(.grouped)
    }

    private func tecla(_ accion: AccionGlobal) -> Binding<String> {
        Binding(
            get: { ajustes.atajosTeclas[accion] ?? "" },
            set: { nueva in
                ajustes.atajosTeclas[accion] = nueva
                modelo.actualizarAtajos()
            }
        )
    }

    /// VoiceOver dice la combinación completa y si funciona, sin leer otra línea aparte.
    private func valorHablado(_ accion: AccionGlobal) -> String {
        let letra = ajustes.atajosTeclas[accion] ?? ""
        let estado = AtajosGlobales.descripcion(modelo.estadosAtajos[accion])
        guard !letra.isEmpty else { return estado }
        return "\(ajustes.atajosModificadores.titulo) + \(letra). \(estado)"
    }

    private func colorEstado(_ estado: EstadoAtajo?) -> Color {
        switch estado {
        case .libre: return .secondary
        case .sinAtajo, .desactivados, .none: return .secondary
        case .repetido, .chocaConDjay, .ocupado: return .orange
        }
    }
}
