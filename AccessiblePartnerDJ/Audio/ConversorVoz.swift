import AVFoundation

/// Pasa la voz del sintetizador (22 050 Hz) al formato del motor (48 kHz) sin cortes.
///
/// El conversor de frecuencia guarda unas muestras de cada trozo para calcular el siguiente.
/// Por eso se usa uno solo durante todo el anuncio y al final se vacía: con un conversor nuevo
/// por trozo se perdían esas muestras en cada unión y la voz sonaba sucia, con chasquidos.
/// No es seguro entre hilos: se usa solo dentro de la cola de `SalidaAudio`.
final class ConversorVoz {
    let destino: AVAudioFormat
    private var conversor: AVAudioConverter?

    init(destino: AVAudioFormat) {
        self.destino = destino
    }

    /// Empieza un anuncio nuevo: lo que quedó del anterior se descarta.
    func reiniciar() {
        conversor = nil
    }

    func convertir(_ b: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if b.format == destino { return b }
        guard b.frameLength > 0 else { return nil }
        let actual: AVAudioConverter
        if let c = conversor, c.inputFormat == b.format {
            actual = c
        } else {
            guard let c = AVAudioConverter(from: b.format, to: destino) else { return nil }
            conversor = c
            actual = c
        }
        let proporcion = destino.sampleRate / b.format.sampleRate
        let capacidad = AVAudioFrameCount(Double(b.frameLength) * proporcion + 1_024)
        guard let salida = AVAudioPCMBuffer(pcmFormat: destino, frameCapacity: capacidad) else { return nil }
        var entregado = false
        var error: NSError?
        let resultado = actual.convert(to: salida, error: &error) { _, estado in
            if entregado {
                // Sin más datos por ahora; el conversor conserva lo pendiente para el próximo trozo.
                estado.pointee = .noDataNow
                return nil
            }
            entregado = true
            estado.pointee = .haveData
            return b
        }
        guard error == nil, resultado != .error, salida.frameLength > 0 else { return nil }
        return salida
    }

    /// Termina el anuncio: devuelve las últimas muestras que quedaban dentro del conversor.
    func vaciar() -> AVAudioPCMBuffer? {
        guard let c = conversor else { return nil }
        conversor = nil
        guard let salida = AVAudioPCMBuffer(pcmFormat: destino, frameCapacity: 4_096) else { return nil }
        var error: NSError?
        let resultado = c.convert(to: salida, error: &error) { _, estado in
            estado.pointee = .endOfStream
            return nil
        }
        guard error == nil, resultado != .error, salida.frameLength > 0 else { return nil }
        return salida
    }
}
