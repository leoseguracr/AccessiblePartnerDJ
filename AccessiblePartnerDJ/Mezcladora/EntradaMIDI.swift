import CoreMIDI
import Foundation
import os

/// Escucha los mensajes de control (CC) de los equipos MIDI de hardware, como los faders de la
/// Xone:96. Guarda el último valor de cada control y los movimientos recientes para aprender.
///
/// CoreMIDI entrega los mensajes en su propio hilo: ahí solo se toca el estado protegido por el
/// candado. Conectar y desconectar los equipos se hace en `cola`.
final class EntradaMIDI: @unchecked Sendable {

    /// Lo que se recoge en cada vuelta del modelo.
    struct Lectura: Sendable {
        var valores: [ControlMIDI: Int] = [:]
        /// Movimientos desde la última recogida, en orden (para aprender un control).
        var movimientos: [(control: ControlMIDI, valor: Int)] = []
        var fuentes: [String] = []
        var error: String?
    }

    private struct Compartido: Sendable {
        var valores: [ControlMIDI: Int] = [:]
        var movimientos: [(control: ControlMIDI, valor: Int)] = []
        /// Nombre de cada equipo conectado, por su ficha de conexión.
        var nombres: [Int: String] = [:]
        var fuentes: [String] = []
        var error: String?
    }

    /// Como mucho se guardan estos movimientos entre recogidas (el modelo recoge 30 veces por segundo).
    static let maximoMovimientos = 512

    private let candado = OSAllocatedUnfairLock(initialState: Compartido())
    private let cola = DispatchQueue(label: "com.leocomunicaciones.AccessiblePartnerDJ.entradaMIDI", qos: .userInitiated)
    private let registro = Logger(subsystem: "com.leocomunicaciones.AccessiblePartnerDJ", category: "mezcladora")

    // Solo en `cola`.
    private var cliente = MIDIClientRef()
    private var puerto = MIDIPortRef()
    private var conectadas: [MIDIEndpointRef] = []
    private var siguienteFicha = 1
    private var iniciada = false

    // MARK: - Ciclo de vida

    func iniciar() {
        cola.sync {
            guard !iniciada else { return }
            iniciada = true
            let estado = MIDIClientCreateWithBlock("Accessible Partner DJ, mezcladora" as CFString, &cliente) { [weak self] aviso in
                // Se conectó o desconectó un equipo: se vuelven a conectar las fuentes.
                guard aviso.pointee.messageID == .msgSetupChanged, let self else { return }
                self.cola.async { [weak self] in self?.conectarFuentes() }
            }
            guard estado == noErr else {
                fijarError(String(localized: "No se pudo abrir CoreMIDI para leer la mezcladora (error \(estado))."))
                return
            }
            let candado = self.candado
            let p = MIDIInputPortCreateWithProtocol(cliente, "Mezcladora" as CFString, ._1_0, &puerto) { lista, ficha in
                Self.recibir(lista, ficha: ficha, candado: candado)
            }
            guard p == noErr else {
                fijarError(String(localized: "No se pudo abrir la entrada MIDI de la mezcladora (error \(p))."))
                return
            }
            conectarFuentes()
        }
    }

    func detener() {
        cola.sync {
            guard iniciada else { return }
            iniciada = false
            if puerto != 0 {
                for fuente in conectadas { MIDIPortDisconnectSource(puerto, fuente) }
                MIDIPortDispose(puerto)
            }
            if cliente != 0 { MIDIClientDispose(cliente) }
            puerto = 0
            cliente = 0
            conectadas = []
        }
        candado.withLock { $0 = Compartido() }
    }

    /// Entrega lo recibido desde la última vez y vacía los movimientos.
    func recoger() -> Lectura {
        candado.withLock { c in
            let l = Lectura(valores: c.valores, movimientos: c.movimientos, fuentes: c.fuentes, error: c.error)
            c.movimientos.removeAll(keepingCapacity: true)
            return l
        }
    }

    /// Olvida el valor de un control (por ejemplo, al borrar su asignación).
    func olvidar(_ control: ControlMIDI) {
        candado.withLock { _ = $0.valores.removeValue(forKey: control) }
    }

    // MARK: - Equipos (en `cola`)

    private func conectarFuentes() {
        guard iniciada, puerto != 0 else { return }
        for fuente in conectadas { MIDIPortDisconnectSource(puerto, fuente) }
        conectadas = []
        var nombres: [Int: String] = [:]
        var lista: [String] = []
        // Solo para las pruebas con una mezcladora simulada (argumento -entradaMIDIVirtual YES).
        let virtuales = UserDefaults.standard.bool(forKey: "entradaMIDIVirtual")
        for i in 0..<MIDIGetNumberOfSources() {
            let fuente = MIDIGetSource(i)
            guard fuente != 0, virtuales || Self.esHardware(fuente) else { continue }
            let nombre = Self.nombre(fuente)
            let ficha = siguienteFicha
            siguienteFicha += 1
            let estado = MIDIPortConnectSource(puerto, fuente, UnsafeMutableRawPointer(bitPattern: ficha))
            guard estado == noErr else {
                registro.error("No se pudo conectar \(nombre, privacy: .public): \(estado)")
                continue
            }
            conectadas.append(fuente)
            nombres[ficha] = nombre
            lista.append(nombre)
        }
        let listos = nombres, listaLista = lista
        candado.withLock {
            $0.nombres = listos
            $0.fuentes = listaLista
            $0.error = nil
        }
        registro.notice("Equipos MIDI de entrada: \(listaLista.joined(separator: ", "), privacy: .public)")
    }

    private func fijarError(_ texto: String) {
        registro.error("\(texto, privacy: .public)")
        candado.withLock { $0.error = texto }
    }

    // MARK: - Mensajes (hilo de CoreMIDI)

    private static func recibir(_ lista: UnsafePointer<MIDIEventList>, ficha: UnsafeMutableRawPointer?,
                                candado: OSAllocatedUnfairLock<Compartido>) {
        let id = Int(bitPattern: ficha)
        var recibidos: [(Int, Int, Int)] = []   // canal, número, valor
        for paquete in lista.unsafeSequence() {
            let cuantas = min(Int(paquete.pointee.wordCount), 64)
            withUnsafeBytes(of: paquete.pointee.words) { crudo in
                let palabras = crudo.bindMemory(to: UInt32.self)
                for j in 0..<min(cuantas, palabras.count) {
                    if let cc = Self.controlDe(palabras[j]) { recibidos.append(cc) }
                }
            }
        }
        guard !recibidos.isEmpty else { return }
        let lista = recibidos
        candado.withLock { c in
            guard let nombre = c.nombres[id] else { return }
            for (canal, numero, valor) in lista {
                let control = ControlMIDI(fuente: nombre, canal: canal, numero: numero)
                c.valores[control] = valor
                if c.movimientos.count < maximoMovimientos { c.movimientos.append((control, valor)) }
            }
        }
    }

    /// Lee un mensaje de control de MIDI 1.0 dentro de una palabra UMP (tipo 2).
    /// Devuelve canal (1 a 16), número y valor.
    static func controlDe(_ palabra: UInt32) -> (Int, Int, Int)? {
        guard palabra >> 28 == 0x2 else { return nil }
        let estado = (palabra >> 16) & 0xFF
        guard estado & 0xF0 == 0xB0 else { return nil }
        let canal = Int(estado & 0x0F) + 1
        let numero = Int((palabra >> 8) & 0x7F)
        let valor = Int(palabra & 0x7F)
        return (canal, numero, valor)
    }

    // MARK: - Ayudas

    private static func esHardware(_ fuente: MIDIEndpointRef) -> Bool {
        var entidad = MIDIEntityRef()
        guard MIDIEndpointGetEntity(fuente, &entidad) == noErr, entidad != 0 else { return false }
        var equipo = MIDIDeviceRef()
        guard MIDIEntityGetDevice(entidad, &equipo) == noErr, equipo != 0 else { return false }
        var desconectado: Int32 = 0
        if MIDIObjectGetIntegerProperty(fuente, kMIDIPropertyOffline, &desconectado) == noErr, desconectado != 0 {
            return false
        }
        var dueno: Unmanaged<CFString>?
        if MIDIObjectGetStringProperty(equipo, kMIDIPropertyDriverOwner, &dueno) == noErr,
           let texto = dueno?.takeRetainedValue() as String?, texto == "com.apple.AppleMIDIIACDriver" {
            return false
        }
        return true
    }

    private static func nombre(_ fuente: MIDIEndpointRef) -> String {
        var valor: Unmanaged<CFString>?
        if MIDIObjectGetStringProperty(fuente, kMIDIPropertyDisplayName, &valor) == noErr,
           let texto = valor?.takeRetainedValue() as String?, !texto.isEmpty {
            return texto
        }
        return String(localized: "Equipo MIDI")
    }
}
