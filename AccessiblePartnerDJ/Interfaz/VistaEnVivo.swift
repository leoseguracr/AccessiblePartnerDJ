import SwiftUI

/// Lo que pasa ahora en los cuatro discos.
struct VistaEnVivo: View {
    @Environment(ModeloApp.self) private var modelo

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(modelo.textoConexion)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Estado: \(modelo.textoConexion)")

                // Discos en una cuadrícula de dos columnas; no es una lista perezosa,
                // para que el cursor de VoiceOver no salte al actualizarse los datos.
                Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                    GridRow {
                        TarjetaDisco(disco: modelo.discosVista[0])
                        TarjetaDisco(disco: modelo.discosVista[1])
                    }
                    GridRow {
                        TarjetaDisco(disco: modelo.discosVista[2])
                        TarjetaDisco(disco: modelo.discosVista[3])
                    }
                }

                HStack(spacing: 12) {
                    Button("Decir tempos") { modelo.decirTempos() }
                        .ayuda(String(localized: "Dice el tempo de cada disco con canción. Atajo: Comando + T."))
                    Button("Decir tiempo restante") { modelo.decirRestante() }
                        .ayuda(String(localized: "Dice cuánto le queda a cada disco que suena. Atajo: Comando + R."))
                    Button("Decir qué suena") { modelo.decirQueSuena() }
                        .ayuda(String(localized: "Dice el título y el artista de cada disco que suena."))
                }
                .controlSize(.large)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Un disco: estado, canción, tempo y tiempo restante. Cada dato es un elemento de VoiceOver
/// y el nombre del disco es un encabezado, para saltar entre discos con el rotor.
struct TarjetaDisco: View {
    let disco: EstadoDisco
    @Environment(ModeloApp.self) private var modelo
    @Environment(Ajustes.self) private var ajustes

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: icono)
                    .foregroundStyle(colorEstado)
                    .accessibilityHidden(true)
                Text(Formato.nombreDisco(disco.numero))
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
            }

            if disco.tieneCancion {
                Text(textoEstado)
                    .foregroundStyle(colorEstado)
                let cancion = Formato.cancion(disco)
                if !cancion.isEmpty {
                    Text(cancion)
                        .lineLimit(2)
                }
                if disco.bpm > 1 {
                    Text(lineaTempoCorta)
                        .monospacedDigit()
                        .accessibilityLabel(lineaTempoHablada)
                }
                if let r = disco.restante {
                    Text("Quedan \(Formato.tiempoCorto(r))")
                        .monospacedDigit()
                        .accessibilityLabel("Quedan \(Formato.tiempoHablado(r))")
                }
                let seccion = Formato.seccionVisible(tipo: disco.seccion, siguiente: disco.seccionSiguiente)
                if disco.sonando, !seccion.isEmpty {
                    Text("Sección: \(seccion)")
                        .lineLimit(2)
                }
                if disco.restante == nil, modelo.discosEnTranscurrido.contains(disco.numero) {
                    Text("Pon el contador de este disco en tiempo restante.")
                        .foregroundStyle(.orange)
                }
            } else if modelo.discosSinDatos.contains(disco.numero) {
                Text(textoEstado)
                    .foregroundStyle(colorEstado)
                Text("djay no envió los datos de esta canción. Vuelve a cargarla en djay, o da permiso de Accesibilidad para que la app los lea.")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Dar permiso de Accesibilidad") { modelo.pedirPermisoAccesibilidad() }
                    .ayuda(String(localized: "Abre el aviso de macOS para dar permiso de Accesibilidad a esta app."))
            } else {
                Text("Vacío")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(disco.sonando ? Color.accentColor.opacity(0.7) : Color.secondary.opacity(0.25),
                              lineWidth: disco.sonando ? 2 : 1)
                .accessibilityHidden(true)
        )
        .accessibilityElement(children: .contain)
    }

    private var textoEstado: String { disco.sonando ? String(localized: "Sonando") : String(localized: "En pausa") }

    private var icono: String {
        if !disco.tieneCancion, !disco.sonando { return "circle.dashed" }
        return disco.sonando ? "play.circle.fill" : "pause.circle"
    }

    private var colorEstado: Color {
        if !disco.tieneCancion, !disco.sonando { return .secondary }
        return disco.sonando ? .green : .secondary
    }

    private var lineaTempoCorta: String {
        var partes = ["\(Formato.bpm(disco.bpm, decimales: ajustes.tempoDecimales)) BPM"]
        if let p = disco.pitchPorcentaje { partes.append(Formato.pitchCorto(p)) }
        if let t = Tonalidad.nombre(disco.tonalidad ?? disco.tonalidadCancion) { partes.append(t) }
        return partes.joined(separator: "  ·  ")
    }

    private var lineaTempoHablada: String {
        var partes = ["\(Formato.bpm(disco.bpm, decimales: ajustes.tempoDecimales)) BPM"]
        if let p = disco.pitchPorcentaje { partes.append(Formato.pitchHablado(p)) }
        if let t = Tonalidad.nombre(disco.tonalidad ?? disco.tonalidadCancion) { partes.append(t) }
        return partes.joined(separator: ", ")
    }
}
