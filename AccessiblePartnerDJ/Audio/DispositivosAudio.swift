import Foundation
import CoreAudio

struct DispositivoSalida: Identifiable, Hashable, Sendable {
    let id: AudioDeviceID
    let uid: String
    let nombre: String
    let canales: Int
}

/// Enumera los dispositivos de salida de audio del sistema (Core Audio).
enum DispositivosAudio {

    static func salidas() -> [DispositivoSalida] {
        var direccion = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)

        var tamano: UInt32 = 0
        let sistema = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(sistema, &direccion, 0, nil, &tamano) == noErr, tamano > 0 else { return [] }

        let cantidad = Int(tamano) / MemoryLayout<AudioDeviceID>.stride
        var ids = [AudioDeviceID](repeating: 0, count: cantidad)
        guard AudioObjectGetPropertyData(sistema, &direccion, 0, nil, &tamano, &ids) == noErr else { return [] }

        var resultado: [DispositivoSalida] = []
        for id in ids {
            let canales = canalesDeSalida(id)
            guard canales > 0 else { continue }
            let nombre = texto(id, kAudioObjectPropertyName) ?? String(localized: "Dispositivo \(id)")
            let uid = texto(id, kAudioDevicePropertyDeviceUID) ?? ""
            guard !uid.isEmpty else { continue }
            resultado.append(DispositivoSalida(id: id, uid: uid, nombre: nombre, canales: canales))
        }
        return resultado
    }

    static func dispositivo(uid: String) -> DispositivoSalida? {
        guard !uid.isEmpty else { return nil }
        return salidas().first { $0.uid == uid }
    }

    private static func canalesDeSalida(_ id: AudioDeviceID) -> Int {
        var direccion = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)

        var tamano: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &direccion, 0, nil, &tamano) == noErr, tamano > 0 else { return 0 }

        let crudo = UnsafeMutableRawPointer.allocate(byteCount: Int(tamano), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { crudo.deallocate() }
        let lista = crudo.bindMemory(to: AudioBufferList.self, capacity: 1)
        guard AudioObjectGetPropertyData(id, &direccion, 0, nil, &tamano, lista) == noErr else { return 0 }

        var canales = 0
        for b in UnsafeMutableAudioBufferListPointer(lista) { canales += Int(b.mNumberChannels) }
        return canales
    }

    private static func texto(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> String? {
        var direccion = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var tamano = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var valor: Unmanaged<CFString>?
        let estado = withUnsafeMutablePointer(to: &valor) { puntero in
            AudioObjectGetPropertyData(id, &direccion, 0, nil, &tamano, puntero)
        }
        guard estado == noErr, let valor else { return nil }
        return valor.takeRetainedValue() as String
    }
}
