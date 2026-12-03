import Foundation
import AVFoundation
import Observation

/// Modo de color de la app.
enum Apariencia: String, CaseIterable, Identifiable, Sendable {
    case automatica, clara, oscura
    var id: String { rawValue }
    var titulo: String {
        switch self {
        case .automatica: return "Automática, como el sistema"
        case .clara: return "Clara"
        case .oscura: return "Oscura"
        }
    }
}

/// Cómo se avisa un cambio de sección.
enum ModoAvisoSeccion: String, CaseIterable, Identifiable, Sendable {
    case vozYTono, soloVoz, soloTono
    var id: String { rawValue }
    var titulo: String {
        switch self {
        case .vozYTono: return "Tono y nombre de la sección"
        case .soloVoz: return "Solo el nombre de la sección"
        case .soloTono: return "Solo el tono"
        }
    }
    var conVoz: Bool { self != .soloTono }
    var conTono: Bool { self != .soloVoz }
}

/// De qué discos se avisan las secciones y las frases.
enum DiscosSecciones: String, CaseIterable, Identifiable, Sendable {
    case principal, todos
    var id: String { rawValue }
    var titulo: String {
        switch self {
        case .principal: return "Solo el disco que más se oye"
        case .todos: return "Todos los discos que suenan"
        }
    }
}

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
    var apariencia: Apariencia { didSet { d.set(apariencia.rawValue, forKey: K.apariencia) } }

    // MARK: Secciones y frases
    var seccionesActivo: Bool { didSet { d.set(seccionesActivo, forKey: K.seccionesActivo) } }
    var seccionesModo: ModoAvisoSeccion { didSet { d.set(seccionesModo.rawValue, forKey: K.seccionesModo) } }
    var seccionesSiguiente: Bool { didSet { d.set(seccionesSiguiente, forKey: K.seccionesSiguiente) } }
    var seccionesDiscos: DiscosSecciones { didSet { d.set(seccionesDiscos.rawValue, forKey: K.seccionesDiscos) } }
    var frasesActivo: Bool { didSet { d.set(frasesActivo, forKey: K.frasesActivo) } }
    var frasesCompases: Int { didSet { d.set(frasesCompases, forKey: K.frasesCompases) } }
    var frasesCuenta: Bool { didSet { d.set(frasesCuenta, forKey: K.frasesCuenta) } }

    // MARK: Reloj MIDI
    var relojActivo: Bool { didSet { d.set(relojActivo, forKey: K.relojActivo) } }
    var relojLink: Bool { didSet { d.set(relojLink, forKey: K.relojLink) } }
    var relojMomento: MomentoDisparo { didSet { d.set(relojMomento.rawValue, forKey: K.relojMomento) } }
    /// Milisegundos que se adelanta el reloj (negativo: se atrasa), para compensar la latencia.
    var relojAdelantoMs: Int { didSet { d.set(relojAdelantoMs, forKey: K.relojAdelantoMs) } }

    // MARK: Atajos globales
    var atajosActivos: Bool { didSet { d.set(atajosActivos, forKey: K.atajosActivos) } }
    var atajosModificadores: ModificadoresAtajo { didSet { d.set(atajosModificadores.rawValue, forKey: K.atajosModificadores) } }
    /// Letra de cada acción (vacía = sin atajo).
    var atajosTeclas: [AccionGlobal: String] {
        didSet { d.set(Dictionary(uniqueKeysWithValues: atajosTeclas.map { ($0.key.rawValue, $0.value) }), forKey: K.atajosTeclas) }
    }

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
        static let apariencia = "apariencia"
        static let seccionesActivo = "seccionesActivo"
        static let seccionesModo = "seccionesModo"
        static let seccionesSiguiente = "seccionesSiguiente"
        static let seccionesDiscos = "seccionesDiscos"
        static let frasesActivo = "frasesActivo"
        static let frasesCompases = "frasesCompases"
        static let frasesCuenta = "frasesCuenta"
        static let relojActivo = "relojActivo"
        static let relojLink = "relojLink"
        static let relojMomento = "relojMomento"
        static let relojAdelantoMs = "relojAdelantoMs"
        static let atajosActivos = "atajosActivos"
        static let atajosModificadores = "atajosModificadores"
        static let atajosTeclas = "atajosTeclas"
    }

    static let opcionesEspera: [Double] = [0.5, 0.8, 1.2, 2.0]
    /// De −100 a 100 milisegundos, de 5 en 5.
    static let opcionesAdelanto = Array(stride(from: -100, through: 100, by: 5))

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
            K.respaldo: false,
            K.apariencia: Apariencia.automatica.rawValue,
            K.seccionesActivo: true,
            K.seccionesModo: ModoAvisoSeccion.vozYTono.rawValue,
            K.seccionesSiguiente: true,
            K.seccionesDiscos: DiscosSecciones.principal.rawValue,
            K.frasesActivo: false,
            K.frasesCompases: 16,
            K.frasesCuenta: false,
            K.relojActivo: true,
            K.relojLink: true,
            K.relojMomento: MomentoDisparo.frase.rawValue,
            K.relojAdelantoMs: 0,
            K.atajosActivos: true,
            K.atajosModificadores: ModificadoresAtajo.opcionMayusculasComando.rawValue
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
        apariencia = Apariencia(rawValue: d.string(forKey: K.apariencia) ?? "") ?? .automatica
        seccionesActivo = d.bool(forKey: K.seccionesActivo)
        seccionesModo = ModoAvisoSeccion(rawValue: d.string(forKey: K.seccionesModo) ?? "") ?? .vozYTono
        seccionesSiguiente = d.bool(forKey: K.seccionesSiguiente)
        seccionesDiscos = DiscosSecciones(rawValue: d.string(forKey: K.seccionesDiscos) ?? "") ?? .principal
        frasesActivo = d.bool(forKey: K.frasesActivo)
        frasesCompases = d.integer(forKey: K.frasesCompases) == 8 ? 8 : 16
        frasesCuenta = d.bool(forKey: K.frasesCuenta)
        relojActivo = d.bool(forKey: K.relojActivo)
        relojLink = d.bool(forKey: K.relojLink)
        relojMomento = MomentoDisparo(rawValue: d.string(forKey: K.relojMomento) ?? "") ?? .frase
        let adelanto = d.integer(forKey: K.relojAdelantoMs)
        relojAdelantoMs = Ajustes.opcionesAdelanto.contains(adelanto) ? adelanto : 0
        atajosActivos = d.bool(forKey: K.atajosActivos)
        atajosModificadores = ModificadoresAtajo(rawValue: d.string(forKey: K.atajosModificadores) ?? "") ?? .opcionMayusculasComando
        let guardadas = (d.dictionary(forKey: K.atajosTeclas) as? [String: String]) ?? [:]
        var teclas: [AccionGlobal: String] = [:]
        for accion in AccionGlobal.allCases {
            let t = guardadas[accion.rawValue] ?? accion.teclaPorOmision
            teclas[accion] = AtajosGlobales.teclasPosibles.contains(t) || t.isEmpty ? t : accion.teclaPorOmision
        }
        atajosTeclas = teclas
    }

    var configuracionSecciones: VigilanteSecciones.Configuracion {
        .init(secciones: seccionesActivo, frases: frasesActivo, compasesFrase: frasesCompases,
              cuenta: frasesCuenta, soloPrincipal: seccionesDiscos == .principal, discos: discos)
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
