import AVFoundation
import Foundation

/// Textos que se dicen y se muestran. Los números van con la coma decimal del idioma de la Mac.
enum Formato {

    static func nombreDisco(_ n: Int) -> String { String(localized: "Disco \(n)") }

    /// «a», «a y b», «a, b y c».
    static func lista(_ elementos: [String]) -> String {
        switch elementos.count {
        case 0: return ""
        case 1: return elementos[0]
        default: return elementos.dropLast().joined(separator: ", ") + String(localized: " y ") + (elementos.last ?? "")
        }
    }

    /// Los decimales van como en el idioma de la app: coma en español aunque la región sea otra
    /// (con el Mac en inglés salía "140.6 BPM", y la voz en español lo leía distinto); punto en inglés.
    static func numero(_ x: Double, decimales: Int) -> String {
        let f = NumberFormatter()
        f.locale = Idioma.locale
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.minimumFractionDigits = decimales
        f.maximumFractionDigits = decimales
        return f.string(from: NSNumber(value: x)) ?? String(format: "%.\(decimales)f", x)
    }

    // MARK: - Tiempo

    /// "3:12" para la pantalla.
    static func tiempoCorto(_ segundos: Double) -> String {
        let s = max(0, Int(segundos.rounded(.down)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// "3 minutos 12 segundos" para VoiceOver y la voz.
    static func tiempoHablado(_ segundos: Double) -> String {
        let s = max(0, Int(segundos.rounded(.down)))
        let m = s / 60, r = s % 60
        var partes: [String] = []
        if m > 0 { partes.append(m == 1 ? String(localized: "1 minuto") : String(localized: "\(m) minutos")) }
        if r > 0 || m == 0 { partes.append(r == 1 ? String(localized: "1 segundo") : String(localized: "\(r) segundos")) }
        return partes.joined(separator: " ")
    }

    // MARK: - Fin de pista

    /// Marcas que la persona escribe en la frase del aviso, en el idioma de la app. Las marcas de los
    /// dos idiomas funcionan siempre, así una frase escrita en español sigue sirviendo en inglés.
    static var marcaDisco: String { String(localized: "[disco]") }
    static var marcaSegundos: String { String(localized: "[segundos]") }
    static let marcasDisco = ["[disco]", "[deck]"]
    static let marcasSegundos = ["[segundos]", "[seconds]"]

    /// La frase original en español, tal como la guardaban las versiones anteriores. Es también
    /// la forma en que se guarda la frase original en cualquier idioma.
    static let plantillaOriginalEspanol = "[disco], quedan [segundos] segundos"
    /// La frase original en cada idioma de la app (la inglesa es su traducción en el catálogo).
    static let plantillasOriginales = [plantillaOriginalEspanol, "[deck], [seconds] seconds left"]

    /// La frase original de cualquier idioma se muestra en el idioma actual: así, quien cambia el
    /// idioma del sistema no se queda con la frase del otro idioma.
    static func plantillaParaMostrar(_ guardada: String) -> String {
        plantillasOriginales.contains(guardada) ? plantillaFinPista : guardada
    }

    /// Lo que se guarda: la frase original siempre en su forma neutra (la española).
    static func plantillaParaGuardar(_ plantilla: String) -> String {
        plantillasOriginales.contains(plantilla) ? plantillaOriginalEspanol : plantilla
    }
    static var plantillaFinPista: String { String(localized: "[disco], quedan [segundos] segundos") }

    /// Pasa una frase con el formato viejo de Finish Song (%@ y %d) a las marcas legibles.
    static func plantillaLegible(_ plantilla: String) -> String {
        plantilla
            .replacingOccurrences(of: "%@", with: marcaDisco)
            .replacingOccurrences(of: "%d", with: marcaSegundos)
    }

    static func avisoFinPista(plantilla: String, disco: Int, segundos: Int) -> String {
        let nombre = nombreDisco(disco)
        var texto = plantillaLegible(plantilla)
        var reemplazado = false
        for marca in marcasDisco where texto.localizedCaseInsensitiveContains(marca) {
            texto = texto.replacingOccurrences(of: marca, with: nombre, options: .caseInsensitive)
            reemplazado = true
        }
        for marca in marcasSegundos where texto.localizedCaseInsensitiveContains(marca) {
            texto = texto.replacingOccurrences(of: marca, with: String(segundos), options: .caseInsensitive)
            reemplazado = true
        }
        if !reemplazado || texto.trimmingCharacters(in: .whitespaces).isEmpty {
            texto = String(localized: "\(nombre), quedan \(segundos) segundos")
        }
        return texto
    }

    /// La velocidad de la voz como la dice VoiceOver: "Normal" o un porcentaje de la normal.
    static func velocidadHablada(_ velocidad: Double) -> String {
        let normal = Double(AVSpeechUtteranceDefaultSpeechRate)
        guard normal > 0 else { return numero(velocidad, decimales: 2) }
        let porcentaje = Int((velocidad / normal * 100).rounded())
        if abs(porcentaje - 100) <= 3 { return String(localized: "Normal") }
        return String(localized: "\(porcentaje) por ciento de la normal")
    }

    // MARK: - Tempo

    static func bpm(_ valor: Double, decimales: Int) -> String {
        numero(valor, decimales: decimales)
    }

    /// "más 2,1 por ciento", "menos 0,8 por ciento" o "pitch en cero".
    static func pitchHablado(_ porcentaje: Double) -> String {
        let redondeado = (porcentaje * 10).rounded() / 10
        if abs(redondeado) < 0.05 { return String(localized: "pitch en cero") }
        let signo = redondeado > 0 ? String(localized: "más") : String(localized: "menos")
        return String(localized: "\(signo) \(numero(abs(redondeado), decimales: 1)) por ciento")
    }

    /// "+2,1 %" para la pantalla.
    static func pitchCorto(_ porcentaje: Double) -> String {
        let redondeado = (porcentaje * 10).rounded() / 10
        if abs(redondeado) < 0.05 { return "0 %" }
        let signo = redondeado > 0 ? "+" : "−"
        return "\(signo)\(numero(abs(redondeado), decimales: 1)) %"
    }

    /// "0,4 más rápido que Disco 1", "1,2 más lento que Disco 1" o "igual que Disco 1".
    static func comparacion(bpm: Double, con otro: EstadoDisco, decimales: Int) -> String {
        let diferencia = bpm - otro.bpm
        let factor = pow(10, Double(decimales))
        let redondeada = (diferencia * factor).rounded() / factor
        let nombre = nombreDisco(otro.numero)
        if abs(redondeada) < 0.5 / factor { return String(localized: "igual que \(nombre)") }
        let cantidad = numero(abs(redondeada), decimales: decimales)
        return redondeada > 0 ? String(localized: "\(cantidad) más rápido que \(nombre)") : String(localized: "\(cantidad) más lento que \(nombre)")
    }

    struct OpcionesTempo {
        var decimales = 1
        var incluirPitch = true
        var comparar = true
    }

    /// Aviso completo de tempo de un disco, por ejemplo
    /// "Disco 2, 126,5 BPM, más 2,1 por ciento, 0,4 más rápido que Disco 1".
    static func avisoTempo(disco d: EstadoDisco, referencia: EstadoDisco?, opciones o: OpcionesTempo) -> String {
        var partes = ["\(nombreDisco(d.numero)), \(bpm(d.bpm, decimales: o.decimales)) BPM"]
        if o.incluirPitch, let p = d.pitchPorcentaje {
            partes.append(pitchHablado(p))
        }
        if o.comparar, let r = referencia, r.bpm > 1 {
            partes.append(comparacion(bpm: d.bpm, con: r, decimales: o.decimales))
        }
        return partes.joined(separator: ", ")
    }

    /// Agrupa los discos que quedaron con el mismo tempo (como se dice, con los decimales elegidos).
    static func agruparPorTempo(_ discos: [EstadoDisco], decimales: Int) -> [[EstadoDisco]] {
        var grupos: [String: [EstadoDisco]] = [:]
        var orden: [String] = []
        for d in discos.sorted(by: { $0.numero < $1.numero }) {
            let clave = bpm(d.bpm, decimales: decimales)
            if grupos[clave] == nil { orden.append(clave) }
            grupos[clave, default: []].append(d)
        }
        return orden.compactMap { grupos[$0] }
    }

    /// Un solo aviso para varios discos que cambiaron juntos al mismo tempo, por ejemplo
    /// "Disco 1 y Disco 2, 140,6 BPM. Disco 1, más 8,2 por ciento; Disco 2, menos 3,0 por ciento".
    static func avisoTempoJuntos(_ discos: [EstadoDisco], opciones o: OpcionesTempo) -> String {
        guard let primero = discos.first else { return "" }
        let nombres = discos.map { nombreDisco($0.numero) }
        var texto = "\(lista(nombres)), \(bpm(primero.bpm, decimales: o.decimales)) BPM"
        if o.incluirPitch {
            let pitches = discos.compactMap { d in d.pitchPorcentaje.map { "\(nombreDisco(d.numero)), \(pitchHablado($0))" } }
            if !pitches.isEmpty { texto += ". " + pitches.joined(separator: "; ") }
        }
        return texto
    }

    /// Elige el disco con el que comparar: otro disco que suena, el de fader más alto.
    static func referencia(para disco: Int, en discos: [EstadoDisco]) -> EstadoDisco? {
        discos
            .filter { $0.numero != disco && $0.sonando && $0.tieneCancion && $0.bpm > 1 }
            .max { a, b in a.fader == b.fader ? a.numero > b.numero : a.fader < b.fader }
    }

    // MARK: - Pantalla

    /// "Título, de Artista".
    static func cancion(_ d: EstadoDisco) -> String {
        switch (d.titulo.isEmpty, d.artista.isEmpty) {
        case (false, false): return String(localized: "\(d.titulo), de \(d.artista)")
        case (false, true): return d.titulo
        case (true, false): return d.artista
        case (true, true): return d.tieneCancion ? String(localized: "Canción sin título") : ""
        }
    }

    // MARK: - Secciones

    /// Cómo debe decir una voz en español los nombres de sección que djay envía en inglés, para que
    /// suenen como en inglés y no como se escriben. La clave va en minúsculas, sin espacios ni guiones.
    static let pronunciacionSecciones: [String: String] = [
        "intro": "íntro", "outro": "áutro", "verse": "vers", "chorus": "córus",
        "prechorus": "pri córus", "postchorus": "póust córus", "bridge": "brich", "hook": "juk",
        "groove": "grúv", "buildup": "bíldap", "drop": "drop", "breakdown": "bréikdaun",
        "break": "bréik", "trim": "trim", "main": "méin", "peak": "pik", "climax": "cláimax",
        "riser": "ráiser", "lift": "lift", "interlude": "ínterlud", "ending": "énding",
        "end": "end", "vocal": "vóucal", "fill": "fil", "ambient": "ámbient", "loop": "lup"
    ]

    /// El nombre de la sección para decirlo con una voz en español, sonando como en inglés.
    /// Un nombre desconocido se dice tal cual, separando las palabras pegadas ("PreDrop": "Pre Drop").
    static func seccionHablada(_ tipo: String) -> String {
        let limpio = tipo.trimmingCharacters(in: .whitespacesAndNewlines)
        let clave = limpio.lowercased().filter { $0.isLetter }
        // La pronunciación solo hace falta con la voz en español; en inglés se dice tal cual.
        if Idioma.esEspanol, let dicho = pronunciacionSecciones[clave] { return dicho }
        var resultado = ""
        for (i, c) in limpio.enumerated() {
            if i > 0, c.isUppercase, let previa = resultado.last, previa.isLowercase { resultado.append(" ") }
            resultado.append(c)
        }
        return resultado
    }

    /// Aviso de cambio de sección, por ejemplo "Disco 1, drop; después, grúv".
    static func avisoSeccion(disco: Int, tipo: String, siguiente: String,
                             incluirDisco: Bool, decirSiguiente: Bool) -> String {
        var texto = seccionHablada(tipo)
        if incluirDisco { texto = "\(nombreDisco(disco)), \(texto)" }
        let otra = siguiente.trimmingCharacters(in: .whitespaces)
        if decirSiguiente, !otra.isEmpty, otra.lowercased() != tipo.lowercased() {
            texto += String(localized: "; después, \(seccionHablada(otra))")
        }
        return texto
    }

    /// La sección para mostrarla en pantalla: "Drop. Después: Groove".
    static func seccionVisible(tipo: String, siguiente: String) -> String {
        guard !tipo.isEmpty else { return "" }
        let otra = siguiente.trimmingCharacters(in: .whitespaces)
        if otra.isEmpty || otra.lowercased() == tipo.lowercased() { return tipo }
        return String(localized: "\(tipo). Después: \(otra)")
    }
}
