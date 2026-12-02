import Foundation
import AVFoundation
import Observation

/// Ajustes de la app. Se guardan solos en las preferencias del usuario.
@MainActor
@Observable
final class Ajustes {

    @ObservationIgnored private let d: UserDefaults

    // MARK: Fin de pista
    var finPistaActivo: Bool { didSet { d.set(finPistaActivo, forKey: K.finPistaActivo) } }
    var segundosAviso: Int { didSet { d.set(segundosAviso, forKey: K.segundosAviso) } }
    var segundoAvisoActivo: Bool { didSet { d.set(segundoAvisoActivo, forKey: K.segundoAvisoActivo) } }
    var segundosSegundoAviso: Int { didSet { d.set(segundosSegundoAviso, forKey: K.segundosSegundoAviso) } }
    var vozActiva: Bool { didSet { d.set(vozActiva, forKey: K.vozActiva) } }
    var tonoActivo: Bool { didSet { d.set(tonoActivo, forKey: K.tonoActivo) } }
    var plantilla: String { didSet { d.set(plantilla, forKey: K.plantilla) } }

    // MARK: Tempo
    var tempoActivo: Bool { didSet { d.set(tempoActivo, forKey: K.tempoActivo) } }
    var tempoIncluirPitch: Bool { didSet { d.set(tempoIncluirPitch, forKey: K.tempoIncluirPitch) } }
    var tempoComparar: Bool { didSet { d.set(tempoComparar, forKey: K.tempoComparar) } }
    var tempoTono: Bool { didSet { d.set(tempoTono, forKey: K.tempoTono) } }
    var tempoEspera: Double { didSet { d.set(tempoEspera, forKey: K.tempoEspera) } }
    var tempoDecimales: Int { didSet { d.set(tempoDecimales, forKey: K.tempoDecimales) } }

    // MARK: Voz y sonido
    var vozIdentificador: String { didSet { d.set(vozIdentificador, forKey: K.vozIdentificador) } }
    var velocidadVoz: Double { didSet { d.set(velocidadVoz, forKey: K.velocidadVoz) } }
    var volumen: Double { didSet { d.set(volumen, forKey: K.volumen) } }
    var salidaUID: String { didSet { d.set(salidaUID, forKey: K.salidaUID) } }

    // MARK: General y conexión
    var discos: Set<Int> { didSet { d.set(Array(discos).sorted(), forKey: K.discos) } }
    var mostrarEnBarraMenus: Bool { didSet { d.set(mostrarEnBarraMenus, forKey: K.barraMenus) } }
    var anunciarConexion: Bool { didSet { d.set(anunciarConexion, forKey: K.anunciarConexion) } }
    var puertoOSC: Int { didSet { d.set(puertoOSC, forKey: K.puertoOSC) } }
    var respaldoAccesibilidad: Bool { didSet { d.set(respaldoAccesibilidad, forKey: K.respaldo) } }

    // Las claves de fin de pista, voz y salida son las mismas de Finish Song, para importar sus ajustes.
    private enum K {
        static let finPistaActivo = "finPistaActivo"
        static let segundosAviso = "thresholdSeconds"
        static let segundoAvisoActivo = "segundoAvisoActivo"
        static let segundosSegundoAviso = "segundosSegundoAviso"
        static let vozActiva = "voiceEnabled"
        static let tonoActivo = "toneEnabled"
        static let plantilla = "template"
        static let tempoActivo = "tempoActivo"
        static let tempoIncluirPitch = "tempoIncluirPitch"
        static let tempoComparar = "tempoComparar"
        static let tempoTono = "tempoTono"
        static let tempoEspera = "tempoEspera"
        static let tempoDecimales = "tempoDecimales"
        static let vozIdentificador = "voiceIdentifier"
        static let velocidadVoz = "speechRate"
        static let volumen = "volume"
        static let salidaUID = "outputDeviceUID"
        static let discos = "discos"
        static let barraMenus = "mostrarEnBarraMenus"
        static let anunciarConexion = "anunciarConexion"
        static let puertoOSC = "puertoOSC"
        static let respaldo = "respaldoAccesibilidad"
        static let importado = "importadoDeFinishSong"
    }

    static let opcionesEspera: [Double] = [0.5, 0.8, 1.2, 2.0]

    init(defaults: UserDefaults = .standard, importarFinishSong: Bool = true) {
        d = defaults
        d.register(defaults: [
            K.finPistaActivo: true,
            K.segundosAviso: 30,
            K.segundoAvisoActivo: false,
            K.segundosSegundoAviso: 10,
            K.vozActiva: true,
            K.tonoActivo: false,
            K.plantilla: Formato.plantillaFinPista,
            K.tempoActivo: true,
            K.tempoIncluirPitch: true,
            K.tempoComparar: true,
            K.tempoTono: false,
            K.tempoEspera: 0.8,
            K.tempoDecimales: 1,
            K.vozIdentificador: "",
            K.velocidadVoz: Double(AVSpeechUtteranceDefaultSpeechRate),
            K.volumen: 1.0,
            K.salidaUID: "",
            K.discos: [1, 2, 3, 4],
            K.barraMenus: true,
            K.anunciarConexion: true,
            K.puertoOSC: 10000,
            K.respaldo: false
        ])
        if importarFinishSong { Self.importarDeFinishSong(en: defaults) }

        finPistaActivo = d.bool(forKey: K.finPistaActivo)
        segundosAviso = Self.limitar(d.integer(forKey: K.segundosAviso), 5, 300, 30)
        segundoAvisoActivo = d.bool(forKey: K.segundoAvisoActivo)
        segundosSegundoAviso = Self.limitar(d.integer(forKey: K.segundosSegundoAviso), 3, 120, 10)
        vozActiva = d.bool(forKey: K.vozActiva)
        tonoActivo = d.bool(forKey: K.tonoActivo)
        plantilla = Formato.plantillaLegible(d.string(forKey: K.plantilla) ?? Formato.plantillaFinPista)
        tempoActivo = d.bool(forKey: K.tempoActivo)
        tempoIncluirPitch = d.bool(forKey: K.tempoIncluirPitch)
        tempoComparar = d.bool(forKey: K.tempoComparar)
        tempoTono = d.bool(forKey: K.tempoTono)
        let espera = d.double(forKey: K.tempoEspera)
        tempoEspera = Self.opcionesEspera.contains(espera) ? espera : 0.8
        tempoDecimales = d.integer(forKey: K.tempoDecimales) == 2 ? 2 : 1
        vozIdentificador = d.string(forKey: K.vozIdentificador) ?? ""
        let velocidad = d.double(forKey: K.velocidadVoz)
        velocidadVoz = (Double(AVSpeechUtteranceMinimumSpeechRate)...Double(AVSpeechUtteranceMaximumSpeechRate)).contains(velocidad)
            ? velocidad : Double(AVSpeechUtteranceDefaultSpeechRate)
        volumen = min(1, max(0, d.double(forKey: K.volumen)))
        salidaUID = d.string(forKey: K.salidaUID) ?? ""
        let lista = (d.array(forKey: K.discos) as? [Int]) ?? [1, 2, 3, 4]
        discos = Set(lista.filter { (1...4).contains($0) })
        mostrarEnBarraMenus = d.bool(forKey: K.barraMenus)
        anunciarConexion = d.bool(forKey: K.anunciarConexion)
        puertoOSC = Self.limitar(d.integer(forKey: K.puertoOSC), 1024, 65535, 10000)
        respaldoAccesibilidad = d.bool(forKey: K.respaldo)
    }

    var configuracionFinPista: VigilanteFinPista.Configuracion {
        .init(activo: finPistaActivo, primerAviso: segundosAviso,
              segundoAvisoActivo: segundoAvisoActivo, segundoAviso: segundosSegundoAviso, discos: discos)
    }

    var configuracionTempo: VigilanteTempo.Configuracion {
        .init(activo: tempoActivo, espera: tempoEspera, cambioMinimo: tempoDecimales == 2 ? 0.01 : 0.05, discos: discos)
    }

    var opcionesTempo: Formato.OpcionesTempo {
        .init(decimales: tempoDecimales, incluirPitch: tempoIncluirPitch, comparar: tempoComparar)
    }

    private static func limitar(_ v: Int, _ minimo: Int, _ maximo: Int, _ omision: Int) -> Int {
        (minimo...maximo).contains(v) ? v : omision
    }

    /// La primera vez, copia los ajustes de Finish Song (umbral, voz, tono, frase, salida, discos).
    private static func importarDeFinishSong(en d: UserDefaults) {
        guard !d.bool(forKey: K.importado) else { return }
        d.set(true, forKey: K.importado)
        guard let viejo = UserDefaults(suiteName: "com.leocomunicaciones.FinishSong") else { return }
        let claves = [K.segundosAviso, K.vozActiva, K.tonoActivo, K.plantilla,
                      K.vozIdentificador, K.velocidadVoz, K.volumen, K.salidaUID]
        for clave in claves {
            if let valor = viejo.object(forKey: clave) { d.set(valor, forKey: clave) }
        }
        if viejo.object(forKey: "monitorAllDecks") as? Bool == false,
           let lista = viejo.array(forKey: "enabledDecks") as? [Int], !lista.isEmpty {
            d.set(lista, forKey: K.discos)
        }
    }
}
