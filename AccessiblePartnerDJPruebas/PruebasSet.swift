import XCTest
@testable import Accessible_Partner_DJ

/// La lista del set: cuándo se anota una canción, cuándo termina el set, los capítulos y el archivo.
final class PruebasSet: XCTestCase {

    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func disco(_ n: Int, _ titulo: String, artista: String = "Artista",
                       sonando: Bool = true) -> EstadoDisco {
        var d = EstadoDisco(numero: n)
        d.cargada = true
        d.titulo = titulo
        d.artista = artista
        d.duracion = 300
        d.sonando = sonando
        d.bpm = 128
        d.tonalidad = 0
        return d
    }

    /// Avanza el registro de `desde` a `hasta` segundos, de 1 en 1, con los mismos discos.
    @discardableResult
    private func correr(_ r: inout RegistroSet, _ discos: [EstadoDisco], principal: Int?,
                        desde: Int, hasta: Int) -> [RegistroSet.Evento] {
        var eventos: [RegistroSet.Evento] = []
        for s in desde...hasta {
            eventos += r.revisar(discos, principal: principal, ahora: t0.addingTimeInterval(TimeInterval(s)))
        }
        return eventos
    }

    private func canciones(_ e: [RegistroSet.Evento]) -> [CancionSet] {
        e.compactMap { if case .cancion(let c) = $0 { return c } else { return nil } }
    }

    // MARK: - Registro

    func testUnaCancionEntraTras30SegundosConLaHoraEnQueEmpezoAOirse() {
        var r = RegistroSet()
        let a = disco(1, "Uno")
        XCTAssertTrue(correr(&r, [a], principal: 1, desde: 10, hasta: 39).isEmpty, "29 segundos no bastan")
        XCTAssertNil(r.actual)
        let e = correr(&r, [a], principal: 1, desde: 40, hasta: 40)
        XCTAssertEqual(e.count, 2)
        guard case .empezo(let s)? = e.first else { return XCTFail("Primero empieza el set") }
        XCTAssertEqual(s.inicio, t0.addingTimeInterval(10))
        let c = canciones(e)
        XCTAssertEqual(c.map(\.titulo), ["Uno"])
        XCTAssertEqual(c.first?.hora, t0.addingTimeInterval(10))
        XCTAssertEqual(c.first?.disco, 1)
        XCTAssertEqual(c.first?.bpm, 128)
        XCTAssertEqual(r.actual?.canciones.count, 1)
        XCTAssertTrue(correr(&r, [a], principal: 1, desde: 41, hasta: 200).isEmpty, "No se repite")
    }

    func testLaQueSoloSeOyeEnLosAudifonosOUnMomentoNoSeAnota() {
        var r = RegistroSet()
        let a = disco(1, "Uno"), b = disco(2, "Dos")
        correr(&r, [a, b], principal: 1, desde: 0, hasta: 40)
        // El disco 2 suena en los audífonos todo el rato: nunca es el principal.
        correr(&r, [a, b], principal: 1, desde: 41, hasta: 120)
        // Pasa a ser el principal solo 20 segundos y vuelve el 1.
        correr(&r, [a, b], principal: 2, desde: 121, hasta: 140)
        correr(&r, [a, b], principal: 1, desde: 141, hasta: 200)
        XCTAssertEqual(r.actual?.canciones.map(\.titulo), ["Uno"])
    }

    func testUnaPausaReiniciaLaCuenta() {
        var r = RegistroSet()
        let a = disco(1, "Uno"), pausado = disco(1, "Uno", sonando: false)
        correr(&r, [a], principal: 1, desde: 0, hasta: 20)
        correr(&r, [pausado], principal: 1, desde: 21, hasta: 25)
        XCTAssertTrue(correr(&r, [a], principal: 1, desde: 26, hasta: 55).isEmpty)
        XCTAssertEqual(canciones(correr(&r, [a], principal: 1, desde: 56, hasta: 56)).first?.hora,
                       t0.addingTimeInterval(26))
    }

    func testLaMezclaAnotaCadaCancionUnaVezYEnOrden() {
        var r = RegistroSet()
        let a = disco(1, "Uno"), b = disco(2, "Dos"), c = disco(1, "Tres")
        correr(&r, [a, b], principal: 1, desde: 0, hasta: 200)
        correr(&r, [a, b], principal: 2, desde: 201, hasta: 400)
        correr(&r, [c, b], principal: 1, desde: 401, hasta: 600)
        XCTAssertEqual(r.actual?.canciones.map(\.titulo), ["Uno", "Dos", "Tres"])
        XCTAssertEqual(r.actual?.canciones.map(\.disco), [1, 2, 1])
        XCTAssertEqual(r.actual?.canciones.map(\.hora), [0, 201, 401].map { t0.addingTimeInterval($0) })
    }

    func testEnUnaMezclaLargaQueVaYVieneNoSeRepite() {
        var r = RegistroSet()
        let a = disco(1, "Uno"), b = disco(2, "Dos")
        correr(&r, [a, b], principal: 1, desde: 0, hasta: 40)
        correr(&r, [a, b], principal: 2, desde: 41, hasta: 80)
        // El disco 1 vuelve a ser el que más se oye un rato largo: es la misma reproducción.
        correr(&r, [a, b], principal: 1, desde: 81, hasta: 130)
        correr(&r, [a, b], principal: 2, desde: 131, hasta: 300)
        XCTAssertEqual(r.actual?.canciones.map(\.titulo), ["Uno", "Dos"])
        // Se carga otra vez la misma canción en el disco 1 (otra reproducción): sí se anota.
        var vacio = EstadoDisco(numero: 1)
        vacio.sonando = false
        correr(&r, [vacio, b], principal: 2, desde: 301, hasta: 302)
        correr(&r, [a, b], principal: 1, desde: 303, hasta: 340)
        XCTAssertEqual(r.actual?.canciones.map(\.titulo), ["Uno", "Dos", "Uno"])
    }

    func testLaMismaCancionEnLosDosDiscosNoSeRepite() {
        var r = RegistroSet()
        let a1 = disco(1, "Uno"), a2 = disco(2, "Uno")
        correr(&r, [a1, a2], principal: 1, desde: 0, hasta: 40)
        correr(&r, [a1, a2], principal: 2, desde: 41, hasta: 100)
        XCTAssertEqual(r.actual?.canciones.count, 1)
    }

    func testElNombreQueLlegaDespuesCompletaLaMismaCancion() {
        var r = RegistroSet()
        let sinNombre = disco(1, "", artista: "")
        correr(&r, [sinNombre], principal: 1, desde: 0, hasta: 40)
        XCTAssertEqual(r.actual?.canciones.first?.titulo, "")
        let e = correr(&r, [disco(1, "Uno")], principal: 1, desde: 41, hasta: 41)
        guard case .completo(let c)? = e.first else { return XCTFail("Se completa: \(e)") }
        XCTAssertEqual(c.titulo, "Uno")
        XCTAssertTrue(correr(&r, [disco(1, "Uno")], principal: 1, desde: 42, hasta: 200).isEmpty)
        XCTAssertEqual(r.actual?.canciones.map(\.titulo), ["Uno"])
        XCTAssertEqual(r.actual?.canciones.first?.hora, t0)
    }

    func testValoresAbsurdosNoCierranLaApp() {
        var d = disco(1, "Uno")
        d.duracion = .infinity
        XCTAssertTrue(d.identidadCancion.hasSuffix("|0"))
        XCTAssertNil(ValorOSC.texto("inf").numero)
        XCTAssertNil(ValorOSC.texto("nan").numero)
        XCTAssertEqual(ValorOSC.texto("12.5").numero, 12.5)
        XCTAssertEqual(VigilanteEfectos.textoLoop(1e-300), "loop activado")
        XCTAssertEqual(VigilanteEfectos.textoLoop(1e300), "loop activado")
        var r = RegistroSet()
        correr(&r, [d], principal: 1, desde: 0, hasta: 40)
        XCTAssertEqual(r.actual?.canciones.count, 1)
    }

    func testCincoMinutosSinMusicaTerminanElSet() {
        var r = RegistroSet()
        let a = disco(1, "Uno"), pausado = disco(1, "Uno", sonando: false)
        correr(&r, [a], principal: 1, desde: 0, hasta: 100)
        XCTAssertTrue(correr(&r, [pausado], principal: 1, desde: 101, hasta: 399).isEmpty)
        let e = correr(&r, [pausado], principal: nil, desde: 400, hasta: 400)
        guard case .termino(let s)? = e.first else { return XCTFail("El set termina a los 5 minutos") }
        XCTAssertEqual(s.fin, t0.addingTimeInterval(100), "Termina cuando dejó de sonar")
        XCTAssertNil(r.actual)
        XCTAssertEqual(r.mostrado, s)
        XCTAssertTrue(correr(&r, [pausado], principal: nil, desde: 401, hasta: 1000).isEmpty, "Sin set no hay más avisos")
    }

    func testAlTerminarAManoLaMismaCancionNoEmpiezaOtroSet() {
        var r = RegistroSet()
        let a = disco(1, "Uno"), b = disco(2, "Dos")
        correr(&r, [a], principal: 1, desde: 0, hasta: 40)
        let s = r.terminar(en: t0.addingTimeInterval(50))
        XCTAssertEqual(s?.fin, t0.addingTimeInterval(50))
        XCTAssertNil(r.terminar(en: t0.addingTimeInterval(51)), "Ya no hay set en curso")
        XCTAssertTrue(correr(&r, [a], principal: 1, desde: 51, hasta: 200).isEmpty)
        let e = correr(&r, [a, b], principal: 2, desde: 201, hasta: 231)
        XCTAssertEqual(e.count, 2, "Otra canción empieza un set nuevo")
        XCTAssertEqual(r.actual?.inicio, t0.addingTimeInterval(201))
        XCTAssertEqual(r.actual?.canciones.map(\.titulo), ["Dos"])
    }

    func testElDesfaseSeLimitaYSirveTambienParaElUltimoSet() {
        var r = RegistroSet()
        XCTAssertNil(r.fijarDesfase(5), "Sin set no hay desfase")
        correr(&r, [disco(1, "Uno")], principal: 1, desde: 0, hasta: 40)
        XCTAssertEqual(r.fijarDesfase(99_999)?.desfase, TextoSet.desfaseMaximo)
        r.fijarArchivo("Set.txt")
        r.terminar(en: t0.addingTimeInterval(60))
        XCTAssertEqual(r.fijarDesfase(-12)?.desfase, -12)
        XCTAssertEqual(r.mostrado?.desfase, -12)
        XCTAssertEqual(r.mostrado?.archivo, "Set.txt")
    }

    // MARK: - Textos

    private func set(_ segundos: [Int], desfase: Int = 0) -> SetDJ {
        var s = SetDJ(inicio: t0)
        s.desfase = desfase
        s.canciones = segundos.enumerated().map { i, seg in
            CancionSet(hora: t0.addingTimeInterval(TimeInterval(seg)), disco: 1 + i % 2,
                       titulo: "Tema \(i + 1)", artista: "DJ \(i + 1)", bpm: 124.5, tonalidad: 1)
        }
        return s
    }

    func testCapitulosParaYouTube() {
        XCTAssertEqual(TextoSet.capitulos(set([0, 245, 250, 600])),
                       ["00:00 DJ 1 - Tema 1", "04:05 DJ 2 - Tema 2", "04:15 DJ 3 - Tema 3", "10:00 DJ 4 - Tema 4"],
                       "Al menos 10 segundos entre capítulos")
        XCTAssertEqual(TextoSet.segundosCapitulos(set([0, 100, 200], desfase: 15)), [0, 115, 215],
                       "El primero siempre en 00:00")
        XCTAssertEqual(TextoSet.segundosCapitulos(set([0, 100, 200], desfase: -95)), [0, 10, 105])
        XCTAssertEqual(TextoSet.capitulos(set([0, 3_725])), ["0:00:00 DJ 1 - Tema 1", "1:02:05 DJ 2 - Tema 2"])
        XCTAssertEqual(TextoSet.textoYouTube(set([0, 60])), "00:00 DJ 1 - Tema 1\n01:00 DJ 2 - Tema 2")
        XCTAssertEqual(TextoSet.capitulos(SetDJ(inicio: t0)), [])
    }

    func testNombreDeLaCancion() {
        func c(_ t: String, _ a: String) -> CancionSet {
            CancionSet(hora: t0, disco: 1, titulo: t, artista: a, bpm: 0, tonalidad: nil)
        }
        XCTAssertEqual(TextoSet.nombre(c("Tema", "Artista")), "Artista - Tema")
        XCTAssertEqual(TextoSet.nombre(c(" Tema\n", "")), "Tema")
        XCTAssertEqual(TextoSet.nombre(c("", "Artista")), "Artista")
        XCTAssertEqual(TextoSet.nombre(c("  ", "")), "Canción sin título")
        XCTAssertEqual(TextoSet.nombre(c("Uno\nDos", "A")), "A - Uno Dos")
    }

    func testNombreDelArchivoYTextoCompleto() throws {
        var comp = DateComponents()
        (comp.year, comp.month, comp.day, comp.hour, comp.minute) = (2026, 12, 3, 21, 30)
        let inicio = try XCTUnwrap(Calendar.current.date(from: comp))
        var s = SetDJ(inicio: inicio)
        XCTAssertEqual(TextoSet.nombreArchivo(s), "Set 3 de diciembre de 2026, 21.30.txt")
        s.canciones = [CancionSet(hora: inicio.addingTimeInterval(5), disco: 2, titulo: "Tema", artista: "DJ",
                                  bpm: 128, tonalidad: 0)]
        s.desfase = 15
        let texto = TextoSet.archivo(s)
        XCTAssertTrue(texto.hasPrefix("Set del 3 de diciembre de 2026, de 21:30 en curso, 1 canción.\n"), texto)
        XCTAssertTrue(texto.contains("Desfase del video: 15 segundos."))
        XCTAssertTrue(texto.contains("Capítulos para YouTube:\n00:00 DJ - Tema\n"))
        XCTAssertTrue(texto.contains("(YouTube necesita al menos 3 capítulos para mostrarlos.)"))
        XCTAssertTrue(texto.contains("Detalle con la hora de cada canción:\n21:30:05, Disco 2, DJ - Tema, 128 BPM, 8 B\n"), texto)
        s.fin = inicio.addingTimeInterval(3_600 + 12 * 60)
        XCTAssertTrue(TextoSet.archivo(s).hasPrefix("Set del 3 de diciembre de 2026, de 21:30 a 22:42, 1 canción."))
        XCTAssertTrue(TextoSet.detalle(set([0]).canciones[0]).hasSuffix(", Disco 1, DJ 1 - Tema 1, 124,5 BPM, 8 A"))
        XCTAssertEqual(TextoSet.desfaseHablado(0), "sin desfase")
        XCTAssertEqual(TextoSet.desfaseHablado(-65), "menos 1 minuto 5 segundos")
    }

    // MARK: - Archivo

    func testGuardaEnLaCarpetaYNoPisaOtroArchivo() throws {
        let carpeta = FileManager.default.temporaryDirectory
            .appendingPathComponent("pruebas-sets-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let g = GuardadoSets(carpeta: carpeta)
        XCTAssertEqual(g.nombreLibre("Set.txt", ocupados: []), "Set.txt")
        var s = set([0, 60, 120])
        s.archivo = "Set.txt"
        XCTAssertNil(g.guardarYa(s), "Crea la carpeta y escribe")
        let leido = try String(contentsOf: carpeta.appendingPathComponent("Set.txt"), encoding: .utf8)
        XCTAssertEqual(leido, TextoSet.archivo(s))
        XCTAssertEqual(g.nombreLibre("Set.txt", ocupados: []), "Set (2).txt")
        XCTAssertEqual(g.nombreLibre("Set.txt", ocupados: ["Set (2).txt"]), "Set (3).txt")
        XCTAssertEqual(g.nombreLibre("Otro.txt", ocupados: ["Otro.txt"]), "Otro (2).txt")

        // Se vuelve a escribir con cada cambio: la última escritura gana.
        let listo = expectation(description: "guardado")
        s.desfase = 30
        g.guardar(s) { error in
            XCTAssertNil(error)
            listo.fulfill()
        }
        wait(for: [listo], timeout: 5)
        XCTAssertTrue(try String(contentsOf: carpeta.appendingPathComponent("Set.txt"), encoding: .utf8)
            .contains("Desfase del video: 30 segundos."))

        s.archivo = ""
        XCTAssertNotNil(g.guardarYa(s))
        s.archivo = "../fuera.txt"
        XCTAssertNotNil(g.guardarYa(s), "No escribe fuera de la carpeta")
    }

    func testLaCarpetaPorOmisionEstaEnMusica() {
        let c = GuardadoSets.carpetaPorOmision()
        XCTAssertEqual(c.lastPathComponent, "Registros AP-DJ")
        XCTAssertEqual(c.deletingLastPathComponent().lastPathComponent, "Music")
    }

    @MainActor
    func testElRegistroDelSetVieneActivado() throws {
        let nombre = "pruebas-set-\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: nombre))
        defer { d.removePersistentDomain(forName: nombre) }
        XCTAssertTrue(Ajustes(defaults: d, importarFinishSong: false).registroSetActivo)
        XCTAssertEqual(AccionGlobal.terminarSet.teclaPorOmision, "G")
        XCTAssertEqual(Seccion.allCases.firstIndex(of: .set), 7, "Comando + 8")
    }
}
