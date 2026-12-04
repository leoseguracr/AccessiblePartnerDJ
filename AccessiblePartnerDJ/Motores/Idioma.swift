import AVFoundation
import Foundation

/// El idioma en que se muestra la app y se dicen los avisos: español en una Mac en español;
/// inglés en cualquier otro idioma (el idioma de respaldo del paquete es el inglés).
enum Idioma {

    /// "es" o "en", según la localización que macOS eligió para la app.
    static var codigo: String {
        let elegido = Bundle.main.preferredLocalizations.first ?? "es"
        return elegido.hasPrefix("es") ? "es" : "en"
    }

    static var esEspanol: Bool { codigo == "es" }

    /// Números y fechas de los avisos y de la lista del set, fijos por idioma: en español, la coma
    /// decimal de Costa Rica (con la región en Estados Unidos, es_US pondría punto y la voz en español
    /// lo leería distinto); en inglés, el punto de Estados Unidos (con la región en Costa Rica, en_CR
    /// pondría coma y la voz en inglés diría «122, 4»). Se arman desde el identificador para no
    /// heredar los cambios de Ajustes del Sistema (formato de 12 horas, otro separador).
    static var locale: Locale { Locale(identifier: esEspanol ? "es_CR" : "en_US") }

    /// Para horas con formato fijo (21:30): no cambia con el idioma ni con las preferencias.
    static let posix = Locale(identifier: "en_US_POSIX")

    /// El idioma de la voz por omisión: el de la Mac si coincide con el de la app; si no, uno
    /// del idioma de la app.
    static var idiomaVoz: String {
        let sistema = AVSpeechSynthesisVoice.currentLanguageCode()
        if sistema.hasPrefix(codigo) { return sistema }
        return esEspanol ? "es-MX" : "en-US"
    }
}
