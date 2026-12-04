import CoreMIDI
import Foundation
import os

/// Puerto MIDI virtual «Accessible Partner DJ, luces». SoundSwitch lo ve como un equipo MIDI y
/// aprende sus notas (clic derecho en una escena y Aprender): así la app dispara escenas y
/// efectos de luces por su nombre.
///
/// Todo CoreMIDI se toca en `cola`.
final class SalidaMIDILuces: @unchecked Sendable {

    static let nombrePuerto = "Accessible Partner DJ, luces"

    private let cola = DispatchQueue(label: "com.leocomunicaciones.AccessiblePartnerDJ.midiLuces", qos: .userInitiated)
    private let registro = Logger(subsystem: "com.leocomunicaciones.AccessiblePartnerDJ", category: "luces")
    private let candado = OSAllocatedUnfairLock<String?>(initialState: nil)

    // Solo en `cola`.
    private var cliente = MIDIClientRef()
    private var fuente = MIDIEndpointRef()
    private var abierta = false

    /// El error al abrir el puerto, si lo hubo.
    var error: String? { candado.withLock { $0 } }

    func iniciar() {
        cola.sync {
            guard !abierta else { return }
            var c = MIDIClientRef()
            let e1 = MIDIClientCreateWithBlock("Accessible Partner DJ, luces" as CFString, &c) { _ in }
            guard e1 == noErr else { fallo(String(localized: "No se pudo abrir CoreMIDI para las luces (error \(e1)).")); return }
            var f = MIDIEndpointRef()
            let e2 = MIDISourceCreateWithProtocol(c, Self.nombrePuerto as CFString, ._1_0, &f)
            guard e2 == noErr else {
                MIDIClientDispose(c)
                fallo(String(localized: "No se pudo crear el puerto MIDI de las luces (error \(e2))."))
                return
            }
            cliente = c
            fuente = f
            abierta = true
            candado.withLock { $0 = nil }
            registro.notice("Puerto MIDI de luces abierto")
        }
    }

    func detener() {
        cola.sync {
            guard abierta else { return }
            abierta = false
            MIDIEndpointDispose(fuente)
            MIDIClientDispose(cliente)
            fuente = 0
            cliente = 0
        }
    }

    /// Nota encendida o apagada, en el canal 1.
    func nota(_ numero: UInt8, encendida: Bool) {
        cola.async { [weak self] in self?.mandar(numero, encendida: encendida) }
    }

    /// Una pulsación corta: nota encendida y, 120 ms después, apagada.
    func disparar(_ numero: UInt8) {
        cola.async { [weak self] in
            guard let self else { return }
            self.mandar(numero, encendida: true)
            self.cola.asyncAfter(deadline: .now() + .milliseconds(120)) { [weak self] in
                self?.mandar(numero, encendida: false)
            }
        }
    }

    private func mandar(_ numero: UInt8, encendida: Bool) {
        guard abierta else { return }
        var palabra = Self.palabra(numero, encendida: encendida)
        var lista = MIDIEventList()
        let paquete = MIDIEventListInit(&lista, ._1_0)
        _ = MIDIEventListAdd(&lista, MemoryLayout<MIDIEventList>.size, paquete, 0, 1, &palabra)
        let estado = MIDIReceivedEventList(fuente, &lista)
        if estado != noErr { registro.error("No se pudo enviar la nota \(numero) de luces: \(estado)") }
    }

    /// Mensaje MIDI 1.0 de nota en una palabra UMP (tipo 2), canal 1, velocidad 127 o 0.
    static func palabra(_ numero: UInt8, encendida: Bool) -> UInt32 {
        let estado: UInt32 = encendida ? 0x90 : 0x80
        let velocidad: UInt32 = encendida ? 127 : 0
        return 0x2000_0000 | (estado << 16) | (UInt32(numero & 0x7F) << 8) | velocidad
    }

    private func fallo(_ texto: String) {
        registro.error("\(texto, privacy: .public)")
        candado.withLock { $0 = texto }
    }
}
