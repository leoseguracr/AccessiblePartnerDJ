import SwiftUI

extension View {
    /// Ayuda del control: la dice VoiceOver después de su nombre y aparece al dejar el puntero encima.
    func ayuda(_ texto: String) -> some View {
        self.help(texto).accessibilityHint(Text(texto))
    }

    /// Título de sección navegable con VoiceOver (VO + Comando + H).
    func encabezado() -> some View {
        self.accessibilityAddTraits(.isHeader)
    }
}
