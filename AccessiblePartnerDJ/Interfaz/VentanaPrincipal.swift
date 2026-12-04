import SwiftUI

/// Ventana principal: barra lateral con las funciones y el detalle de la elegida.
struct VentanaPrincipal: View {
    static let identificador = "principal"

    @Environment(ModeloApp.self) private var modelo
    /// El foco del teclado empieza en la lista de funciones y vuelve a ella al cambiar de sección
    /// con Comando + número; si no, quedaba en "Ocultar barra lateral" o en la ventana vacía.
    @FocusState private var listaEnfocada: Bool

    var body: some View {
        @Bindable var modelo = modelo
        NavigationSplitView {
            List(selection: Binding<Seccion?>(
                get: { modelo.seccion },
                set: { if let s = $0 { modelo.seccion = s } }
            )) {
                ForEach(Seccion.allCases) { seccion in
                    Label(seccion.titulo, systemImage: seccion.simbolo)
                        .tag(seccion)
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
            .accessibilityLabel("Funciones")
            .focused($listaEnfocada)
            .safeAreaInset(edge: .bottom) {
                EstadoConexionPie()
            }
        } detail: {
            switch modelo.seccion {
            case .enVivo: VistaEnVivo()
            case .finPista: VistaFinPista()
            case .tempo: VistaTempo()
            case .secciones: VistaSecciones()
            case .mezcla: VistaMezcla()
            case .reloj: VistaReloj()
            case .luces: VistaLuces()
            case .set: VistaSet()
            }
        }
        .navigationTitle(modelo.seccion.titulo)
        .onAppear { listaEnfocada = true }
        .onChange(of: modelo.seccion) { listaEnfocada = true }
    }
}

/// Indicador de conexión al pie de la barra lateral.
private struct EstadoConexionPie: View {
    @Environment(ModeloApp.self) private var modelo

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: modelo.conectado ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(modelo.conectado ? Color.green : Color.orange)
                .accessibilityHidden(true)
            Text(modelo.conectado ? String(localized: "Conectado con djay") : String(localized: "Sin conexión con djay"))
                .font(.callout)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(modelo.conectado ? String(localized: "Conectado con djay") : String(localized: "Sin conexión con djay"))
    }
}
