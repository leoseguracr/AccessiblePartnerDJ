import SwiftUI

/// Logo de DJ Leo: versión negra en modo claro y blanca en modo oscuro.
struct LogoDJLeo: View {
    var body: some View {
        Image("LogoDJLeo")
            .resizable()
            .scaledToFit()
            .accessibilityLabel("Logo de DJ Leo: un león dentro de un triángulo invertido, bajo el nombre DJ LEO")
    }
}

/// Ventana «Acerca de Accessible Partner DJ».
struct VistaAcerca: View {
    static let identificador = "acerca"

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return String(localized: "Versión \(v) (\(b))")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text("Accessible Partner DJ").font(.title.weight(.bold)).encabezado()
                Text(version).font(.callout)
                Text("Esta app se creó para mejorar la experiencia de mezcla de quienes usan djay Pro con lectores de pantalla.")
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                LogoDJLeo().frame(height: 120)
                Text("Creada por DJ Leo, The King of the Beats").font(.headline)
                if let sitio = URL(string: "https://www.djleocr.com") {
                    Link("djleocr.com", destination: sitio)
                        .ayuda(String(localized: "Abre el sitio web de DJ Leo."))
                }
                Divider()
                Text("Licencia").font(.headline).encabezado()
                Text("Accessible Partner DJ es software libre, con licencia GPL versión 2 o posterior. Puedes usarla, compartirla, estudiar su código y modificarla. Se ofrece sin ninguna garantía.")
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let codigo = URL(string: "https://github.com/leoseguracr/AccessiblePartnerDJ") {
                    Link("Código fuente en GitHub", destination: codigo)
                        .ayuda(String(localized: "Abre el código fuente de la app en GitHub."))
                }
                if let licencia = URL(string: "https://www.gnu.org/licenses/old-licenses/gpl-2.0.html") {
                    Link("Texto de la licencia GPL versión 2", destination: licencia)
                        .ayuda(String(localized: "Abre el texto de la licencia en el sitio de GNU, en inglés."))
                }
                Divider()
                Text("djay Pro es una marca registrada de Algoriddim. Accessible Partner DJ es una app independiente, sin afiliación con Algoriddim.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Usa Ableton Link, de Ableton AG, con licencia GPL versión 2. Ableton y Link son marcas de Ableton AG.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("© 2026 DJ Leo").font(.caption)
            }
            .padding(24)
        }
        .frame(width: 460, height: 640)
    }
}
