import XCTest
import Carbon.HIToolbox
@testable import Accessible_Partner_DJ

/// Simula un disco de djay a 120 BPM (un compás cada 2 segundos), con secciones que empiezan en
/// compases que no son múltiplos de 8, como en las canciones reales.
private struct DiscoSimulado {
    var disco: EstadoDisco
    /// (compás de inicio, tipo); la siguiente sección es la de la entrada que sigue.
    var secciones: [(Int, String)]
    var tiempo: Double = 0
    /// Como djay real: la sección nueva llega una vuelta después del cambio de compás.
    var seccionTardia = false
    private var compasAnterior = 0

    init(numero: Int, secciones: [(Int, String)]) {
        disco = EstadoDisco(numero: numero)
        disco.cargada = true
        disco.titulo = "Canción \(numero)"
        disco.duracion = 600
        disco.bpm = 120
        disco.nivel = -10
        self.secciones = secciones
        fijar()
    }

    mutating func avanzar(_ dt: Double) {
        tiempo += dt
        fijar()
    }

    mutating func fijar() {
        disco.tiempo = tiempo
        let compas = Int(tiempo / 2) + 1
        let dentro = tiempo.truncatingRemainder(dividingBy: 2)
        disco.compas = Double(compas)
        disco.faseCompas = dentro * 2
        disco.tiempoDelCompas = Double(Int(dentro / 0.5) + 1)
        disco.fase = (dentro / 0.5).truncatingRemainder(dividingBy: 1)
        let compasSeccion = seccionTardia ? compasAnterior : compas
        compasAnterior = compas
        if let i = secciones.lastIndex(where: { $0.0 <= compasSeccion }) {
            disco.seccion = secciones[i].1
            disco.seccionSiguiente = i + 1 < secciones.count ? secciones[i + 1].1 : ""
        } else {
            disco.seccion = ""
            disco.seccionSiguiente = secciones.first?.1 ?? ""
        }
    }
}

final class PruebasSecciones: XCTestCase {

    private let dt = 1.0 / 30
    private func config(frases: Bool = false, compases: Int = 8, cuenta: Bool = false,
                        soloPrincipal: Bool = false) -> VigilanteSecciones.Configuracion {
        .init(secciones: true, frases: frases, compasesFrase: compases, cuenta: cuenta,
              soloPrincipal: soloPrincipal, discos: [1, 2, 3, 4])
    }

    /// Hace sonar los discos durante `segundos` y devuelve los eventos con el compás en que llegaron.
    private func tocar(_ discos: inout [DiscoSimulado], _ v: inout VigilanteSecciones, reloj: inout Date,
                       segundos: Double, config c: VigilanteSecciones.Configuracion,
                       sonando: Bool = true) -> [(VigilanteSecciones.Evento, Int, Int)] {
        var eventos: [(VigilanteSecciones.Evento, Int, Int)] = []
        for _ in 0..<Int(segundos / dt) {
            reloj += dt
            for i in discos.indices {
                discos[i].disco.sonando = sonando
                if sonando { discos[i].avanzar(dt) }
            }
            for e in v.revisar(discos.map(\.disco), ahora: reloj, configuracion: c) {
                let d = discos[0].disco
                eventos.append((e, Int(d.compas), Int(d.tiempoDelCompas)))
            }
        }
        return eventos
    }

    func testCambioDeSeccionSeAvisaEnElTiempoUno() {
        var discos = [DiscoSimulado(numero: 1, secciones: [(1, "Intro"), (11, "Groove"), (27, "Buildup")])]
        var v = VigilanteSecciones()
        var reloj = Date(timeIntervalSince1970: 1_000)
        let eventos = tocar(&discos, &v, reloj: &reloj, segundos: 60, config: config())
        XCTAssertEqual(eventos.count, 2, "La sección inicial no se avisa; sí Groove y Buildup")
        XCTAssertEqual(eventos.first?.0, .seccion(disco: 1, tipo: "Groove", siguiente: "Buildup"))
        XCTAssertEqual(eventos.first?.1, 11)
        XCTAssertEqual(eventos.first?.2, 1, "Justo en el primer tiempo")
        XCTAssertEqual(eventos.last?.0, .seccion(disco: 1, tipo: "Buildup", siguiente: ""))
    }

    func testFrasesSeCuentanDesdeLaSeccion() {
        // La sección empieza en el compás 11: las frases de 8 caen en 19 y 27, no en 9, 17, 25.
        var discos = [DiscoSimulado(numero: 1, secciones: [(1, "Intro"), (11, "Groove")])]
        var v = VigilanteSecciones()
        var reloj = Date(timeIntervalSince1970: 1_000)
        let eventos = tocar(&discos, &v, reloj: &reloj, segundos: 56, config: config(frases: true, cuenta: true))
        let frases = eventos.filter { if case .frase = $0.0 { return true } else { return false } }.map(\.1)
        XCTAssertEqual(frases, [19, 27])
        let cuentas = eventos.compactMap { e -> (Int, Int)? in
            if case .cuenta(_, let t) = e.0 { return (e.1, t) } else { return nil }
        }
        XCTAssertEqual(cuentas.map(\.0), [18, 18, 18, 18, 26, 26, 26, 26], "Cuenta en el compás anterior a la frase")
        XCTAssertEqual(cuentas.map(\.1), [1, 2, 3, 4, 1, 2, 3, 4])
    }

    func testFraseYSeccionEnElMismoCompasSuenaSoloLaSeccion() {
        // En djay real la sección nueva llega una vuelta después del compás: antes sonaban
        // el beep de frase y el tono de sección encimados.
        var disco = DiscoSimulado(numero: 1, secciones: [(1, "Intro"), (11, "Groove"), (27, "Drop")])
        disco.seccionTardia = true
        var discos = [disco]
        var v = VigilanteSecciones()
        var reloj = Date(timeIntervalSince1970: 1_000)
        let eventos = tocar(&discos, &v, reloj: &reloj, segundos: 60, config: config(frases: true))
        let frases = eventos.filter { if case .frase = $0.0 { return true } else { return false } }.map(\.1)
        let secciones = eventos.filter { if case .seccion = $0.0 { return true } else { return false } }.map(\.1)
        XCTAssertEqual(secciones, [11, 27])
        XCTAssertEqual(frases, [19], "En el compás 27 cambia la sección: no hay beep de frase")
    }

    func testCompasesHastaLaProximaFrase() {
        // Para el disparo del reloj MIDI: la sección empieza en el compás 11; frases de 8 compases.
        var discos = [DiscoSimulado(numero: 1, secciones: [(1, "Intro"), (11, "Groove")])]
        var v = VigilanteSecciones()
        var reloj = Date(timeIntervalSince1970: 1_000)
        _ = tocar(&discos, &v, reloj: &reloj, segundos: 12, config: config())
        XCTAssertNil(v.compasesHastaFrase(de: 1, posicion: 7, compasesFrase: 8), "Antes del primer cambio de sección no se sabe")
        _ = tocar(&discos, &v, reloj: &reloj, segundos: 15, config: config())
        let d = discos[0].disco
        let posicion = d.compas.rounded(.down) + d.faseCompas / 4
        XCTAssertEqual(posicion, 14.5, accuracy: 0.05)
        XCTAssertEqual(v.compasesHastaFrase(de: 1, posicion: posicion, compasesFrase: 8) ?? -1, 4.5, accuracy: 0.05)
        XCTAssertEqual(v.compasesHastaFrase(de: 1, posicion: posicion, compasesFrase: 16) ?? -1, 12.5, accuracy: 0.05)
        XCTAssertEqual(v.compasesHastaFrase(de: 1, posicion: 19, compasesFrase: 8) ?? -1, 8, accuracy: 0.001,
                       "Justo en el inicio de una frase, la próxima está a una frase entera")
    }

    func testSinCambioDeSeccionNoHayFrases() {
        // Al abrir la app a mitad de una sección no se sabe dónde empiezan las frases.
        var discos = [DiscoSimulado(numero: 1, secciones: [(1, "Groove")])]
        var v = VigilanteSecciones()
        var reloj = Date(timeIntervalSince1970: 1_000)
        let eventos = tocar(&discos, &v, reloj: &reloj, segundos: 40, config: config(frases: true))
        XCTAssertTrue(eventos.isEmpty)
    }

    func testUnSaltoNoSeAvisaYConservaLaCuadricula() {
        var discos = [DiscoSimulado(numero: 1, secciones: [(1, "Intro"), (11, "Groove"), (43, "Drop")])]
        var v = VigilanteSecciones()
        var reloj = Date(timeIntervalSince1970: 1_000)
        _ = tocar(&discos, &v, reloj: &reloj, segundos: 24, config: config(frases: true))
        // Salto de 16 compases (beat jump), que cae dentro de Drop.
        discos[0].tiempo += 32 + 30
        discos[0].fijar()
        let eventos = tocar(&discos, &v, reloj: &reloj, segundos: 20, config: config(frases: true))
        XCTAssertFalse(eventos.contains { if case .seccion = $0.0 { return true } else { return false } },
                       "El cambio de sección por un salto no se avisa")
        // Las frases siguen la cuadrícula de la sección Groove (11, 19, 27, 35, 43, 51, 59...).
        let frases = eventos.filter { if case .frase = $0.0 { return true } else { return false } }.map(\.1)
        XCTAssertFalse(frases.isEmpty)
        XCTAssertTrue(frases.allSatisfy { ($0 - 11) % 8 == 0 }, "Frases en \(frases)")
    }

    func testEnPausaNoAvisa() {
        var discos = [DiscoSimulado(numero: 1, secciones: [(1, "Intro"), (5, "Drop")])]
        var v = VigilanteSecciones()
        var reloj = Date(timeIntervalSince1970: 1_000)
        _ = tocar(&discos, &v, reloj: &reloj, segundos: 2, config: config(), sonando: false)
        discos[0].tiempo = 9
        discos[0].fijar()
        let eventos = tocar(&discos, &v, reloj: &reloj, segundos: 3, config: config(), sonando: false)
        XCTAssertTrue(eventos.isEmpty)
    }

    func testSoloElDiscoQueMasSeOye() {
        var d1 = DiscoSimulado(numero: 1, secciones: [(1, "Intro"), (6, "Drop")])
        var d2 = DiscoSimulado(numero: 2, secciones: [(1, "Intro"), (6, "Breakdown")])
        d1.disco.nivel = -6
        d2.disco.nivel = -30
        var discos = [d1, d2]
        var v = VigilanteSecciones()
        var reloj = Date(timeIntervalSince1970: 1_000)
        let eventos = tocar(&discos, &v, reloj: &reloj, segundos: 14, config: config(soloPrincipal: true))
        XCTAssertEqual(v.principal, 1)
        XCTAssertEqual(eventos.map(\.0), [.seccion(disco: 1, tipo: "Drop", siguiente: "")])

        // El disco 2 sube y el 1 baja el fader: el principal cambia después de un momento, no al instante.
        discos[1].disco.nivel = -4
        discos[0].disco.fader = 0.1
        _ = tocar(&discos, &v, reloj: &reloj, segundos: 0.5, config: config(soloPrincipal: true))
        XCTAssertEqual(v.principal, 1, "Todavía no cambia")
        _ = tocar(&discos, &v, reloj: &reloj, segundos: 3, config: config(soloPrincipal: true))
        XCTAssertEqual(v.principal, 2)
    }

    func testNivelAudible() {
        var d = EstadoDisco(numero: 1)
        d.nivel = -6
        XCTAssertEqual(VigilanteSecciones.nivelAudible(d), -120, "En pausa no se oye")
        d.sonando = true
        XCTAssertEqual(VigilanteSecciones.nivelAudible(d), -6, accuracy: 0.001)
        d.fader = 0.5
        XCTAssertEqual(VigilanteSecciones.nivelAudible(d), -12.02, accuracy: 0.01)
        d.fader = 0
        XCTAssertEqual(VigilanteSecciones.nivelAudible(d), -120)
    }

    // MARK: - Textos

    func testPronunciacionDeSecciones() {
        XCTAssertEqual(Formato.seccionHablada("Buildup"), "bíldap")
        XCTAssertEqual(Formato.seccionHablada("Build-Up"), "bíldap")
        XCTAssertEqual(Formato.seccionHablada("Breakdown"), "bréikdaun")
        XCTAssertEqual(Formato.seccionHablada("Groove"), "grúv")
        XCTAssertEqual(Formato.seccionHablada("PreDrop"), "Pre Drop", "Lo desconocido se dice tal cual")
        XCTAssertEqual(Formato.avisoSeccion(disco: 1, tipo: "Drop", siguiente: "Groove",
                                            incluirDisco: true, decirSiguiente: true),
                       "Disco 1, drop; después, grúv")
        XCTAssertEqual(Formato.avisoSeccion(disco: 2, tipo: "Outro", siguiente: "Outro",
                                            incluirDisco: false, decirSiguiente: true),
                       "áutro", "Sin repetir la misma sección")
        XCTAssertEqual(Formato.avisoSeccion(disco: 2, tipo: "Trim", siguiente: "",
                                            incluirDisco: false, decirSiguiente: true), "trim")
        XCTAssertEqual(Formato.seccionVisible(tipo: "Drop", siguiente: "Groove"), "Drop. Después: Groove")
        XCTAssertEqual(Formato.seccionVisible(tipo: "", siguiente: "Groove"), "")
    }

    // MARK: - Atajos

    func testTeclasDeAtajos() {
        XCTAssertFalse(AtajosGlobales.teclasPosibles.contains("Q"), "Opción Mayúsculas Comando Q cierra la sesión")
        XCTAssertEqual(AtajosGlobales.teclasPosibles.count, 25)
        XCTAssertEqual(AtajosGlobales.codigo(de: "T"), UInt32(kVK_ANSI_T))
        XCTAssertEqual(AtajosGlobales.codigo(de: "a"), UInt32(kVK_ANSI_A))
        XCTAssertNil(AtajosGlobales.codigo(de: "Ñ"))
        let porOmision = AccionGlobal.allCases.map(\.teclaPorOmision)
        XCTAssertEqual(Set(porOmision).count, porOmision.count, "Sin letras repetidas por omisión")
        XCTAssertTrue(porOmision.allSatisfy(AtajosGlobales.teclasPosibles.contains))
        XCTAssertEqual(ModificadoresAtajo.opcionMayusculasComando.menuAX, 0b0011)
    }

    @MainActor
    func testAjustesNuevosPorOmision() throws {
        let nombre = "pruebas-secciones-\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: nombre))
        defer { d.removePersistentDomain(forName: nombre) }
        d.set(["decirTempos": "Q", "callar": ""], forKey: "atajosTeclas")
        let a = Ajustes(defaults: d, importarFinishSong: false)
        XCTAssertEqual(a.apariencia, .automatica)
        XCTAssertTrue(a.seccionesActivo)
        XCTAssertEqual(a.seccionesModo, .vozYTono)
        XCTAssertEqual(a.seccionesDiscos, .principal)
        XCTAssertFalse(a.frasesActivo)
        XCTAssertEqual(a.frasesCompases, 16)
        XCTAssertEqual(a.atajosModificadores, .opcionMayusculasComando)
        XCTAssertEqual(a.atajosTeclas[.decirTempos], "T", "Una letra no permitida vuelve a la de omisión")
        XCTAssertEqual(a.atajosTeclas[.callar], "", "Sin atajo se respeta")
        a.atajosTeclas[.queSuena] = "J"
        a.apariencia = .oscura
        let otra = Ajustes(defaults: d, importarFinishSong: false)
        XCTAssertEqual(otra.atajosTeclas[.queSuena], "J")
        XCTAssertEqual(otra.apariencia, .oscura)
    }
}
