import Foundation

/// Un valor de un argumento OSC.
enum ValorOSC: Sendable, Equatable {
    case entero(Int64)
    case decimal(Double)
    case texto(String)
    case booleano(Bool)
    case datos(Data)
    case nulo

    /// El valor como número, si se puede interpretar así.
    var numero: Double? {
        switch self {
        case .entero(let v): return Double(v)
        case .decimal(let v): return v.isFinite ? v : nil
        case .booleano(let v): return v ? 1 : 0
        case .texto(let s): return Double(s).flatMap { $0.isFinite ? $0 : nil }
        case .datos, .nulo: return nil
        }
    }

    /// El valor como texto, si lo es.
    var texto: String? {
        switch self {
        case .texto(let s): return s
        case .entero(let v): return String(v)
        case .decimal(let v): return String(v)
        case .booleano(let v): return v ? "1" : "0"
        case .datos, .nulo: return nil
        }
    }

    /// El valor como verdadero o falso (1 o 0).
    var booleano: Bool? {
        switch self {
        case .booleano(let v): return v
        default:
            guard let n = numero else { return nil }
            return n >= 0.5
        }
    }
}

/// Un mensaje OSC: una dirección (por ejemplo `/djay/turntable1/playback/bpm`) y sus argumentos.
struct MensajeOSC: Sendable, Equatable {
    let direccion: String
    let argumentos: [ValorOSC]

    var primero: ValorOSC? { argumentos.first }
}

/// Lee paquetes OSC 1.0 (mensajes y `#bundle`) sin depender de nada externo.
/// Es tolerante: un paquete dañado se descarta sin detener la lectura de los demás.
enum LectorOSC {

    /// Límite de anidamiento de bundles, para no recorrer paquetes maliciosos sin fin.
    private static let profundidadMaxima = 8

    static func leer(_ datos: Data) -> [MensajeOSC] {
        var salida: [MensajeOSC] = []
        datos.withUnsafeBytes { (crudo: UnsafeRawBufferPointer) in
            leerElemento(crudo, desde: 0, hasta: crudo.count, profundidad: 0, salida: &salida)
        }
        return salida
    }

    // MARK: - Elementos

    private static func leerElemento(_ b: UnsafeRawBufferPointer, desde inicio: Int, hasta fin: Int,
                                     profundidad: Int, salida: inout [MensajeOSC]) {
        guard fin - inicio >= 4, fin <= b.count, inicio >= 0 else { return }
        if b[inicio] == UInt8(ascii: "#") {
            guard profundidad < profundidadMaxima else { return }
            leerBundle(b, desde: inicio, hasta: fin, profundidad: profundidad, salida: &salida)
        } else if b[inicio] == UInt8(ascii: "/") {
            if let m = leerMensaje(b, desde: inicio, hasta: fin) {
                salida.append(m)
            }
        }
    }

    private static func leerBundle(_ b: UnsafeRawBufferPointer, desde inicio: Int, hasta fin: Int,
                                   profundidad: Int, salida: inout [MensajeOSC]) {
        // "#bundle\0" (8 bytes) + etiqueta de tiempo (8 bytes) + elementos con su tamaño.
        guard let (encabezado, trasEncabezado) = leerCadena(b, desde: inicio, hasta: fin),
              encabezado == "#bundle" else { return }
        var i = trasEncabezado + 8
        while i + 4 <= fin {
            guard let tamano = leerEntero32(b, en: i, hasta: fin) else { return }
            let inicioElemento = i + 4
            guard tamano > 0, inicioElemento + Int(tamano) <= fin else { return }
            leerElemento(b, desde: inicioElemento, hasta: inicioElemento + Int(tamano),
                         profundidad: profundidad + 1, salida: &salida)
            i = inicioElemento + Int(tamano)
        }
    }

    private static func leerMensaje(_ b: UnsafeRawBufferPointer, desde inicio: Int, hasta fin: Int) -> MensajeOSC? {
        guard let (direccion, trasDireccion) = leerCadena(b, desde: inicio, hasta: fin) else { return nil }
        // Un mensaje sin etiqueta de tipos se acepta sin argumentos (OSC 1.0 antiguo).
        guard trasDireccion < fin else { return MensajeOSC(direccion: direccion, argumentos: []) }
        guard let (tipos, trasTipos) = leerCadena(b, desde: trasDireccion, hasta: fin),
              tipos.first == "," else {
            return MensajeOSC(direccion: direccion, argumentos: [])
        }
        var i = trasTipos
        var argumentos: [ValorOSC] = []
        for tipo in tipos.dropFirst() {
            switch tipo {
            case "i":
                guard let v = leerEntero32(b, en: i, hasta: fin) else { return nil }
                argumentos.append(.entero(Int64(v))); i += 4
            case "f":
                guard let v = leerEntero32(b, en: i, hasta: fin) else { return nil }
                argumentos.append(.decimal(Double(Float(bitPattern: UInt32(bitPattern: v))))); i += 4
            case "h":
                guard let v = leerEntero64(b, en: i, hasta: fin) else { return nil }
                argumentos.append(.entero(v)); i += 8
            case "d":
                guard let v = leerEntero64(b, en: i, hasta: fin) else { return nil }
                argumentos.append(.decimal(Double(bitPattern: UInt64(bitPattern: v)))); i += 8
            case "t":
                guard i + 8 <= fin else { return nil }
                i += 8
            case "s", "S":
                guard let (s, despues) = leerCadena(b, desde: i, hasta: fin) else { return nil }
                argumentos.append(.texto(TextoDjay.decodificar(s))); i = despues
            case "b":
                guard let tamano = leerEntero32(b, en: i, hasta: fin), tamano >= 0 else { return nil }
                let inicioDatos = i + 4
                guard inicioDatos + Int(tamano) <= fin else { return nil }
                let bytes = UnsafeRawBufferPointer(rebasing: b[inicioDatos..<(inicioDatos + Int(tamano))])
                argumentos.append(.datos(Data(bytes)))
                i = alinear(inicioDatos + Int(tamano))
            case "T": argumentos.append(.booleano(true))
            case "F": argumentos.append(.booleano(false))
            case "N", "I": argumentos.append(.nulo)
            case "c", "r", "m":
                guard let v = leerEntero32(b, en: i, hasta: fin) else { return nil }
                argumentos.append(.entero(Int64(v))); i += 4
            default:
                // Tipo desconocido: no se sabe cuánto ocupa, así que se conserva lo leído.
                return MensajeOSC(direccion: direccion, argumentos: argumentos)
            }
        }
        return MensajeOSC(direccion: direccion, argumentos: argumentos)
    }

    // MARK: - Primitivas

    /// Lee una cadena terminada en cero y alineada a 4 bytes. Devuelve la cadena y la posición siguiente.
    private static func leerCadena(_ b: UnsafeRawBufferPointer, desde inicio: Int, hasta fin: Int) -> (String, Int)? {
        guard inicio < fin else { return nil }
        var j = inicio
        while j < fin, b[j] != 0 { j += 1 }
        guard j < fin else { return nil }
        let bytes = UnsafeRawBufferPointer(rebasing: b[inicio..<j])
        let s = String(decoding: bytes, as: UTF8.self)
        let siguiente = alinear(j + 1)
        guard siguiente <= fin else { return (s, fin) }
        return (s, siguiente)
    }

    private static func leerEntero32(_ b: UnsafeRawBufferPointer, en i: Int, hasta fin: Int) -> Int32? {
        guard i >= 0, i + 4 <= fin else { return nil }
        var v: UInt32 = 0
        for k in 0..<4 { v = (v << 8) | UInt32(b[i + k]) }
        return Int32(bitPattern: v)
    }

    private static func leerEntero64(_ b: UnsafeRawBufferPointer, en i: Int, hasta fin: Int) -> Int64? {
        guard i >= 0, i + 8 <= fin else { return nil }
        var v: UInt64 = 0
        for k in 0..<8 { v = (v << 8) | UInt64(b[i + k]) }
        return Int64(bitPattern: v)
    }

    private static func alinear(_ n: Int) -> Int { (n + 3) & ~3 }
}

/// djay envía los textos en ASCII y escribe los caracteres especiales como secuencias "\123".
/// El manual no dice en qué base, así que se prueba en orden: bytes UTF-8 en octal,
/// bytes UTF-8 en decimal y, por último, códigos Unicode en decimal.
/// Pendiente de confirmar con una canción con tildes en la Mac de Leo.
enum TextoDjay {
    static func decodificar(_ s: String) -> String {
        guard s.contains("\\") else { return s }
        let partes = trozos(s)
        guard partes.contains(where: { if case .escape = $0 { return true }; return false }) else { return s }

        if let octal = unir(partes, base: 8) { return octal }
        if let decimal = unir(partes, base: 10) { return decimal }
        return unirComoUnicode(partes) ?? s
    }

    private enum Trozo { case literal(UInt8), escape(String) }

    private static func trozos(_ s: String) -> [Trozo] {
        let u = Array(s.utf8)
        var salida: [Trozo] = []
        var i = 0
        while i < u.count {
            if u[i] == UInt8(ascii: "\\"), i + 3 < u.count {
                let candidato = u[(i + 1)...(i + 3)]
                if candidato.allSatisfy({ $0 >= 48 && $0 <= 57 }) {
                    salida.append(.escape(String(decoding: candidato, as: UTF8.self)))
                    i += 4
                    continue
                }
            }
            salida.append(.literal(u[i]))
            i += 1
        }
        return salida
    }

    private static func unir(_ partes: [Trozo], base: Int) -> String? {
        var bytes: [UInt8] = []
        for p in partes {
            switch p {
            case .literal(let b): bytes.append(b)
            case .escape(let d):
                guard let v = Int(d, radix: base), v <= 255 else { return nil }
                bytes.append(UInt8(v))
            }
        }
        return String(bytes: bytes, encoding: .utf8)
    }

    private static func unirComoUnicode(_ partes: [Trozo]) -> String? {
        var escalares = String.UnicodeScalarView()
        for p in partes {
            switch p {
            case .literal(let b): escalares.append(Unicode.Scalar(b))
            case .escape(let d):
                guard let v = UInt32(d), let e = Unicode.Scalar(v) else { return nil }
                escalares.append(e)
            }
        }
        return String(escalares)
    }
}
