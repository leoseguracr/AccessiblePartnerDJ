import AppKit
import SwiftUI
import AVFoundation

/// Ventana de Ajustes (Comando + coma), con una barra lateral como la de Ajustes del Sistema.
///
/// No usa pestañas: en las pestañas de Ajustes de SwiftUI, el foco del teclado cae en el ícono de la
/// pestaña elegida y VoiceOver solo decía "botón". La lista lateral se lee bien y se recorre con flechas.
struct VistaAjustes: View {
    enum Pagina: String, CaseIterable, Identifiable {
        case general = "General"
        case voz = "Voz y sonido"
        case conexion = "Conexión con djay"

        var id: String { rawValue }

        var simbolo: String {
            switch self {
            case .general: return "gearshape"
            case .voz: return "speaker.wave.2"
            case .conexion: return "cable.connector"
            }
        }
    }

    @State private var pagina: Pagina = .general
    @FocusState private var listaEnfocada: Bool

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<Pagina?>(get: { pagina }, set: { if let p = $0 { pagina = p } })) {
                ForEach(Pagina.allCases) { p in
                    Label(p.rawValue, systemImage: p.simbolo).tag(p)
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
            }
        }
        .navigationTitle(pagina.rawValue)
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
                Toggle("Mostrar en la barra de menús", isOn: $ajustes.mostrarEnBarraMenus)
                Toggle("Abrir al iniciar sesión", isOn: Binding(
                    get: { modelo.abrirAlIniciarSesion },
                    set: { modelo.cambiarAbrirAlIniciarSesion($0) }
                ))
                Toggle("Anunciar cuando se conecta o se pierde djay", isOn: $ajustes.anunciarConexion)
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
                        Text("\(v.name), \(Locale.current.localizedString(forIdentifier: v.language) ?? v.language)")
                            .tag(v.identifier)
                    }
                }
                Slider(value: $ajustes.velocidadVoz,
                       in: Double(AVSpeechUtteranceMinimumSpeechRate)...Double(AVSpeechUtteranceMaximumSpeechRate)) {
                    Text("Velocidad")
                }
                .accessibilityValue(Formato.velocidadHablada(ajustes.velocidadVoz))
                Slider(value: $ajustes.volumen, in: 0...1) {
                    Text("Volumen")
                }
                .accessibilityValue("\(Int((ajustes.volumen * 100).rounded())) por ciento")
                Button("Probar la voz") { modelo.probarVoz() }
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
                Text(textoSalida)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Actualizar la lista de salidas") { salidas = DispositivosAudio.salidas() }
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
        case .sinIniciar: return "La salida se prepara con el primer aviso."
        case .lista(let nombre): return "Los avisos suenan por: \(nombre)."
        case .respaldo: return "La salida elegida no está disponible; los avisos van por la salida del sistema."
        case .error(let m): return "No se pudo abrir la salida de audio: \(m)"
        }
    }

    private func cargar() {
        let idioma = AVSpeechSynthesisVoice.currentLanguageCode().prefix(2)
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
                    Button("Aplicar", action: aplicar)
                        .disabled(puertoValido == nil || puertoValido == ajustes.puertoOSC)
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
                }
            } header: {
                Text("Canciones ya cargadas").accessibilityAddTraits(.isHeader)
            } footer: {
                Text("djay solo envía el título, la duración y el tempo de una canción al cargarla. Si abres esta app con canciones ya cargadas, la app los lee una vez de la pantalla de djay. Para eso necesita el permiso de Accesibilidad. Solo lee: no toca nada en djay.")
            }

            Section {
                Toggle("Leer la pantalla de djay si no llega OSC", isOn: $ajustes.respaldoAccesibilidad)
                    .onChange(of: ajustes.respaldoAccesibilidad) { modelo.cambiarRespaldo() }
                if ajustes.respaldoAccesibilidad, !modelo.permisoAccesibilidad {
                    Text("Este respaldo también necesita el permiso de Accesibilidad.")
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("Respaldo para djay 5").accessibilityAddTraits(.isHeader)
            } footer: {
                Text("djay 5 no envía OSC. Con este respaldo, la app lee el tiempo restante en la pantalla de djay, como Finish Song. El tempo y las demás funciones necesitan djay 6.")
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
