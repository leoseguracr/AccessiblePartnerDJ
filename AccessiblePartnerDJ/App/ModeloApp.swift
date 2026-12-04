import AppKit
import Observation
import ServiceManagement

/// Secciones de la ventana principal.
enum Seccion: String, CaseIterable, Identifiable, Hashable {
    case enVivo, finPista, tempo, secciones, mezcla, reloj, luces, set
    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .enVivo: return String(localized: "En vivo")
        case .finPista: return String(localized: "Fin de pista")
        case .tempo: return String(localized: "Tempo")
        case .secciones: return String(localized: "Secciones y frases")
        case .mezcla: return String(localized: "Mezcla")
        case .reloj: return String(localized: "Reloj MIDI")
        case .luces: return String(localized: "Luces")
        case .set: return String(localized: "Set")
        }
    }

    var simbolo: String {
        switch self {
        case .enVivo: return "dot.radiowaves.left.and.right"
        case .finPista: return "hourglass"
        case .tempo: return "metronome"
        case .secciones: return "music.note.list"
        case .mezcla: return "slider.vertical.3"
        case .reloj: return "pianokeys"
        case .luces: return "lightbulb.led"
        case .set: return "list.bullet.rectangle"
        }
    }
}

/// De dónde salen los datos de djay en este momento.
enum FuenteDatos: Equatable {
    case ninguna
    case osc
    case interfaz
}

enum Entorno {
    /// Verdadero cuando la app corre como anfitriona de las pruebas automatizadas.
    static let enPruebas = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
}

/// El corazón de la app: recibe los datos de djay, los entrega a los vigilantes y a la interfaz,
/// y dice los avisos.
@MainActor
@Observable
final class ModeloApp {

    let ajustes: Ajustes
    let anunciador: Anunciador
    @ObservationIgnored private let salida: SalidaAudio
    @ObservationIgnored private var receptor: ReceptorOSC?
    @ObservationIgnored private var lectorInterfaz: LectorInterfazDjay?

    // MARK: Estado que ve la interfaz (se actualiza unas 4 veces por segundo)
    var seccion: Seccion = .enVivo
    private(set) var discosVista: [EstadoDisco] = (1...4).map { EstadoDisco(numero: $0) }
    private(set) var estadoReceptor: EstadoReceptor = .detenido
    private(set) var estadoSalida: EstadoSalida = .sinIniciar
    private(set) var fuente: FuenteDatos = .ninguna
    private(set) var djayAbierto = false
    private(set) var mensajesPorSegundo = 0
    private(set) var permisoAccesibilidad = false
    private(set) var discosEnTranscurrido: Set<Int> = []
    private(set) var abrirAlIniciarSesion = false
    /// Discos que suenan o tienen posición, pero de los que djay no envió los datos de la canción
    /// y la app no puede leerlos porque le falta el permiso de Accesibilidad.
    private(set) var discosSinDatos: Set<Int> = []
    /// Estado de cada atajo global, para Ajustes.
    private(set) var estadosAtajos: [AccionGlobal: EstadoAtajo] = [:]
    /// El disco que más se oye, para los avisos de secciones y frases.
    private(set) var discoPrincipal: Int?
    /// Estado del reloj MIDI y de Ableton Link, para la pantalla Reloj MIDI.
    private(set) var estadoReloj = EstadoReloj()
    /// Equipos MIDI de los que se leen los faders (la Xone:96, por ejemplo).
    private(set) var fuentesMIDI: [String] = []
    private(set) var errorMIDI: String?
    /// El fader que la app está aprendiendo: espera a que la persona lo mueva.
    private(set) var aprendiendo: ObjetivoMezcla?
    /// Valores de los controles MIDI para la pantalla (unas 4 veces por segundo).
    private(set) var valoresMIDIVista: [ControlMIDI: Int] = [:]
    /// Posición del crossfader de djay (0 lado A, 1 lado B), para la pantalla Mezcla.
    private(set) var crossfaderDjayVista: Double?

    // MARK: Estado interno (se actualiza 30 veces por segundo)
    @ObservationIgnored private var discos: [EstadoDisco] = (1...4).map { EstadoDisco(numero: $0) }
    @ObservationIgnored private var finPista = VigilanteFinPista()
    @ObservationIgnored private var tempo = VigilanteTempo()
    @ObservationIgnored private var detector = DetectorReproduccion()
    @ObservationIgnored private var secciones = VigilanteSecciones()
    @ObservationIgnored let atajos = AtajosGlobales()
    @ObservationIgnored private let reloj = MotorReloj()
    @ObservationIgnored private let entradaMIDI = EntradaMIDI()
    @ObservationIgnored private var aprendiz = AprendizMIDI()
    @ObservationIgnored private var inicioAprendizaje = Date.distantPast
    @ObservationIgnored private var valoresMIDI: [ControlMIDI: Int] = [:]
    /// Último valor del crossfader de djay, tal como llega.
    @ObservationIgnored private var crossfaderDjay: Double?
    /// djay envía el crossfader de -1 a 1 (se sabe al ver un valor negativo).
    @ObservationIgnored private var crossfaderBipolar = false
    @ObservationIgnored private var mezcla = VigilanteMezcla()
    @ObservationIgnored private var carga = VigilanteCarga()
    @ObservationIgnored private var efectos = VigilanteEfectos()

    // Lista del set.
    /// El set en curso o, si no hay, el último terminado (para la pantalla Set).
    private(set) var setMostrado: SetDJ?
    /// El set que se muestra sigue en curso.
    private(set) var setEnCurso = false
    private(set) var errorSet: String?
    @ObservationIgnored private var registroSet = RegistroSet()
    @ObservationIgnored let guardadoSets = GuardadoSets()
    /// Nombres de archivo ya usados en esta sesión (dos sets en el mismo minuto no se pisan).
    @ObservationIgnored private var archivosSet: Set<String> = []

    // Luces (SoundSwitch).
    var estadoSoundSwitch: ClienteOS2L.Estado = .apagado
    var errorLuces: String?
    /// La última escena disparada (para «siguiente escena»).
    var escenaActual: Int?
    var efectosLuces: Set<EfectoLuces> = []
    @ObservationIgnored private var clienteOS2L: ClienteOS2L?
    @ObservationIgnored private var puenteOS2L = PuenteOS2L()
    @ObservationIgnored private var generacionOS2L = 0
    @ObservationIgnored private let salidaLuces = SalidaMIDILuces()
    @ObservationIgnored private var midiLucesAbierto = false
    @ObservationIgnored private var automataLuces = AutomataLuces()
    @ObservationIgnored private var atajosDjay: [AtajoMenu: String] = [:]
    /// Avisos de tempo que esperan un momento, por si otro disco cambia a la vez (la sincronización
    /// de djay mueve los dos): entonces se dicen juntos en un solo aviso.
    @ObservationIgnored private var tempoPendiente: [Int: Date] = [:]
    @ObservationIgnored private let completador = CompletadorDjay()
    @ObservationIgnored private var completando = false
    @ObservationIgnored private var ultimoIntentoCompletar = Date.distantPast
    /// Al conectarse se lee la interfaz una vez aunque nada lo pida: un disco en pausa al
    /// principio de la canción envía la misma posición (0) que un disco vacío.
    @ObservationIgnored private var lecturaInicialPendiente = true
    @ObservationIgnored private var ciclo: Task<Void, Never>?
    @ObservationIgnored private var ultimoPaquete: Date?
    @ObservationIgnored private var contadorMensajes = 0
    @ObservationIgnored private var inicioConteo = Date()
    @ObservationIgnored private var vueltas = 0
    @ObservationIgnored private var conexionAnunciada: Bool?
    @ObservationIgnored private var iniciado = false

    /// Enlace débil para que la salida de audio avise al modelo sin retenerlo.
    private final class Puente: @unchecked Sendable {
        @MainActor weak var modelo: ModeloApp?
    }

    init() {
        let ajustes = Ajustes()
        self.ajustes = ajustes
        let puente = Puente()
        let salida = SalidaAudio(alCambiarEstado: { estado in puente.modelo?.salidaCambio(estado) })
        self.salida = salida
        self.anunciador = Anunciador(salida: salida, ajustes: ajustes)
        abrirAlIniciarSesion = SMAppService.mainApp.status == .enabled
        puente.modelo = self
    }

    // MARK: - Ciclo de vida

    func iniciar() {
        guard !iniciado else { return }
        iniciado = true
        aplicarApariencia()
        if Entorno.enPruebas {
            anunciador.habilitado = false
            return
        }
        atajos.alPulsar = { [weak self] accion in self?.ejecutar(accion) }
        actualizarAtajos()
        salida.configurar(uid: ajustes.salidaUID)
        reloj.iniciar(enviar: ajustes.relojActivo, link: ajustes.relojLink, adelantoMs: ajustes.relojAdelantoMs,
                      alDisparar: { [weak self] orden in
                          Task { @MainActor in self?.equiposDisparados(orden) }
                      })
        estadoReloj = reloj.estado()
        // La mezcladora externa solo se escucha en modo externo.
        if ajustes.modoMezcla == .externo { entradaMIDI.iniciar() }
        let receptor = ReceptorOSC { [weak self] estado in self?.receptorCambio(estado) }
        self.receptor = receptor
        receptor.iniciar(puerto: UInt16(ajustes.puertoOSC))
        aplicarLuces()
        permisoAccesibilidad = LectorInterfazDjay.tienePermiso()
        djayAbierto = LectorInterfazDjay.djayAbierto()

        ciclo = Task { [weak self] in
            while !Task.isCancelled {
                self?.vuelta()
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    /// Detiene todo. Se llama al salir; no debe tardar.
    func detener() {
        ciclo?.cancel()
        ciclo = nil
        // El set en curso se cierra y se escribe antes de salir.
        if let s = registroSet.terminar(en: Date()) { guardadoSets.guardarYa(s) }
        atajos.quitarTodos()
        reloj.detener()
        entradaMIDI.detener()
        detenerLuces()
        anunciador.habilitado = false
        anunciador.callar()
        lectorInterfaz?.detener()
        lectorInterfaz = nil
        receptor?.detenerYEsperar()
        receptor = nil
        salida.detenerYEsperar()
    }

    // MARK: - Apariencia y atajos

    func aplicarApariencia() {
        switch ajustes.apariencia {
        case .automatica: NSApp?.appearance = nil
        case .clara: NSApp?.appearance = NSAppearance(named: .aqua)
        case .oscura: NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
    }

    /// Lee los atajos de los menús de djay (para no chocar con ellos) y registra los atajos globales.
    func actualizarAtajos() {
        guard !Entorno.enPruebas else { return }
        aplicarAtajos()
        LectorAtajosDjay.leer { [weak self] leidos in
            guard let self else { return }
            if !leidos.isEmpty || self.atajosDjay.isEmpty { self.atajosDjay = leidos }
            self.aplicarAtajos()
        }
    }

    private func aplicarAtajos() {
        atajos.aplicar(activos: ajustes.atajosActivos, modificadores: ajustes.atajosModificadores,
                       teclas: ajustes.atajosTeclas, atajosDjay: atajosDjay)
        estadosAtajos = atajos.estados
    }

    func ejecutar(_ accion: AccionGlobal) {
        switch accion {
        case .decirTempos: decirTempos()
        case .decirRestante: decirRestante()
        case .queSuena: decirQueSuena()
        case .decirSeccion: decirSeccion()
        case .repetir: repetirUltimo()
        case .callar: anunciador.callar()
        case .arrancarEquipos: arrancarODetenerEquipos()
        case .detenerEquipos: detenerEquiposYa()
        case .cuadrar: decirCuadre()
        case .decirMezcla: decirMezcla()
        case .escenaSiguiente: dispararEscenaSiguiente()
        case .estrobo: alternar(.estrobo)
        case .apagon: alternar(.apagon)
        case .terminarSet: terminarSet()
        }
    }

    // MARK: - Acciones

    func aplicarPuerto() {
        receptor?.iniciar(puerto: UInt16(ajustes.puertoOSC))
    }

    func cambiarSalida() {
        salida.configurar(uid: ajustes.salidaUID)
    }

    func cambiarRespaldo() {
        if ajustes.respaldoAccesibilidad, !LectorInterfazDjay.tienePermiso() {
            LectorInterfazDjay.pedirPermiso()
        }
        actualizarRespaldo()
    }

    /// Pide el permiso de Accesibilidad: macOS muestra su diálogo, con el botón para abrir Ajustes del Sistema.
    func pedirPermisoAccesibilidad() {
        LectorInterfazDjay.pedirPermiso()
    }

    func abrirAjustesAccesibilidad() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func cambiarAbrirAlIniciarSesion(_ activo: Bool) {
        do {
            if activo { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            anunciador.decir(Anuncio(texto: String(localized: "No se pudo cambiar el arranque al iniciar sesión."),
                                     categoria: "error-sesion", prioridad: .consulta))
        }
        abrirAlIniciarSesion = SMAppService.mainApp.status == .enabled
    }

    /// Dice el tempo de todos los discos con canción.
    func decirTempos() {
        let conCancion = discos.filter { $0.tieneCancion && $0.bpm > 1 }
        guard !conCancion.isEmpty else {
            decirConsulta(sinDatosTexto(nadaCargado: String(localized: "No hay canciones cargadas.")))
            return
        }
        var opciones = ajustes.opcionesTempo
        opciones.comparar = false
        let texto = conCancion.map { Formato.avisoTempo(disco: $0, referencia: nil, opciones: opciones) }
            .joined(separator: ". ")
        decirConsulta(texto)
    }

    /// Dice el tiempo restante de los discos que suenan (o de los que tienen canción, si ninguno suena).
    func decirRestante() {
        let conTiempo = discos.filter { $0.restante != nil && $0.tieneCancion }
        let sonando = conTiempo.filter(\.sonando)
        let elegidos = sonando.isEmpty ? conTiempo : sonando
        guard !elegidos.isEmpty else {
            decirConsulta(sinDatosTexto(nadaCargado: String(localized: "No hay canciones cargadas.")))
            return
        }
        let texto = elegidos.compactMap { d -> String? in
            guard let r = d.restante else { return nil }
            return String(localized: "\(Formato.nombreDisco(d.numero)), quedan \(Formato.tiempoHablado(r))")
        }.joined(separator: ". ")
        decirConsulta(texto)
    }

    /// Dice qué canción suena en cada disco (o las cargadas, si ninguno suena).
    func decirQueSuena() {
        let conCancion = discos.filter { $0.tieneCancion && !Formato.cancion($0).isEmpty }
        let sonando = conCancion.filter(\.sonando)
        guard !conCancion.isEmpty else {
            decirConsulta(sinDatosTexto(nadaCargado: String(localized: "No hay canciones cargadas.")))
            return
        }
        let texto: String
        if sonando.isEmpty {
            texto = String(localized: "Nada suena. ") + conCancion.map { String(localized: "\(Formato.nombreDisco($0.numero)), en pausa: \(Formato.cancion($0))") }
                .joined(separator: ". ")
        } else {
            texto = sonando.map { "\(Formato.nombreDisco($0.numero)): \(Formato.cancion($0))" }.joined(separator: ". ")
        }
        decirConsulta(texto)
    }

    /// Dice la sección de los discos que suenan.
    func decirSeccion() {
        let sonando = discos.filter { $0.sonando && !$0.seccion.isEmpty }
        guard !sonando.isEmpty else {
            let algoSuena = discos.contains(where: \.sonando)
            decirConsulta(algoSuena ? String(localized: "djay todavía no envió la sección. La envía cuando cambia.") : String(localized: "Nada suena."))
            return
        }
        let texto = sonando.map {
            Formato.avisoSeccion(disco: $0.numero, tipo: $0.seccion, siguiente: $0.seccionSiguiente,
                                 incluirDisco: true, decirSiguiente: true)
        }.joined(separator: ". ")
        decirConsulta(texto)
    }

    func repetirUltimo() {
        let texto = anunciador.ultimoTexto
        decirConsulta(texto.isEmpty ? String(localized: "Todavía no hay avisos.") : texto)
    }

    func probarSeccion() {
        if ajustes.seccionesModo.conTono { anunciador.tono(.seccion) }
        let texto = Formato.avisoSeccion(disco: 1, tipo: String(localized: "Drop"), siguiente: String(localized: "Breakdown"),
                                         incluirDisco: ajustes.seccionesDiscos == .todos,
                                         decirSiguiente: ajustes.seccionesSiguiente)
        anunciador.decir(Anuncio(texto: ajustes.seccionesModo.conVoz ? texto : nil,
                                 categoria: "prueba", prioridad: .consulta))
    }

    func probarFrase() {
        guard ajustes.frasesCuenta else {
            anunciador.tono(.frase)
            return
        }
        // Cuenta de cuatro tiempos a 128 BPM y luego el primer tiempo de la frase.
        Task { [weak self] in
            for t in 1...4 {
                self?.anunciador.tono(.cuenta(tiempo: t))
                try? await Task.sleep(for: .milliseconds(469))
            }
            self?.anunciador.tono(.frase)
        }
    }

    func probarFinPista() {
        let texto = Formato.avisoFinPista(plantilla: ajustes.plantilla, disco: 1, segundos: ajustes.segundosAviso)
        anunciador.decir(Anuncio(texto: ajustes.vozActiva ? texto : nil,
                                 tono: ajustes.tonoActivo || !ajustes.vozActiva ? .finPista : nil,
                                 categoria: "prueba", prioridad: .consulta))
    }

    func probarVoz() {
        decirConsulta(String(localized: "Así suenan los avisos de Accessible Partner DJ."))
    }

    // MARK: - Ciclo de 30 vueltas por segundo

    private func vuelta() {
        let ahora = Date()
        vueltas += 1

        if let lote = receptor?.recoger() {
            if !lote.valores.isEmpty {
                for (direccion, valor) in lote.valores {
                    if let c = DecodificadorDjay.crossfader(direccion: direccion, valor: valor) {
                        if c < -0.001 { crossfaderBipolar = true }
                        crossfaderDjay = c
                    } else {
                        DecodificadorDjay.aplicar(direccion: direccion, valor: valor, a: &discos)
                    }
                }
            }
            contadorMensajes += lote.mensajes
            if let u = lote.ultimoPaquete { ultimoPaquete = u }
        }

        leerMezcladora(ahora: ahora)

        let recibiendo = ultimoPaquete.map { ahora.timeIntervalSince($0) < 1.5 } ?? false
        if recibiendo, fuente != .osc {
            // Con OSC no se usa la lectura de pantalla.
            for i in discos.indices { discos[i].restanteDirecto = nil }
        }
        if recibiendo {
            // Si suena se sabe por la posición, que djay envía siempre (no solo al cambiar).
            detector.actualizar(&discos, ahora: ahora)
        }

        // Una vez por segundo: djay abierto, permiso, mensajes por segundo, respaldo.
        if ahora.timeIntervalSince(inicioConteo) >= 1 {
            mensajesPorSegundo = Int(Double(contadorMensajes) / ahora.timeIntervalSince(inicioConteo))
            contadorMensajes = 0
            inicioConteo = ahora
            let djayAntes = djayAbierto, permisoAntes = permisoAccesibilidad
            djayAbierto = LectorInterfazDjay.djayAbierto()
            permisoAccesibilidad = LectorInterfazDjay.tienePermiso()
            // djay se abrió o llegó el permiso: se revisan otra vez sus atajos de menú.
            if (djayAbierto && !djayAntes) || (permisoAccesibilidad && !permisoAntes) { actualizarAtajos() }
            revisarDatosQueFaltan(recibiendo: recibiendo, ahora: ahora)
        }

        let nuevaFuente: FuenteDatos = recibiendo ? .osc : (lectorInterfaz != nil ? .interfaz : .ninguna)
        if nuevaFuente != fuente {
            // Al volver la conexión, las canciones que ya estaban cargadas no son cargas nuevas.
            if fuente == .osc { carga = VigilanteCarga() }
            fuente = nuevaFuente
            actualizarRespaldo()
        }
        revisarConexion(recibiendo: recibiendo)

        // Vigilantes.
        if fuente != .ninguna {
            for aviso in finPista.revisar(discos, configuracion: ajustes.configuracionFinPista) {
                avisarFinPista(aviso)
            }
            for aviso in tempo.revisar(discos, ahora: ahora, configuracion: ajustes.configuracionTempo) {
                tempoPendiente[aviso.disco] = tempoPendiente[aviso.disco] ?? ahora
            }
        }
        avisarTemposPendientes(ahora: ahora)

        // Secciones y frases: solo con OSC, que es lo que trae la sección y el compás.
        if fuente == .osc {
            for evento in secciones.revisar(discos, ahora: ahora, configuracion: ajustes.configuracionSecciones) {
                avisar(evento)
            }
            if discoPrincipal != secciones.principal { discoPrincipal = secciones.principal }
            for alerta in mezcla.revisar(discos, principal: secciones.principal, ahora: ahora,
                                         configuracion: ajustes.configuracionMezcla) {
                avisar(alerta)
            }
            for n in carga.revisar(discos, ahora: ahora, discosVigilados: ajustes.discos) where ajustes.anunciarCarga {
                avisarCarga(n)
            }
            for aviso in efectos.revisar(discos, configuracion: ajustes.configuracionEfectos) {
                anunciador.decir(Anuncio(texto: "\(Formato.nombreDisco(aviso.disco)): \(aviso.texto).",
                                         categoria: "efectos-\(aviso.disco)", prioridad: .informativa,
                                         vence: ahora.addingTimeInterval(5), lado: lado(aviso.disco)))
            }
        }

        revisarSet(ahora: ahora)
        revisarLuces()

        // Tempo de respaldo del reloj MIDI (si no hay otras apps en Link): el del disco que más se oye.
        reloj.fijarTempoRespaldo(discoDeReferencia().map(\.bpm))

        // La interfaz, unas 4 veces por segundo.
        if vueltas % 8 == 0 {
            if discosVista != discos { discosVista = discos }
            let r = reloj.estado()
            if r != estadoReloj { estadoReloj = r }
        }
    }

    // MARK: - Lista del set

    /// Anota las canciones que más se oyen. Sin OSC no hay disco principal: entonces solo corre el
    /// reloj del silencio, para que el set termine solo si djay se cierra.
    private func revisarSet(ahora: Date) {
        guard ajustes.registroSetActivo else {
            if registroSet.actual != nil { terminarSet(avisar: false) }
            return
        }
        let principal = fuente == .osc ? secciones.principal : nil
        let eventos = registroSet.revisar(discos, principal: principal, ahora: ahora)
        guard !eventos.isEmpty else { return }
        for evento in eventos {
            switch evento {
            case .empezo(let s):
                let nombre = guardadoSets.nombreLibre(TextoSet.nombreArchivo(s), ocupados: archivosSet)
                archivosSet.insert(nombre)
                registroSet.fijarArchivo(nombre)
                anunciador.decir(Anuncio(texto: String(localized: "Registro del set iniciado."), categoria: "set",
                                         prioridad: .informativa, vence: ahora.addingTimeInterval(15)))
            case .cancion, .completo:
                break
            case .termino(let s):
                guardarSet(s)
                anunciarFinSet(s)
            }
        }
        if let s = registroSet.actual { guardarSet(s) }
        actualizarSetMostrado()
    }

    /// Termina el set en curso: con el botón de la pantalla Set o con el atajo global.
    func terminarSet() { terminarSet(avisar: true) }

    private func terminarSet(avisar: Bool) {
        guard let s = registroSet.terminar(en: Date()) else {
            if avisar { decirConsulta(String(localized: "No hay un set en curso.")) }
            return
        }
        guardarSet(s)
        actualizarSetMostrado()
        if avisar { anunciarFinSet(s) }
    }

    /// Cambia el desfase del video del set que se muestra y vuelve a escribir su archivo.
    func cambiarDesfaseSet(_ segundos: Int) {
        guard let s = registroSet.fijarDesfase(segundos) else { return }
        guardarSet(s)
        actualizarSetMostrado()
    }

    /// Copia los capítulos para pegarlos en la descripción del video de YouTube.
    func copiarParaYouTube() {
        guard let s = setMostrado, !s.canciones.isEmpty else {
            decirConsulta(String(localized: "Todavía no hay canciones en el set."))
            return
        }
        let tablero = NSPasteboard.general
        tablero.clearContents()
        tablero.setString(TextoSet.textoYouTube(s), forType: .string)
        var texto = String(localized: "Capítulos copiados: \(TextoSet.cantidad(s.canciones.count)).")
        if s.canciones.count < TextoSet.minimoCapitulos {
            texto += String(localized: " YouTube necesita al menos \(TextoSet.minimoCapitulos) para mostrarlos.")
        }
        decirConsulta(texto)
    }

    /// Abre en el Finder la carpeta Música, «Registros AP-DJ» (la crea si falta).
    func abrirCarpetaSets() {
        if let error = guardadoSets.crearCarpeta() {
            errorSet = error
            decirConsulta(error)
            return
        }
        NSWorkspace.shared.open(guardadoSets.carpeta)
    }

    private func guardarSet(_ s: SetDJ) {
        guardadoSets.guardar(s) { [weak self] error in
            Task { @MainActor in self?.setGuardado(error: error) }
        }
    }

    private func setGuardado(error: String?) {
        if error != errorSet { errorSet = error }
        if let error {
            anunciador.decir(Anuncio(texto: error, categoria: "error-set", prioridad: .consulta))
        }
    }

    private func anunciarFinSet(_ s: SetDJ) {
        let n = s.canciones.count
        let texto = n == 1 ? String(localized: "Set terminado: 1 canción guardada.")
            : String(localized: "Set terminado: \(n) canciones guardadas.")
        anunciador.decir(Anuncio(texto: texto, categoria: "set", prioridad: .informativa,
                                 vence: Date().addingTimeInterval(30)))
    }

    private func actualizarSetMostrado() {
        let mostrado = registroSet.mostrado
        if mostrado != setMostrado { setMostrado = mostrado }
        let enCurso = registroSet.actual != nil
        if enCurso != setEnCurso { setEnCurso = enCurso }
    }

    // MARK: - Luces (SoundSwitch)

    /// Enciende o apaga el puente con SoundSwitch y el puerto MIDI de luces según los ajustes.
    func aplicarLuces() {
        guard !Entorno.enPruebas else { return }
        if ajustes.lucesOS2L {
            if clienteOS2L == nil {
                // El estado se vuelve a leer en el actor principal: un aviso atrasado de un
                // cliente ya apagado no pisa el estado actual.
                let c = ClienteOS2L { [weak self] _ in
                    Task { @MainActor in self?.soundSwitchCambio() }
                }
                clienteOS2L = c
                c.iniciar()
            }
        } else if let c = clienteOS2L {
            c.detener()
            clienteOS2L = nil
            estadoSoundSwitch = .apagado
        }
        if ajustes.lucesMIDI {
            if !midiLucesAbierto {
                salidaLuces.iniciar()
                midiLucesAbierto = salidaLuces.error == nil
            }
            errorLuces = salidaLuces.error
        } else if midiLucesAbierto {
            apagarEfectosLuces()
            salidaLuces.detener()
            midiLucesAbierto = false
            errorLuces = nil
        }
        if !ajustes.lucesMIDI { escenaActual = nil }
    }

    private func detenerLuces() {
        if midiLucesAbierto {
            apagarEfectosLuces()
            salidaLuces.detener()
            midiLucesAbierto = false
        }
        clienteOS2L?.detener()
        clienteOS2L = nil
    }

    private func soundSwitchCambio() {
        let antes = estadoSoundSwitch
        let estado = clienteOS2L?.estado ?? .apagado
        guard estado != antes else { return }
        estadoSoundSwitch = estado
        guard clienteOS2L != nil else { return }
        switch (antes, estado) {
        case (.conectado, .conectado): break
        case (_, .conectado):
            anunciador.decir(Anuncio(texto: String(localized: "Conectado con SoundSwitch"), categoria: "luces-conexion", prioridad: .informativa))
        case (.conectado, _):
            anunciador.decir(Anuncio(texto: String(localized: "Se cortó la conexión con SoundSwitch"), categoria: "luces-conexion", prioridad: .informativa))
        default: break
        }
    }

    /// En cada vuelta: el estado de los discos y los tiempos a SoundSwitch, y la escena automática.
    private func revisarLuces() {
        if let c = clienteOS2L, case .conectado = c.estado {
            let g = c.generacion
            if g != generacionOS2L {
                generacionOS2L = g
                puenteOS2L.reiniciar()
            }
            if fuente == .osc {
                c.enviar(puenteOS2L.valores(discos.map(PuenteOS2L.Disco.init)))
                let ahora = Date()
                let edad = min(0.25, max(0, ahora.timeIntervalSince(ultimoPaquete ?? ahora)))
                let posiciones = discos.filter(\.tieneCancion).map { d in
                    // Detenido no avanza: sin la corrección por la edad del paquete, para no
                    // mandar una posición distinta en cada vuelta.
                    PuenteOS2L.Posicion(numero: d.numero, sonando: d.sonando,
                                        segundos: d.tiempo + (d.sonando ? edad : 0),
                                        tiempos: d.sonando ? posicionEnTiempos(d) : posicionLeida(d),
                                        bpm: d.bpm)
                }
                c.enviar(puenteOS2L.posiciones(posiciones, ahora: ahora,
                                               adelanto: Double(ajustes.lucesAdelantoMs) / 1000))
                let ref = discoDeReferencia()
                if let t = puenteOS2L.tiempo(principal: ref?.numero, posicion: ref.map(posicionEnTiempos),
                                             bpm: ref?.bpm ?? 0, adelanto: Double(ajustes.lucesAdelantoMs) / 1000) {
                    c.enviar(t.linea, dentroDe: t.falta)
                }
            } else {
                _ = puenteOS2L.tiempo(principal: nil, posicion: nil, bpm: 0)
            }
        }
        if ajustes.lucesAutomatico, midiLucesAbierto, fuente == .osc {
            let principal = secciones.principal
            let seccion = discos.first(where: { $0.numero == principal })?.seccion ?? ""
            if let escena = automataLuces.revisar(principal: principal, seccion: seccion, mapa: ajustes.lucesPorSeccion) {
                disparar(escena: escena, anunciar: false)
            }
        } else {
            automataLuces.reiniciar()
        }
    }

    /// Tiempos recorridos por un disco desde el inicio de la canción, con decimales
    /// (en un múltiplo de 4 empieza un compás), corregidos por la edad del último paquete OSC.
    private func posicionEnTiempos(_ d: EstadoDisco) -> Double {
        let leida = posicionLeida(d)
        let edad = min(0.25, max(0, Date().timeIntervalSince(ultimoPaquete ?? Date())))
        return leida + edad * d.bpm / 60
    }

    /// Tiempos recorridos según el último paquete OSC, sin corregir.
    private func posicionLeida(_ d: EstadoDisco) -> Double {
        d.compas.rounded(.down) * CalculoDisparo.tiemposPorCompas + min(3.9999, max(0, d.faseCompas))
    }

    /// Dispara una escena de SoundSwitch por MIDI.
    func disparar(escena: Int, anunciar: Bool = true) {
        guard let nota = EscenasLuces.nota(escena: escena) else { return }
        guard midiLucesAbierto else {
            if anunciar { decirConsulta(String(localized: "Las escenas por MIDI están desactivadas. Actívalas en la pantalla Luces.")) }
            return
        }
        salidaLuces.disparar(nota)
        escenaActual = escena
        if anunciar, ajustes.lucesAnunciar { decirLuces(ajustes.lucesEscenas[escena]) }
    }

    func dispararEscenaSiguiente() {
        disparar(escena: ((escenaActual ?? -1) + 1) % EscenasLuces.cantidad)
    }

    /// Enciende o apaga un efecto de luces (estrobo, apagón, humo).
    func alternar(_ efecto: EfectoLuces) {
        guard midiLucesAbierto else {
            decirConsulta(String(localized: "Las escenas por MIDI están desactivadas. Actívalas en la pantalla Luces."))
            return
        }
        let encender = !efectosLuces.contains(efecto)
        salidaLuces.nota(efecto.nota, encendida: encender)
        if encender { efectosLuces.insert(efecto) } else { efectosLuces.remove(efecto) }
        if ajustes.lucesAnunciar { decirLuces(encender ? String(localized: "\(efecto.titulo) encendido") : String(localized: "\(efecto.titulo) apagado")) }
    }

    private func apagarEfectosLuces() {
        for efecto in efectosLuces { salidaLuces.nota(efecto.nota, encendida: false) }
        efectosLuces = []
    }

    private func decirLuces(_ texto: String) {
        anunciador.decir(Anuncio(texto: texto, categoria: "luces", prioridad: .consulta))
    }

    /// Cómo está la conexión con SoundSwitch, para la pantalla Luces.
    var textoSoundSwitch: String {
        switch estadoSoundSwitch {
        case .apagado: return String(localized: "Desactivado.")
        case .buscando: return String(localized: "Buscando SoundSwitch en esta Mac y en la red local. Ábrelo y elige VirtualDJ como entrada en sus preferencias.")
        case .conectando(let nombre): return String(localized: "Conectando con \(nombre).")
        case .conectado(let nombre): return String(localized: "Conectado con \(nombre).")
        case .error(let texto): return texto
        }
    }

    // MARK: - Mezcladora externa (Xone:96)

    /// Lee los faders de la mezcladora por MIDI y, si está aprendiendo, busca el que se movió.
    private func leerMezcladora(ahora: Date) {
        let lectura = entradaMIDI.recoger()
        valoresMIDI = lectura.valores
        if let objetivo = aprendiendo {
            var elegido: ControlMIDI?
            for m in lectura.movimientos {
                if let c = aprendiz.recibir(m.control, valor: m.valor) { elegido = c; break }
            }
            if let control = elegido {
                asignar(control, a: objetivo)
            } else if ahora.timeIntervalSince(inicioAprendizaje) > 20 {
                aprendiendo = nil
                decirConsulta(String(localized: "No llegó ningún movimiento de la mezcladora. Revisa que esté conectada por USB."))
            }
        }
        let posicionDjay = crossfaderDjay.map { MezcladoraExterna.posicionCrossfaderDjay($0, bipolar: crossfaderBipolar) }
        MezcladoraExterna.aplicar(.init(modo: ajustes.modoMezcla, valores: valoresMIDI,
                                        asignaciones: ajustes.mezclaAsignaciones, lados: ajustes.mezclaLados,
                                        crossfaderDjay: posicionDjay, ladosDjay: ajustes.ladosDjay), a: &discos)
        if vueltas % 8 == 0 {
            if crossfaderDjayVista != posicionDjay { crossfaderDjayVista = posicionDjay }
            if fuentesMIDI != lectura.fuentes { fuentesMIDI = lectura.fuentes }
            if valoresMIDIVista != valoresMIDI { valoresMIDIVista = valoresMIDI }
            if errorMIDI != lectura.error {
                errorMIDI = lectura.error
                if let error = lectura.error {
                    anunciador.decir(Anuncio(texto: error, categoria: "error-midi", prioridad: .informativa))
                }
            }
        }
    }

    /// Aplica el modo de mezcla (se llama al cambiarlo en la pantalla Mezcla): en modo externo
    /// se escucha la mezcladora por MIDI; en modo interno no.
    func aplicarModoMezcla() {
        guard !Entorno.enPruebas else { return }
        switch ajustes.modoMezcla {
        case .externo:
            entradaMIDI.iniciar()
        case .interno:
            aprendiendo = nil
            entradaMIDI.detener()
            valoresMIDI = [:]
            valoresMIDIVista = [:]
            fuentesMIDI = []
            errorMIDI = nil
        }
    }

    /// Texto de la posición del crossfader de djay.
    var textoCrossfaderDjay: String {
        guard let p = crossfaderDjayVista else { return String(localized: "Todavía no llegó su posición; muévelo una vez.") }
        if p <= 0.03 { return String(localized: "Del todo al lado A.") }
        if p >= 0.97 { return String(localized: "Del todo al lado B.") }
        if abs(p - 0.5) <= 0.03 { return String(localized: "Al centro.") }
        return String(localized: "\(Int((p * 100).rounded())) por ciento hacia el lado B.")
    }

    /// Empieza a aprender un fader: la persona lo mueve de punta a punta.
    func aprender(_ objetivo: ObjetivoMezcla) {
        guard ajustes.modoMezcla == .externo else { return }
        aprendiz.reiniciar()
        inicioAprendizaje = Date()
        aprendiendo = objetivo
        decirConsulta(String(localized: "Mueve el \(objetivo.titulo.lowercased()) de arriba abajo."))
    }

    func cancelarAprendizaje() {
        guard aprendiendo != nil else { return }
        aprendiendo = nil
        decirConsulta(String(localized: "Aprendizaje cancelado."))
    }

    func olvidar(_ objetivo: ObjetivoMezcla) {
        guard let control = ajustes.mezclaAsignaciones[objetivo] else { return }
        ajustes.mezclaAsignaciones[objetivo] = nil
        decirConsulta(String(localized: "\(objetivo.titulo) sin asignar."))
        // Si ningún otro fader usa ese control, se olvida su valor.
        if !ajustes.mezclaAsignaciones.values.contains(control) { entradaMIDI.olvidar(control) }
    }

    private func asignar(_ control: ControlMIDI, a objetivo: ObjetivoMezcla) {
        aprendiendo = nil
        // Un control mueve un solo fader: si ya estaba asignado a otro, deja de estarlo.
        var asignaciones = ajustes.mezclaAsignaciones
        let quitados = asignaciones.filter { $0.value == control && $0.key != objetivo }.map(\.key)
        for otro in quitados { asignaciones[otro] = nil }
        asignaciones[objetivo] = control
        ajustes.mezclaAsignaciones = asignaciones
        var texto = String(localized: "Listo: \(objetivo.titulo.lowercased()) aprendido.")
        // No se quita en silencio lo que la persona ya había asignado.
        if !quitados.isEmpty {
            let lista = Formato.lista(quitados.map { $0.titulo.lowercased() })
            texto += String(localized: " Ese control era el \(lista), que queda sin asignar.")
        }
        decirConsulta(texto)
    }

    /// Posición del fader de la mezcladora para la pantalla Mezcla.
    func textoFader(_ objetivo: ObjetivoMezcla) -> String {
        if aprendiendo == objetivo { return String(localized: "Esperando que lo muevas") }
        guard let control = ajustes.mezclaAsignaciones[objetivo] else { return String(localized: "Sin asignar") }
        guard let v = valoresMIDIVista[control] else { return String(localized: "Asignado; todavía no se movió") }
        return String(localized: "\(Int((MezcladoraExterna.posicion(v) * 100).rounded())) por ciento")
    }

    func descripcionControl(_ objetivo: ObjetivoMezcla) -> String? {
        ajustes.mezclaAsignaciones[objetivo]?.descripcion
    }

    // MARK: - Ayudas de mezcla

    /// Lado de la voz para un disco: los impares a la izquierda y los pares a la derecha.
    private func lado(_ disco: Int) -> Float {
        guard ajustes.avisosPorLado else { return 0 }
        return disco % 2 == 1 ? -0.8 : 0.8
    }

    private func avisar(_ alerta: VigilanteMezcla.Alerta) {
        let texto = VigilanteMezcla.texto(alerta)
        switch alerta {
        case .silencio:
            anunciador.decir(Anuncio(texto: texto, tono: .desconectado, categoria: "silencio", prioridad: .finPista,
                                     vence: Date().addingTimeInterval(4)))
        case .saturacion(let n):
            anunciador.decir(Anuncio(texto: texto, categoria: "saturacion-\(n)", prioridad: .tempo,
                                     vence: Date().addingTimeInterval(4), lado: lado(n)))
        case .sinRelevo(let n, _):
            anunciador.decir(Anuncio(texto: texto, categoria: "relevo-\(n)", prioridad: .finPista, lado: lado(n)))
        }
    }

    private func avisarCarga(_ n: Int) {
        guard let d = discos.first(where: { $0.numero == n }) else { return }
        let referencia = discoDeReferencia().flatMap { $0.numero == n ? nil : $0 }
        let texto = VigilanteCarga.texto(d, referencia: referencia, compatibilidad: ajustes.cargaCompatibilidad)
        anunciador.decir(Anuncio(texto: texto, categoria: "carga-\(n)", prioridad: .seccion, lado: lado(n)))
    }

    /// Dice si el disco que se prepara está cuadrado con el que más se oye.
    func decirCuadre() {
        guard fuente == .osc else {
            decirConsulta(sinDatosTexto(nadaCargado: String(localized: "No hay canciones cargadas.")))
            return
        }
        guard let principal = discoDeReferencia() else {
            decirConsulta(String(localized: "Nada suena."))
            return
        }
        let otros = discos.filter { $0.sonando && $0.numero != principal.numero && ajustes.discos.contains($0.numero) }
        guard !otros.isEmpty else {
            decirConsulta(String(localized: "Solo suena el \(Formato.nombreDisco(principal.numero)). Pon a sonar el disco que vas a mezclar."))
            return
        }
        let textos = otros.compactMap { o in
            Cuadre.comparar(entrante: o, principal: principal)
                .map { Cuadre.texto($0, entrante: o.numero, principal: principal.numero) }
        }
        decirConsulta(textos.isEmpty ? String(localized: "djay todavía no envió el compás de los discos.") : textos.joined(separator: " "))
    }

    /// Dice qué discos se oyen en la mezcla y cuáles suenan con el fader abajo.
    func decirMezcla() {
        let vigilados = discos.filter { ajustes.discos.contains($0.numero) }
        let sonando = vigilados.filter(\.sonando)
        guard !sonando.isEmpty else {
            decirConsulta(conectado ? String(localized: "Nada suena.") : sinDatosTexto(nadaCargado: String(localized: "Nada suena.")))
            return
        }
        decirConsulta(Self.textoMezcla(sonando: sonando, modo: ajustes.modoMezcla,
                                       asignaciones: ajustes.mezclaAsignaciones))
    }

    /// Qué se oye en la mezcla. En modo externo, un disco cuyo fader no se conoce no se da por
    /// abierto ni por cerrado: se dice qué falta para saberlo. Es lógica pura.
    nonisolated static func textoMezcla(sonando: [EstadoDisco], modo: ModoMezcla,
                                        asignaciones: [ObjetivoMezcla: ControlMIDI]) -> String {
        let desconocidos = modo == .externo
            ? sonando.filter { $0.faderConocido == nil && $0.gananciaCrossfader > 0.03 } : []
        let conocidos = sonando.filter { d in !desconocidos.contains { $0.numero == d.numero } }
        let seOyen = conocidos.filter(\.abiertoEnMezcla).map { Formato.nombreDisco($0.numero) }
        let cerrados = conocidos.filter { !$0.abiertoEnMezcla && !$0.cortadoPorCrossfader }.map { Formato.nombreDisco($0.numero) }
        let cortados = conocidos.filter(\.cortadoPorCrossfader).map { Formato.nombreDisco($0.numero) }
        var partes: [String] = []
        if !seOyen.isEmpty {
            partes.append(String(localized: "Se oye \(Formato.lista(seOyen))"))
        } else if desconocidos.isEmpty {
            partes.append(String(localized: "No se oye ningún disco"))
        }
        if !cerrados.isEmpty {
            partes.append(cerrados.count == 1 ? String(localized: "\(cerrados[0]) suena con el fader abajo")
                                              : String(localized: "\(Formato.lista(cerrados)) suenan con el fader abajo"))
        }
        if !cortados.isEmpty {
            partes.append(cortados.count == 1 ? String(localized: "El crossfader corta el \(cortados[0])")
                                              : String(localized: "El crossfader corta \(Formato.lista(cortados))"))
        }
        let sinAsignar = desconocidos.filter { d in ObjetivoMezcla.fader(d.numero).flatMap { asignaciones[$0] } == nil }
        let sinMover = desconocidos.filter { d in !sinAsignar.contains { $0.numero == d.numero } }
        if !sinAsignar.isEmpty {
            let nombres = Formato.lista(sinAsignar.map { Formato.nombreDisco($0.numero) })
            partes.append(String(localized: "No sé dónde está el fader de \(nombres): falta aprenderlo en la mezcladora"))
        }
        if !sinMover.isEmpty {
            let nombres = Formato.lista(sinMover.map { Formato.nombreDisco($0.numero) })
            partes.append(String(localized: "No sé dónde está el fader de \(nombres): muévelo una vez"))
        }
        return partes.joined(separator: ". ") + "."
    }

    // MARK: - Reloj MIDI

    /// Aplica los ajustes del reloj (se llama al cambiarlos en la pantalla Reloj MIDI).
    func aplicarReloj() {
        guard !Entorno.enPruebas else { return }
        reloj.configurar(enviar: ajustes.relojActivo, adelantoMs: ajustes.relojAdelantoMs)
        reloj.activarLink(ajustes.relojLink)
        estadoReloj = reloj.estado()
    }

    /// El disco que manda: el que más se oye, o si no, el primero que suena con tempo.
    private func discoDeReferencia() -> EstadoDisco? {
        let validos = discos.filter { $0.sonando && $0.bpm > 20 && $0.bpm < 400 && ajustes.discos.contains($0.numero) }
        if let n = secciones.principal, let d = validos.first(where: { $0.numero == n }) { return d }
        return validos.first
    }

    private func posicionDjay() -> PosicionDjay? {
        guard fuente == .osc, let d = discoDeReferencia() else { return nil }
        // barPhase de djay va de 0 a 4: los tiempos ya recorridos dentro del compás.
        let leida = d.compas.rounded(.down) + min(3.9999, max(0, d.faseCompas)) / CalculoDisparo.tiemposPorCompas
        // La posición es la del último paquete OSC; desde entonces la canción siguió avanzando
        // (en la prueba con el simulador, sin esto el arranque salía unos 36 ms tarde).
        let edad = min(0.25, max(0, Date().timeIntervalSince(ultimoPaquete ?? Date())))
        let posicion = leida + edad * d.bpm / 60 / CalculoDisparo.tiemposPorCompas
        return PosicionDjay(compas: posicion, bpm: d.bpm,
                            compasesHastaFrase: secciones.compasesHastaFrase(de: d.numero, posicion: posicion,
                                                                             compasesFrase: ajustes.frasesCompases))
    }

    /// Arranca los equipos MIDI en el siguiente tiempo, compás o frase (según el ajuste), o los
    /// detiene si ya están en marcha. Con un disparo esperando, lo cancela.
    func arrancarODetenerEquipos() {
        guard ajustes.relojActivo else {
            decirConsulta(String(localized: "El reloj MIDI está apagado. Actívalo en la pantalla Reloj MIDI."))
            return
        }
        let e = reloj.estado()
        if e.disparo != nil {
            reloj.cancelarDisparo()
            estadoReloj = reloj.estado()
            decirConsulta(String(localized: "Disparo cancelado."))
            return
        }
        guard !e.destinos.isEmpty else {
            decirConsulta(String(localized: "No hay equipos MIDI conectados."))
            return
        }
        guard let ahora = reloj.instantanea() else {
            decirConsulta(String(localized: "El reloj MIDI no está listo."))
            return
        }
        let orden: OrdenEquipos = e.enMarcha ? .detener : .arrancar
        let plan = CalculoDisparo.planear(momento: ajustes.relojMomento, orden: orden, tiempoAhora: ahora.tiempo,
                                          ahoraMicros: ahora.micros, tempoLink: ahora.tempo,
                                          compartido: ahora.pares > 0, djay: posicionDjay(),
                                          compasesFrase: ajustes.frasesCompases)
        reloj.armar(orden, plan: plan)
        estadoReloj = reloj.estado()
        decirConsulta(CalculoDisparo.avisoArmado(orden, plan: plan, pedido: ajustes.relojMomento))
    }

    /// Detiene los equipos MIDI ahora mismo.
    func detenerEquiposYa() {
        guard ajustes.relojActivo else {
            decirConsulta(String(localized: "El reloj MIDI está apagado."))
            return
        }
        reloj.detenerYa()
        estadoReloj = reloj.estado()
        decirConsulta(String(localized: "Equipos detenidos."))
    }

    private func equiposDisparados(_ orden: OrdenEquipos) {
        estadoReloj = reloj.estado()
        anunciador.decir(Anuncio(texto: orden == .arrancar ? String(localized: "En marcha.") : String(localized: "Detenidos."),
                                 categoria: "reloj", prioridad: .informativa))
    }

    // MARK: - Datos que djay no envió

    /// djay solo envía el título, la duración y el tempo cuando cambian. Si la app se abrió con
    /// canciones ya cargadas, esos datos se leen una vez de la interfaz de djay (con permiso de
    /// Accesibilidad); sin permiso, la tarjeta del disco explica qué hacer.
    private func revisarDatosQueFaltan(recibiendo: Bool, ahora: Date) {
        guard recibiendo else {
            fijarSinDatos([])
            lecturaInicialPendiente = true
            return
        }
        let faltan = Set(discos.filter { !$0.tieneCancion && ($0.sonando || $0.tiempo > 0.5) }.map(\.numero))
        if lecturaInicialPendiente, permisoAccesibilidad, !completando {
            lecturaInicialPendiente = false
            completando = true
            ultimoIntentoCompletar = ahora
            completador.leer { [weak self] datos in self?.datosLeidos(datos) }
            return
        }
        guard !faltan.isEmpty else {
            fijarSinDatos([])
            return
        }
        guard permisoAccesibilidad else {
            fijarSinDatos(faltan)
            return
        }
        fijarSinDatos([])
        guard !completando, ahora.timeIntervalSince(ultimoIntentoCompletar) >= 4 else { return }
        completando = true
        ultimoIntentoCompletar = ahora
        completador.leer { [weak self] datos in self?.datosLeidos(datos) }
    }

    private func fijarSinDatos(_ valor: Set<Int>) {
        if discosSinDatos != valor { discosSinDatos = valor }
    }

    private func datosLeidos(_ datos: [Int: DatosCancion]) {
        completando = false
        for (n, d) in datos {
            guard let i = discos.firstIndex(where: { $0.numero == n }) else { continue }
            d.completar(&discos[i])
        }
        // Lo leído de la pantalla son canciones que ya estaban cargadas: no se anuncian como nuevas.
        carga.absorber(discos)
        if !datos.isEmpty { discosVista = discos }
    }

    private func avisarFinPista(_ aviso: VigilanteFinPista.Aviso) {
        let texto = Formato.avisoFinPista(plantilla: ajustes.plantilla, disco: aviso.disco, segundos: aviso.segundos)
        let conVoz = ajustes.vozActiva
        let conTono = ajustes.tonoActivo || !conVoz
        anunciador.decir(Anuncio(texto: conVoz ? texto : nil, tono: conTono ? .finPista : nil,
                                 categoria: "fin-\(aviso.disco)", prioridad: .finPista, lado: lado(aviso.disco)))
    }

    private func avisar(_ evento: VigilanteSecciones.Evento) {
        switch evento {
        case .seccion(let disco, let tipo, let siguiente):
            let modo = ajustes.seccionesModo
            if modo.conTono { anunciador.tono(.seccion) }
            guard modo.conVoz else { return }
            let texto = Formato.avisoSeccion(disco: disco, tipo: tipo, siguiente: siguiente,
                                             incluirDisco: ajustes.seccionesDiscos == .todos,
                                             decirSiguiente: ajustes.seccionesSiguiente)
            anunciador.decir(Anuncio(texto: texto, categoria: "seccion-\(disco)", prioridad: .seccion,
                                     vence: Date().addingTimeInterval(4), lado: lado(disco)))
        case .frase:
            anunciador.tono(.frase)
        case .cuenta(_, let tiempo):
            anunciador.tono(.cuenta(tiempo: tiempo))
        }
    }

    private func avisarTemposPendientes(ahora: Date) {
        guard let primero = tempoPendiente.values.min(), ahora.timeIntervalSince(primero) >= 0.2 else { return }
        let cambiados = discos.filter { tempoPendiente[$0.numero] != nil && $0.bpm > 1 }
        tempoPendiente.removeAll()
        let opciones = ajustes.opcionesTempo
        for grupo in Formato.agruparPorTempo(cambiados, decimales: opciones.decimales) {
            let texto: String
            if grupo.count > 1 {
                texto = Formato.avisoTempoJuntos(grupo, opciones: opciones)
            } else if let d = grupo.first {
                let referencia = ajustes.tempoComparar ? Formato.referencia(para: d.numero, en: discos) : nil
                texto = Formato.avisoTempo(disco: d, referencia: referencia, opciones: opciones)
            } else {
                continue
            }
            for d in grupo { anunciador.quitarPendiente(categoria: "tempo-\(d.numero)") }
            anunciador.decir(Anuncio(texto: texto, tono: ajustes.tempoTono ? .tempo : nil,
                                     categoria: "tempo-" + grupo.map { String($0.numero) }.joined(separator: "-"),
                                     prioridad: .tempo, lado: grupo.count == 1 ? lado(grupo[0].numero) : 0))
        }
    }

    private func decirConsulta(_ texto: String) {
        anunciador.decir(Anuncio(texto: texto, categoria: "consulta", prioridad: .consulta))
    }

    private func sinDatosTexto(nadaCargado: String) -> String {
        switch fuente {
        case .ninguna:
            return djayAbierto ? String(localized: "No llegan datos de djay. Revisa que OSC esté activado en sus ajustes.")
                               : String(localized: "djay Pro está cerrado.")
        case .osc, .interfaz:
            if !discosSinDatos.isEmpty {
                return String(localized: "djay no envió los datos de las canciones cargadas. Da permiso de Accesibilidad a la app, o vuelve a cargarlas en djay.")
            }
            return nadaCargado
        }
    }

    // MARK: - Conexión

    private func revisarConexion(recibiendo: Bool) {
        guard ajustes.anunciarConexion else {
            conexionAnunciada = recibiendo
            return
        }
        // Primera vez: solo se anuncia si llegan datos (no se avisa una falta al abrir la app).
        guard let anterior = conexionAnunciada else {
            if recibiendo {
                conexionAnunciada = true
                anunciador.decir(Anuncio(texto: String(localized: "Conectado con djay"), tono: .conectado,
                                         categoria: "conexion", prioridad: .informativa))
            }
            return
        }
        guard anterior != recibiendo else { return }
        conexionAnunciada = recibiendo
        if recibiendo {
            anunciador.decir(Anuncio(texto: String(localized: "Conectado con djay"), tono: .conectado,
                                     categoria: "conexion", prioridad: .informativa))
        } else {
            let texto = LectorInterfazDjay.djayAbierto()
                ? String(localized: "Se perdió la conexión con djay")
                : String(localized: "djay Pro se cerró")
            anunciador.decir(Anuncio(texto: texto, tono: .desconectado,
                                     categoria: "conexion", prioridad: .informativa))
        }
    }

    private func receptorCambio(_ estado: EstadoReceptor) {
        let anterior = estadoReceptor
        estadoReceptor = estado
        guard estado != anterior else { return }
        switch estado {
        case .puertoOcupado(let p):
            anunciador.decir(Anuncio(texto: String(localized: "El puerto \(p) está ocupado por otra app. Elige otro en Ajustes, Conexión con djay."),
                                     categoria: "receptor", prioridad: .informativa))
        case .error(let mensaje):
            anunciador.decir(Anuncio(texto: String(localized: "No se pudo recibir OSC: \(mensaje)"),
                                     categoria: "receptor", prioridad: .informativa))
        case .escuchando, .detenido:
            break
        }
    }

    private func salidaCambio(_ estado: EstadoSalida) {
        let anterior = estadoSalida
        estadoSalida = estado
        guard estado != anterior else { return }
        if case .respaldo = estado {
            anunciador.decir(Anuncio(texto: String(localized: "La salida de audio elegida no está disponible. Los avisos van por la salida del sistema."),
                                     categoria: "salida", prioridad: .informativa))
        }
    }

    // MARK: - Respaldo por lectura de pantalla

    private func actualizarRespaldo() {
        let quiere = ajustes.respaldoAccesibilidad && fuente != .osc && !Entorno.enPruebas
        if quiere, lectorInterfaz == nil {
            let lector = LectorInterfazDjay { [weak self] r in self?.lecturaInterfaz(r) }
            lectorInterfaz = lector
            lector.iniciar()
        } else if !quiere, let lector = lectorInterfaz {
            lector.detener()
            lectorInterfaz = nil
            discosEnTranscurrido = []
            for i in discos.indices { discos[i].restanteDirecto = nil }
        }
    }

    private func lecturaInterfaz(_ r: LectorInterfazDjay.Resultado) {
        guard lectorInterfaz != nil, fuente != .osc else { return }
        permisoAccesibilidad = r.permiso
        discosEnTranscurrido = r.discosEnTranscurrido
        let vistos = Set(r.lecturas.map(\.disco))
        for i in discos.indices {
            let n = discos[i].numero
            if let l = r.lecturas.first(where: { $0.disco == n }) {
                let anterior = discos[i].restanteDirecto
                discos[i].restanteDirecto = l.restante
                if let s = l.sonando {
                    discos[i].sonando = s
                } else if let a = anterior, let ahora = l.restante {
                    discos[i].sonando = a - ahora > 0.1 && a - ahora < 2
                }
            } else if !vistos.contains(n) {
                discos[i].restanteDirecto = nil
                discos[i].sonando = false
            }
        }
    }

    // MARK: - Textos de estado

    /// Una frase clara sobre la conexión con djay.
    var textoConexion: String {
        switch estadoReceptor {
        case .puertoOcupado(let p):
            return String(localized: "El puerto \(p) está ocupado por otra app. Elige otro puerto en Ajustes, Conexión con djay, y ponlo también en djay.")
        case .error(let m):
            return String(localized: "No se pudo abrir el receptor OSC: \(m)")
        case .detenido, .escuchando:
            break
        }
        switch fuente {
        case .osc:
            if !permisoAccesibilidad {
                return String(localized: "Conectado con djay Pro por OSC. djay solo envía los datos de una canción al cargarla: si ya había canciones cargadas al abrir esta app, vuelve a cargarlas, o da permiso de Accesibilidad a la app para que las lea.")
            }
            return String(localized: "Conectado con djay Pro por OSC.")
        case .interfaz:
            if !permisoAccesibilidad { return String(localized: "Falta el permiso de Accesibilidad para leer la pantalla de djay.") }
            return djayAbierto ? String(localized: "Leyendo el tiempo restante en la pantalla de djay (versión anterior a djay Pro 6).") : String(localized: "djay Pro está cerrado.")
        case .ninguna:
            if !djayAbierto { return String(localized: "djay Pro está cerrado. Ábrelo para empezar.") }
            return String(localized: "djay Pro está abierto, pero no llegan datos. Activa OSC en los ajustes de djay: Avanzado, Activar OSC, dirección 127.0.0.1, puerto \(ajustes.puertoOSC).")
        }
    }

    var conectado: Bool { fuente != .ninguna }
}
