import Foundation

/// Alertas de la mezcla: silencio en la pista, saturación y pista por terminar sin relevo.
/// Es lógica pura, con el reloj inyectado.
struct VigilanteMezcla {

    struct Configuracion: Sendable, Equatable {
        var silencio = true
        var saturacion = true
        var relevo = true
        /// Segundos antes del final en que se revisa si hay otro disco listo.
        var segundosRelevo = 45
        var discos: Set<Int> = [1, 2, 3, 4]
    }

    enum Alerta: Sendable, Equatable {
        /// Hay discos sonando, pero ninguno se oye por los faders.
        /// `porCrossfader`: los discos que corta el crossfader (los demás tienen el fader abajo).
        case silencio(discos: [Int], porCrossfader: [Int] = [])
        case saturacion(disco: Int)
        case sinRelevo(disco: Int, segundos: Int)
    }

    /// Cuánto tiene que durar el silencio para avisar (un corte breve es parte de la mezcla).
    static let esperaSilencio: TimeInterval = 2.0
    /// Nivel de djay (dB) por encima del cual una lectura cuenta como alta.
    static let umbralSaturacion: Double = 0
    /// Ventana en la que se miran las lecturas de cada disco.
    static let ventanaSaturacion: TimeInterval = 2
    /// Parte de las lecturas de la ventana que tiene que estar alta para avisar.
    /// Medido con djay real (3 de diciembre de 2026): el medidor de cada disco va antes del fader y
    /// una canción normal pasa de 0 dB en picos (hasta +2,5 dB, el 2 a 3 % de las lecturas, nunca
    /// más del 12 % de una ventana de 2 s). Una canción que entra 3 dB más fuerte sí pasa del 60 %.
    static let fraccionSaturacion = 0.6
    /// No se repite la alerta de saturación del mismo disco antes de esto.
    static let pausaSaturacion: TimeInterval = 15
    /// Un disco está listo para relevar si le quedan al menos estos segundos más que el umbral.
    static let margenListo: Double = 15

    private var silencioDesde: Date?
    private var silencioAvisado = false
    /// Lecturas recientes de cada disco: cuándo y si pasaron el umbral.
    private var lecturas: [Int: [(fecha: Date, alta: Bool)]] = [:]
    private var ultimaSaturacion: [Int: Date] = [:]
    /// Canción del disco principal de la que ya se avisó la falta de relevo.
    private var relevoAvisado: [Int: String] = [:]

    mutating func revisar(_ discos: [EstadoDisco], principal: Int?, ahora: Date,
                          configuracion c: Configuracion) -> [Alerta] {
        let vigilados = discos.filter { c.discos.contains($0.numero) }
        var alertas: [Alerta] = []

        // Silencio en la pista.
        let sonando = vigilados.filter(\.sonando)
        if c.silencio, !sonando.isEmpty, !sonando.contains(where: \.abiertoEnMezcla) {
            let desde = silencioDesde ?? ahora
            silencioDesde = desde
            if !silencioAvisado, ahora.timeIntervalSince(desde) >= Self.esperaSilencio {
                silencioAvisado = true
                alertas.append(.silencio(discos: sonando.map(\.numero),
                                         porCrossfader: sonando.filter(\.cortadoPorCrossfader).map(\.numero)))
            }
        } else {
            silencioDesde = nil
            silencioAvisado = false
        }

        // Saturación.
        // Satura si la mayor parte de las lecturas de los últimos 2 s pasan de 0 dB: los picos
        // sueltos de una canción bien masterizada no cuentan.
        for d in vigilados {
            guard c.saturacion, d.sonando, d.abiertoEnMezcla else {
                lecturas[d.numero] = nil
                continue
            }
            var lista = (lecturas[d.numero] ?? []).filter { ahora.timeIntervalSince($0.fecha) <= Self.ventanaSaturacion }
            lista.append((ahora, d.nivel > Self.umbralSaturacion))
            lecturas[d.numero] = lista
            guard let primera = lista.first, ahora.timeIntervalSince(primera.fecha) >= Self.ventanaSaturacion * 0.9 else { continue }
            let altas = lista.filter(\.alta).count
            let pausado = ultimaSaturacion[d.numero].map { ahora.timeIntervalSince($0) < Self.pausaSaturacion } ?? false
            if Double(altas) >= Self.fraccionSaturacion * Double(lista.count), !pausado {
                ultimaSaturacion[d.numero] = ahora
                lecturas[d.numero] = []
                alertas.append(.saturacion(disco: d.numero))
            }
        }

        // Pista por terminar sin otro disco listo.
        if c.relevo, let n = principal, let d = vigilados.first(where: { $0.numero == n }),
           d.sonando, let r = d.restante, r > 0, r <= Double(c.segundosRelevo), d.duracion > Double(c.segundosRelevo) {
            let otroListo = vigilados.contains { o in
                o.numero != n && o.tieneCancion && (o.restante ?? 0) > Double(c.segundosRelevo) + Self.margenListo
            }
            if !otroListo, relevoAvisado[n] != d.identidadCancion {
                relevoAvisado[n] = d.identidadCancion
                alertas.append(.sinRelevo(disco: n, segundos: Int(r.rounded())))
            }
        }
        return alertas
    }

    /// Por qué no se oyen unos discos que suenan: «el Disco 1 suena con el fader abajo»,
    /// «el crossfader corta el Disco 2».
    static func frasesCerrados(porFader: [Int], porCrossfader: [Int]) -> [String] {
        var frases: [String] = []
        if !porFader.isEmpty {
            let nombres = Formato.lista(porFader.map(Formato.nombreDisco))
            frases.append(porFader.count == 1 ? String(localized: "el \(nombres) suena con el fader abajo") : String(localized: "\(nombres) suenan con el fader abajo"))
        }
        if !porCrossfader.isEmpty {
            let nombres = Formato.lista(porCrossfader.map(Formato.nombreDisco))
            frases.append(porCrossfader.count == 1 ? String(localized: "el crossfader corta el \(nombres)") : String(localized: "el crossfader corta \(nombres)"))
        }
        return frases
    }

    static func texto(_ alerta: Alerta) -> String {
        switch alerta {
        case .silencio(let discos, let porCrossfader):
            let porFader = discos.filter { !porCrossfader.contains($0) }
            return String(localized: "Silencio: ") + frasesCerrados(porFader: porFader, porCrossfader: porCrossfader).joined(separator: String(localized: " y ")) + "."
        case .saturacion(let n):
            return String(localized: "\(Formato.nombreDisco(n)) satura.")
        case .sinRelevo(let n, let s):
            return String(localized: "\(Formato.nombreDisco(n)) termina en \(Formato.tiempoHablado(Double(s))) y no hay otro disco listo.")
        }
    }
}

/// Avisa cuando se carga una canción, con sus datos y si combina con el disco que más se oye.
/// Es lógica pura, con el reloj inyectado.
struct VigilanteCarga {

    /// Se espera un momento tras la carga: djay envía el título, el tempo y la tonalidad por separado.
    static let espera: TimeInterval = 1.2
    /// Al empezar, los datos que llegan (o que la app lee de la pantalla) no son cargas nuevas.
    static let arranque: TimeInterval = 4

    private var conocidas: [Int: String] = [:]
    private var pendientes: [Int: Date] = [:]
    private var inicio: Date?

    /// Devuelve los discos cuya canción nueva ya se puede anunciar.
    mutating func revisar(_ discos: [EstadoDisco], ahora: Date, discosVigilados: Set<Int>) -> [Int] {
        let comienzo = inicio ?? ahora
        inicio = comienzo
        let arrancando = ahora.timeIntervalSince(comienzo) < Self.arranque
        var listos: [Int] = []
        for d in discos {
            let identidad = d.cargada && !d.titulo.isEmpty ? d.identidadCancion : ""
            if conocidas[d.numero] != identidad {
                conocidas[d.numero] = identidad
                if identidad.isEmpty || arrancando || !discosVigilados.contains(d.numero) {
                    pendientes[d.numero] = nil
                } else {
                    pendientes[d.numero] = ahora
                }
            }
            if let desde = pendientes[d.numero], ahora.timeIntervalSince(desde) >= Self.espera {
                pendientes[d.numero] = nil
                listos.append(d.numero)
            }
        }
        return listos
    }

    /// Toma como ya conocidas las canciones de ahora, sin anunciarlas: se usa cuando la app lee de la
    /// pantalla de djay las canciones que ya estaban cargadas (no son cargas nuevas).
    mutating func absorber(_ discos: [EstadoDisco]) {
        for d in discos {
            conocidas[d.numero] = d.cargada && !d.titulo.isEmpty ? d.identidadCancion : ""
            pendientes[d.numero] = nil
        }
    }

    /// «Disco 2: Título, de Artista. 128 BPM, Fa menor, 4 A, 6 minutos 2 segundos. Combina con el Disco 1.»
    static func texto(_ d: EstadoDisco, referencia: EstadoDisco?, compatibilidad: Bool) -> String {
        var partes: [String] = []
        let cancion = Formato.cancion(d)
        partes.append(cancion.isEmpty ? "\(Formato.nombreDisco(d.numero)) cargado" : "\(Formato.nombreDisco(d.numero)): \(cancion)")
        var datos: [String] = []
        let bpm = d.bpm > 1 ? d.bpm : d.bpmCancion
        if bpm > 1 { datos.append("\(Formato.numero(bpm, decimales: 1)) BPM") }
        let tonalidad = d.tonalidad ?? d.tonalidadCancion
        if let nombre = Tonalidad.nombre(tonalidad), let camelot = Tonalidad.camelot(tonalidad) {
            datos.append("\(nombre), \(camelot.numero) \(camelot.letra)")
        }
        if d.duracion > 0 { datos.append(Formato.tiempoHablado(d.duracion)) }
        if !datos.isEmpty { partes.append(datos.joined(separator: ", ")) }
        if compatibilidad, let r = referencia, r.numero != d.numero,
           let relacion = Tonalidad.relacion(tonalidad, r.tonalidad ?? r.tonalidadCancion) {
            partes.append(relacion.frase(con: Formato.nombreDisco(r.numero)))
        }
        return partes.joined(separator: ". ") + "."
    }
}

/// Avisa los cambios de loops, efectos y Neural Mix. Es lógica pura.
struct VigilanteEfectos {

    struct Configuracion: Sendable, Equatable {
        var loops = true
        var efectos = true
        var neural = true
        var discos: Set<Int> = [1, 2, 3, 4]
    }

    private struct Foto: Equatable {
        var loopActivo: Bool?
        var loopTiempos: Double?
        var efectos: [Int: EfectoDisco]
        var neural: [String: ParteNeural]
    }

    private var fotos: [Int: Foto] = [:]

    /// Devuelve, por disco, el texto de lo que cambió (sin el nombre del disco).
    mutating func revisar(_ discos: [EstadoDisco], configuracion c: Configuracion) -> [(disco: Int, texto: String)] {
        var avisos: [(Int, String)] = []
        for d in discos {
            let ahora = Foto(loopActivo: d.loopActivo, loopTiempos: d.tiemposDelLoop, efectos: d.efectos, neural: d.partesNeural)
            defer { fotos[d.numero] = ahora }
            // La primera vez solo se toma nota: no es un cambio.
            guard let antes = fotos[d.numero], antes != ahora, c.discos.contains(d.numero) else { continue }
            var partes: [String] = []

            if c.loops {
                if let activo = ahora.loopActivo, activo != antes.loopActivo, antes.loopActivo != nil || activo {
                    partes.append(activo ? Self.textoLoop(ahora.loopTiempos) : String(localized: "loop quitado"))
                } else if ahora.loopActivo == true, let t = ahora.loopTiempos, t != antes.loopTiempos {
                    partes.append(Self.textoLoop(t))
                }
            }

            if c.efectos {
                for ranura in ahora.efectos.keys.sorted() {
                    guard let e = ahora.efectos[ranura] else { continue }
                    // djay envía los efectos solo al cambiar: si todavía no se sabía nada de esta
                    // ranura, estaba apagada (comprobado con djay real el 3 de diciembre de 2026).
                    let p = antes.efectos[ranura] ?? EfectoDisco()
                    guard p.activo != e.activo else { continue }
                    let nombre = e.tipo.isEmpty ? String(localized: "efecto \(ranura)") : Self.nombreEfecto(e.tipo)
                    partes.append(e.activo ? String(localized: "\(nombre) activado") : String(localized: "\(nombre) desactivado"))
                }
            }

            if c.neural {
                for clave in ahora.neural.keys.sorted() {
                    // djay envía Neural Mix solo al cambiar: la primera vez que llega una parte, antes
                    // estaba sin solo y sin silenciar (con djay real, el solo de voces no se avisaba).
                    guard let n = ahora.neural[clave] else { continue }
                    let p = antes.neural[clave] ?? ParteNeural()
                    let parte = Self.frasesParte(clave)
                    if n.solo != p.solo { partes.append(n.solo ? parte.solo : parte.sinSolo) }
                    if n.silenciada != p.silenciada { partes.append(n.silenciada ? parte.sin : parte.vuelve) }
                }
            }
            if !partes.isEmpty { avisos.append((d.numero, partes.joined(separator: ", "))) }
        }
        return avisos.map { (disco: $0.0, texto: $0.1) }
    }

    static func textoLoop(_ tiempos: Double?) -> String {
        // Valores absurdos (un loop de 1e-300 o de 1e300 tiempos) no deben cerrar la app al pasarlos a entero.
        guard let t = tiempos, t.isFinite, t >= 1.0 / 64, t <= 10_000 else { return String(localized: "loop activado") }
        if t < 1 {
            switch Int((1 / t).rounded()) {
            case 2: return String(localized: "loop de medio tiempo")
            case 4: return String(localized: "loop de un cuarto de tiempo")
            case 8: return String(localized: "loop de un octavo de tiempo")
            case let n: return String(localized: "loop de un tiempo dividido en \(n)")
            }
        }
        let n = Int(t.rounded())
        return n == 1 ? String(localized: "loop de 1 tiempo") : String(localized: "loop de \(n) tiempos")
    }

    /// Las frases de una parte de Neural Mix, completas para que concuerden en cada idioma
    /// («vuelven las voces», «vuelve el bajo»).
    struct FrasesParte: Equatable {
        let solo: String
        let sinSolo: String
        let sin: String
        let vuelve: String
    }

    static func frasesParte(_ clave: String) -> FrasesParte {
        let c = clave.lowercased()
        if c.contains("vocal") || c.contains("acapp") {
            return FrasesParte(solo: String(localized: "solo voces"), sinSolo: String(localized: "sin solo de voces"),
                               sin: String(localized: "sin voces"), vuelve: String(localized: "vuelven las voces"))
        }
        if c.contains("drum") {
            return FrasesParte(solo: String(localized: "solo batería"), sinSolo: String(localized: "sin solo de batería"),
                               sin: String(localized: "sin batería"), vuelve: String(localized: "vuelve la batería"))
        }
        if c.contains("bass") {
            return FrasesParte(solo: String(localized: "solo bajo"), sinSolo: String(localized: "sin solo de bajo"),
                               sin: String(localized: "sin bajo"), vuelve: String(localized: "vuelve el bajo"))
        }
        if c.contains("harmon") {
            return FrasesParte(solo: String(localized: "solo armonía"), sinSolo: String(localized: "sin solo de armonía"),
                               sin: String(localized: "sin armonía"), vuelve: String(localized: "vuelve la armonía"))
        }
        if c.contains("instrument") {
            return FrasesParte(solo: String(localized: "solo instrumental"), sinSolo: String(localized: "sin solo de instrumental"),
                               sin: String(localized: "sin instrumental"), vuelve: String(localized: "vuelve el instrumental"))
        }
        return FrasesParte(solo: String(localized: "solo \(clave)"), sinSolo: String(localized: "sin solo de \(clave)"),
                           sin: String(localized: "sin \(clave)"), vuelve: String(localized: "vuelve \(clave)"))
    }

    /// Los efectos de djay llegan con su nombre en inglés: se dejan como están (Echo, Flanger...).
    static func nombreEfecto(_ tipo: String) -> String {
        tipo.trimmingCharacters(in: .whitespaces)
    }
}

/// La ayuda para cuadrar a oído: compara un disco con el que más se oye. Es lógica pura.
enum Cuadre {

    struct Resultado: Sendable, Equatable {
        /// Diferencia de tempo (entrante menos principal), en BPM.
        let diferenciaBPM: Double
        /// Desfase de los tiempos en milisegundos: positivo si el entrante va adelantado.
        let desfaseMs: Double
        /// Tiempos de diferencia dentro del compás (de −2 a 2), redondeado.
        let tiemposCorridos: Int
    }

    /// Dentro de esto se considera que los tiempos caen juntos.
    static let toleranciaMs: Double = 10

    static func comparar(entrante e: EstadoDisco, principal p: EstadoDisco) -> Resultado? {
        guard e.sonando, p.sonando, e.bpm > 20, p.bpm > 20 else { return nil }
        let faseE = min(3.9999, max(0, e.faseCompas))
        let faseP = min(3.9999, max(0, p.faseCompas))
        // Desfase del tiempo, entre −0,5 y 0,5 tiempos.
        var tiempo = (faseE - faseP).truncatingRemainder(dividingBy: 1)
        if tiempo >= 0.5 { tiempo -= 1 }
        if tiempo < -0.5 { tiempo += 1 }
        // Desfase en el compás, entre −2 y 2 tiempos.
        var compas = (faseE - faseP).truncatingRemainder(dividingBy: 4)
        if compas >= 2 { compas -= 4 }
        if compas < -2 { compas += 4 }
        let corridos = Int((compas - tiempo).rounded())
        return Resultado(diferenciaBPM: e.bpm - p.bpm, desfaseMs: tiempo * 60_000 / p.bpm, tiemposCorridos: corridos)
    }

    static func texto(_ r: Resultado, entrante: Int, principal: Int) -> String {
        var partes: [String] = []
        let bpm = abs(r.diferenciaBPM)
        if bpm < 0.05 {
            partes.append(String(localized: "mismo tempo"))
        } else {
            let cifra = Formato.numero(bpm, decimales: bpm < 1 ? 2 : 1)
            partes.append(r.diferenciaBPM > 0 ? String(localized: "\(cifra) BPM más rápido") : String(localized: "\(cifra) BPM más lento"))
        }
        let ms = abs(r.desfaseMs)
        if ms < toleranciaMs {
            partes.append(String(localized: "en fase"))
        } else {
            let cifra = Int(ms.rounded())
            partes.append(r.desfaseMs > 0 ? String(localized: "adelantado \(cifra) milisegundos") : String(localized: "atrasado \(cifra) milisegundos"))
        }
        if r.tiemposCorridos != 0 {
            let n = abs(r.tiemposCorridos)
            partes.append(n == 1 ? String(localized: "corrido 1 tiempo en el compás") : String(localized: "corrido \(n) tiempos en el compás"))
        }
        return String(localized: "\(Formato.nombreDisco(entrante)) contra el \(Formato.nombreDisco(principal)): ") + partes.joined(separator: ", ") + "."
    }
}
