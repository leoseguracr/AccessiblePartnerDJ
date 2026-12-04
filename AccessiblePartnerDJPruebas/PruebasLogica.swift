import XCTest
import AVFoundation
@testable import Accessible_Partner_DJ

// MARK: - Ayudas para armar paquetes OSC

enum Paquete {
    static func cadena(_ s: String) -> Data {
        var d = Data(s.utf8)
        d.append(0)
        while d.count % 4 != 0 { d.append(0) }
        return d
    }

    static func entero(_ v: Int32) -> Data {
        withUnsafeBytes(of: v.bigEndian) { Data($0) }
    }

    static func flotante(_ v: Float) -> Data {
        withUnsafeBytes(of: v.bitPattern.bigEndian) { Data($0) }
    }

    static func mensaje(_ direccion: String, _ f: Float) -> Data {
        cadena(direccion) + cadena(",f") + flotante(f)
    }

    static func mensaje(_ direccion: String, texto: String) -> Data {
        cadena(direccion) + cadena(",s") + cadena(texto)
    }

    static func bundle(_ elementos: [Data]) -> Data {
        var d = cadena("#bundle") + Data(count: 8)
        for e in elementos {
            d += entero(Int32(e.count)) + e
        }
        return d
    }
}

// MARK: - Lector OSC

final class PruebasLectorOSC: XCTestCase {

    func testMensajeFlotante() {
        let m = LectorOSC.leer(Paquete.mensaje("/djay/turntable1/playback/bpm", 124.5))
        XCTAssertEqual(m.count, 1)
        XCTAssertEqual(m.first?.direccion, "/djay/turntable1/playback/bpm")
        XCTAssertEqual(m.first?.primero?.numero ?? 0, 124.5, accuracy: 0.0001)
    }

    func testBundleConVariosMensajes() {
        let paquete = Paquete.bundle([
            Paquete.mensaje("/djay/turntable1/playback/time", 12),
            Paquete.mensaje("/djay/turntable2/playback/time", 30),
            Paquete.mensaje("/djay/turntable1/song/title", texto: "Canción")
        ])
        let m = LectorOSC.leer(paquete)
        XCTAssertEqual(m.map(\.direccion), [
            "/djay/turntable1/playback/time",
            "/djay/turntable2/playback/time",
            "/djay/turntable1/song/title"
        ])
        XCTAssertEqual(m.last?.primero?.texto, "Canción")
    }

    func testTiposVarios() {
        let d = Paquete.cadena("/x") + Paquete.cadena(",iTFs") + Paquete.entero(7) + Paquete.cadena("hola")
        let m = LectorOSC.leer(d)
        XCTAssertEqual(m.first?.argumentos, [.entero(7), .booleano(true), .booleano(false), .texto("hola")])
    }

    func testPaquetesDanadosNoRompen() {
        XCTAssertTrue(LectorOSC.leer(Data()).isEmpty)
        XCTAssertTrue(LectorOSC.leer(Data([0x2F, 0x61])).isEmpty)        // "/a" sin terminar
        XCTAssertTrue(LectorOSC.leer(Data(repeating: 0xFF, count: 64)).isEmpty)
        // Mensaje cortado a la mitad del valor.
        let cortado = Paquete.mensaje("/djay/turntable1/playback/bpm", 120).dropLast(2)
        XCTAssertTrue(LectorOSC.leer(Data(cortado)).isEmpty)
        // Bundle con un tamaño falso enorme.
        var falso = Paquete.cadena("#bundle") + Data(count: 8)
        falso += Paquete.entero(1_000_000) + Data(count: 8)
        XCTAssertTrue(LectorOSC.leer(falso).isEmpty)
        // Basura aleatoria: solo no debe colgarse ni cerrarse.
        var generador = SystemRandomNumberGenerator()
        for _ in 0..<2_000 {
            let largo = Int.random(in: 0..<96, using: &generador)
            var bytes = (0..<largo).map { _ in UInt8.random(in: 0...255, using: &generador) }
            if !bytes.isEmpty { bytes[0] = Bool.random() ? 0x2F : 0x23 }
            _ = LectorOSC.leer(Data(bytes))
        }
    }

    func testTextosDjayConSecuencias() {
        XCTAssertEqual(TextoDjay.decodificar("Canci\\303\\263n"), "Canción")   // UTF-8 en octal
        XCTAssertEqual(TextoDjay.decodificar("Canci\\195\\179n"), "Canción")   // UTF-8 en decimal
        XCTAssertEqual(TextoDjay.decodificar("Sin escapes"), "Sin escapes")
        XCTAssertEqual(TextoDjay.decodificar("barra \\ suelta"), "barra \\ suelta")
        XCTAssertEqual(TextoDjay.decodificar("final\\12"), "final\\12")
    }
}

// MARK: - Decodificador de djay

final class PruebasDecodificador: XCTestCase {

    private func discos() -> [EstadoDisco] { (1...4).map { EstadoDisco(numero: $0) } }

    func testCancionYReproduccion() {
        var d = discos()
        DecodificadorDjay.aplicar(direccion: "/djay/turntable2/song/loaded", valor: .decimal(1), a: &d)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable2/song/duration", valor: .decimal(200), a: &d)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable2/song/bpm", valor: .decimal(120), a: &d)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable2/playback/bpm", valor: .decimal(123), a: &d)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable2/playback/time", valor: .decimal(150), a: &d)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable2/playback/playing", valor: .decimal(1), a: &d)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable2/song/title", valor: .texto("Tema"), a: &d)
        DecodificadorDjay.aplicar(direccion: "/djay/mixer/turntable2/lineFader", valor: .decimal(0.5), a: &d)

        let disco = d[1]
        XCTAssertTrue(disco.cargada)
        XCTAssertTrue(disco.sonando)
        XCTAssertEqual(disco.restante ?? -1, 50, accuracy: 0.001)
        XCTAssertEqual(disco.pitchPorcentaje ?? 0, 2.5, accuracy: 0.001)
        XCTAssertEqual(disco.titulo, "Tema")
        XCTAssertEqual(disco.fader, 0.5, accuracy: 0.001)
        XCTAssertFalse(d[0].tieneCancion)
    }

    func testDescargarVaciaElDisco() {
        var d = discos()
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/song/loaded", valor: .decimal(1), a: &d)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/song/title", valor: .texto("Tema"), a: &d)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/song/loaded", valor: .decimal(0), a: &d)
        XCTAssertEqual(d[0].titulo, "")
        XCTAssertFalse(d[0].tieneCancion)
    }

    func testDireccionesAjenasSeIgnoran() {
        var d = discos()
        XCTAssertNil(DecodificadorDjay.aplicar(direccion: "/otra/cosa", valor: .decimal(1), a: &d))
        XCTAssertNil(DecodificadorDjay.aplicar(direccion: "/djay/turntable9/playback/bpm", valor: .decimal(1), a: &d))
        XCTAssertNil(DecodificadorDjay.aplicar(direccion: "/djay", valor: .decimal(1), a: &d))
        XCTAssertEqual(d, discos())
    }

    func testTonalidades() {
        XCTAssertEqual(Tonalidad.nombre(0), "Do mayor")
        XCTAssertEqual(Tonalidad.nombre(1), "La menor")
        XCTAssertEqual(Tonalidad.nombre(2), "Re bemol mayor")
        XCTAssertEqual(Tonalidad.nombre(3), "Si bemol menor")
        XCTAssertEqual(Tonalidad.nombre(4), "Re mayor")
        XCTAssertNil(Tonalidad.nombre(24))
        XCTAssertNil(Tonalidad.nombre(nil))
    }
}

// MARK: - Fin de pista

final class PruebasFinPista: XCTestCase {

    private func disco(restante: Double, sonando: Bool = true, titulo: String = "A") -> EstadoDisco {
        var d = EstadoDisco(numero: 1)
        d.cargada = true
        d.titulo = titulo
        d.duracion = 300
        d.tiempo = 300 - restante
        d.sonando = sonando
        return d
    }

    func testAvisaUnaSolaVezAlCruzarElUmbral() {
        var v = VigilanteFinPista()
        let c = VigilanteFinPista.Configuracion()
        XCTAssertTrue(v.revisar([disco(restante: 31)], configuracion: c).isEmpty)
        XCTAssertEqual(v.revisar([disco(restante: 30)], configuracion: c), [.init(disco: 1, segundos: 30)])
        XCTAssertTrue(v.revisar([disco(restante: 29.5)], configuracion: c).isEmpty)
        XCTAssertTrue(v.revisar([disco(restante: 20)], configuracion: c).isEmpty)
    }

    func testNoAvisaEnPausa() {
        var v = VigilanteFinPista()
        let c = VigilanteFinPista.Configuracion()
        _ = v.revisar([disco(restante: 40, sonando: false)], configuracion: c)
        XCTAssertTrue(v.revisar([disco(restante: 25, sonando: false)], configuracion: c).isEmpty)
    }

    func testSegundoAviso() {
        var v = VigilanteFinPista()
        var c = VigilanteFinPista.Configuracion()
        c.segundoAvisoActivo = true
        c.segundoAviso = 10
        _ = v.revisar([disco(restante: 31)], configuracion: c)
        XCTAssertEqual(v.revisar([disco(restante: 30)], configuracion: c).count, 1)
        XCTAssertTrue(v.revisar([disco(restante: 11)], configuracion: c).isEmpty)
        XCTAssertEqual(v.revisar([disco(restante: 10)], configuracion: c), [.init(disco: 1, segundos: 10)])
        XCTAssertTrue(v.revisar([disco(restante: 5)], configuracion: c).isEmpty)
    }

    func testSeRearmaAlVolverAtrasOCambiarDeCancion() {
        var v = VigilanteFinPista()
        let c = VigilanteFinPista.Configuracion()
        _ = v.revisar([disco(restante: 31)], configuracion: c)
        XCTAssertEqual(v.revisar([disco(restante: 30)], configuracion: c).count, 1)
        // Vuelve atrás: no avisa en el salto, pero sí al volver a cruzar.
        XCTAssertTrue(v.revisar([disco(restante: 120)], configuracion: c).isEmpty)
        _ = v.revisar([disco(restante: 31)], configuracion: c)
        XCTAssertEqual(v.revisar([disco(restante: 30)], configuracion: c).count, 1)
        // Canción nueva cargada ya cerca del final y sonando: avisa.
        _ = v.revisar([disco(restante: 28, titulo: "B")], configuracion: c)
        XCTAssertEqual(v.revisar([disco(restante: 27, titulo: "B")], configuracion: c).count, 1)
    }

    func testElArtistaQueLlegaDespuesNoRepiteElAviso() {
        var v = VigilanteFinPista()
        let c = VigilanteFinPista.Configuracion()
        _ = v.revisar([disco(restante: 31)], configuracion: c)
        XCTAssertEqual(v.revisar([disco(restante: 30)], configuracion: c).count, 1)
        var conArtista = disco(restante: 29)
        conArtista.artista = "Artista"
        XCTAssertTrue(v.revisar([conArtista], configuracion: c).isEmpty)
        conArtista.tiempo += 1
        XCTAssertTrue(v.revisar([conArtista], configuracion: c).isEmpty)
    }

    func testDiscoNoVigilado() {
        var v = VigilanteFinPista()
        var c = VigilanteFinPista.Configuracion()
        c.discos = [2]
        _ = v.revisar([disco(restante: 31)], configuracion: c)
        XCTAssertTrue(v.revisar([disco(restante: 30)], configuracion: c).isEmpty)
    }
}

// MARK: - Tempo

final class PruebasTempo: XCTestCase {

    private func disco(_ bpm: Double, titulo: String = "A") -> EstadoDisco {
        var d = EstadoDisco(numero: 2)
        d.cargada = true
        d.titulo = titulo
        d.duracion = 300
        d.bpmCancion = 120
        d.bpm = bpm
        return d
    }

    func testAvisaAlSoltarElPitch() {
        var v = VigilanteTempo()
        let c = VigilanteTempo.Configuracion()
        let t0 = Date(timeIntervalSince1970: 1_000)
        XCTAssertTrue(v.revisar([disco(120)], ahora: t0, configuracion: c).isEmpty)       // al cargar: no
        XCTAssertTrue(v.revisar([disco(121)], ahora: t0 + 0.1, configuracion: c).isEmpty) // moviendo
        XCTAssertTrue(v.revisar([disco(122)], ahora: t0 + 0.3, configuracion: c).isEmpty) // moviendo
        XCTAssertTrue(v.revisar([disco(122)], ahora: t0 + 0.9, configuracion: c).isEmpty) // aún esperando
        XCTAssertEqual(v.revisar([disco(122)], ahora: t0 + 1.2, configuracion: c), [.init(disco: 2, bpm: 122)])
        XCTAssertTrue(v.revisar([disco(122)], ahora: t0 + 3, configuracion: c).isEmpty)   // una sola vez
    }

    func testEmpujarElPlatoYVolverNoAvisa() {
        var v = VigilanteTempo()
        let c = VigilanteTempo.Configuracion()
        let t0 = Date(timeIntervalSince1970: 1_000)
        _ = v.revisar([disco(120)], ahora: t0, configuracion: c)
        _ = v.revisar([disco(123)], ahora: t0 + 0.1, configuracion: c)
        _ = v.revisar([disco(120)], ahora: t0 + 0.3, configuracion: c)
        XCTAssertTrue(v.revisar([disco(120)], ahora: t0 + 2, configuracion: c).isEmpty)
    }

    func testCambioDeCancionNoAvisa() {
        var v = VigilanteTempo()
        let c = VigilanteTempo.Configuracion()
        let t0 = Date(timeIntervalSince1970: 1_000)
        _ = v.revisar([disco(120)], ahora: t0, configuracion: c)
        _ = v.revisar([disco(128, titulo: "B")], ahora: t0 + 0.1, configuracion: c)
        XCTAssertTrue(v.revisar([disco(128, titulo: "B")], ahora: t0 + 2, configuracion: c).isEmpty)
    }

    func testElArtistaQueLlegaDespuesNoBorraElCambio() {
        // La app completa el artista leyendo la pantalla de djay justo mientras se mueve el pitch.
        var v = VigilanteTempo()
        let c = VigilanteTempo.Configuracion()
        let t0 = Date(timeIntervalSince1970: 1_000)
        _ = v.revisar([disco(120)], ahora: t0, configuracion: c)
        _ = v.revisar([disco(122.4)], ahora: t0 + 0.2, configuracion: c)
        var completo = disco(122.4)
        completo.artista = "Artista"
        XCTAssertTrue(v.revisar([completo], ahora: t0 + 0.5, configuracion: c).isEmpty)
        XCTAssertEqual(v.revisar([completo], ahora: t0 + 1.2, configuracion: c), [.init(disco: 2, bpm: 122.4)])
    }

    func testMismaCancionConDatosCompletados() {
        var d = disco(120)
        let soloTitulo = d.identidadCancion
        d.artista = "Artista"
        XCTAssertTrue(d.esLaMismaCancion(que: soloTitulo))
        XCTAssertTrue(d.esLaMismaCancion(que: d.identidadCancion))
        // Otro artista, otro título o un disco que estaba vacío: canción nueva.
        var otro = d
        otro.artista = "Otro"
        XCTAssertFalse(otro.esLaMismaCancion(que: d.identidadCancion))
        otro = d
        otro.titulo = "B"
        XCTAssertFalse(otro.esLaMismaCancion(que: d.identidadCancion))
        XCTAssertFalse(d.esLaMismaCancion(que: EstadoDisco(numero: 2).identidadCancion))
        XCTAssertFalse(d.esLaMismaCancion(que: ""))
    }

    func testDesactivadoNoAvisa() {
        var v = VigilanteTempo()
        var c = VigilanteTempo.Configuracion()
        c.activo = false
        let t0 = Date(timeIntervalSince1970: 1_000)
        _ = v.revisar([disco(120)], ahora: t0, configuracion: c)
        _ = v.revisar([disco(124)], ahora: t0 + 0.1, configuracion: c)
        XCTAssertTrue(v.revisar([disco(124)], ahora: t0 + 2, configuracion: c).isEmpty)
    }
}

// MARK: - Textos

final class PruebasFormato: XCTestCase {

    private var esEspanol: Bool { Locale.current.decimalSeparator == "," }

    func testPitchHablado() {
        XCTAssertEqual(Formato.pitchHablado(0.01), "pitch en cero")
        XCTAssertTrue(Formato.pitchHablado(2.1).hasPrefix("más 2"))
        XCTAssertTrue(Formato.pitchHablado(-0.8).hasPrefix("menos 0"))
        XCTAssertTrue(Formato.pitchHablado(2.1).hasSuffix("por ciento"))
    }

    func testTiempoHablado() {
        XCTAssertEqual(Formato.tiempoHablado(192), "3 minutos 12 segundos")
        XCTAssertEqual(Formato.tiempoHablado(60), "1 minuto")
        XCTAssertEqual(Formato.tiempoHablado(1), "1 segundo")
        XCTAssertEqual(Formato.tiempoHablado(0), "0 segundos")
        XCTAssertEqual(Formato.tiempoCorto(192.9), "3:12")
    }

    func testPlantillaFinPista() {
        XCTAssertEqual(Formato.avisoFinPista(plantilla: "%@, quedan %d segundos", disco: 2, segundos: 30),
                       "Disco 2, quedan 30 segundos")
        XCTAssertEqual(Formato.avisoFinPista(plantilla: "Ojo", disco: 1, segundos: 10), "Disco 1, quedan 10 segundos")
        XCTAssertEqual(Formato.avisoFinPista(plantilla: Formato.plantillaFinPista, disco: 3, segundos: 20),
                       "Disco 3, quedan 20 segundos")
        XCTAssertEqual(Formato.avisoFinPista(plantilla: "Quedan [Segundos] en el [DISCO]", disco: 4, segundos: 15),
                       "Quedan 15 en el Disco 4")
        XCTAssertEqual(Formato.plantillaLegible("%@, quedan %d segundos"), Formato.plantillaFinPista)
        XCTAssertEqual(Formato.velocidadHablada(Double(AVSpeechUtteranceDefaultSpeechRate)), "Normal")
        XCTAssertEqual(Formato.avisoFinPista(plantilla: "", disco: 1, segundos: 10), "Disco 1, quedan 10 segundos")
    }

    func testAvisoTempoConComparacion() {
        var d2 = EstadoDisco(numero: 2)
        d2.cargada = true; d2.bpmCancion = 120; d2.bpm = 123
        var d1 = EstadoDisco(numero: 1)
        d1.cargada = true; d1.sonando = true; d1.bpm = 122.6
        let texto = Formato.avisoTempo(disco: d2, referencia: d1, opciones: .init())
        XCTAssertTrue(texto.hasPrefix("Disco 2, 123"))
        XCTAssertTrue(texto.contains("BPM"))
        XCTAssertTrue(texto.contains("más 2"))
        XCTAssertTrue(texto.contains("más rápido que Disco 1"))
        if esEspanol { XCTAssertTrue(texto.contains("123,0 BPM")) }
    }

    func testReferenciaEligeElFaderMasAlto() {
        var a = EstadoDisco(numero: 1); a.cargada = true; a.sonando = true; a.bpm = 120; a.fader = 0.3
        var b = EstadoDisco(numero: 3); b.cargada = true; b.sonando = true; b.bpm = 121; b.fader = 0.9
        var c = EstadoDisco(numero: 4); c.cargada = true; c.sonando = false; c.bpm = 122; c.fader = 1
        XCTAssertEqual(Formato.referencia(para: 2, en: [a, b, c])?.numero, 3)
        XCTAssertNil(Formato.referencia(para: 1, en: [a]))
    }
}

// MARK: - Ajustes

@MainActor
final class PruebasAjustes: XCTestCase {

    func testValoresPorOmisionYLimites() throws {
        let nombre = "pruebas.ajustes.\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: nombre))
        defer { d.removePersistentDomain(forName: nombre) }
        d.set(99_999, forKey: "thresholdSeconds")   // fuera de rango
        d.set(3, forKey: "tempoDecimales")          // fuera de rango
        let a = Ajustes(defaults: d, importarFinishSong: false)
        XCTAssertEqual(a.segundosAviso, 30)
        XCTAssertEqual(a.tempoDecimales, 1)
        XCTAssertEqual(a.puertoOSC, 10000)
        XCTAssertEqual(a.discos, [1, 2, 3, 4])
        a.segundosAviso = 45
        XCTAssertEqual(d.integer(forKey: "thresholdSeconds"), 45)
    }
}

// MARK: - Arranque

final class PruebasBasicas: XCTestCase {
    func testLaAppSabeQueEstaEnPruebas() {
        XCTAssertTrue(Entorno.enPruebas)
    }

    // MARK: - Canciones ya cargadas al abrir la app

    func testTonalidadDesdeTexto() {
        XCTAssertEqual(Tonalidad.nombre(Tonalidad.desdeTexto("5 A")), "Do menor")
        XCTAssertEqual(Tonalidad.nombre(Tonalidad.desdeTexto("8 A")), "La menor")
        XCTAssertEqual(Tonalidad.nombre(Tonalidad.desdeTexto("8B")), "Do mayor")
        XCTAssertEqual(Tonalidad.nombre(Tonalidad.desdeTexto("12B")), "Mi mayor")
        XCTAssertEqual(Tonalidad.nombre(Tonalidad.desdeTexto("1m")), "La menor")
        XCTAssertEqual(Tonalidad.nombre(Tonalidad.desdeTexto("1d")), "Do mayor")
        XCTAssertEqual(Tonalidad.nombre(Tonalidad.desdeTexto("Cm")), "Do menor")
        XCTAssertEqual(Tonalidad.nombre(Tonalidad.desdeTexto("F#m")), "Fa sostenido menor")
        XCTAssertEqual(Tonalidad.nombre(Tonalidad.desdeTexto("Eb")), "Mi bemol mayor")
        XCTAssertNil(Tonalidad.desdeTexto(""))
        XCTAssertNil(Tonalidad.desdeTexto("13A"))
        XCTAssertNil(Tonalidad.desdeTexto("Hola"))
    }

    func testLecturaDatosDjay() {
        typealias E = LecturaDatosDjay.Elemento
        let elementos: [E] = [
            E(rol: "AXStaticText", partes: ["Título, Disco 1", "Montenegro (Original Mix)"]),
            E(rol: "AXStaticText", partes: ["Artista, Disco 1", "David Guetta"]),
            E(rol: "AXStaticText", partes: ["Duración, Disco 1", "06:02"]),
            E(rol: "AXButton", partes: ["Duración, Disco 1", "-05:12", "Alterna entre el tiempo transcurrido y el restante"]),
            E(rol: "AXButton", partes: ["Tonalidad, Disco 1", "5 A", "Alterna entre las notaciones de tonalidad"]),
            E(rol: "AXButton", partes: ["130.0, Disco 1", "0%", "Mostrar opciones"]),
            E(rol: "AXPopUpButton", partes: [" 0.0%, Disco 1", "0%", "Mostrar opciones"]),
            E(rol: "AXStaticText", partes: ["Título, Disco 2", "Deception"]),
            E(rol: "AXStaticText", partes: ["Duración, Disco 2", "07:15"]),
            E(rol: "AXSlider", partes: ["Tempo, Disco 2", "-10.3%"]),
            E(rol: "AXButton", partes: ["130.0, Disco 2", "-10.3%", "Mostrar opciones"]),
            E(rol: "AXStaticText", partes: ["Título, Disco 3"]),
            E(rol: "AXButton", partes: ["Sección actual, Disco 3", "Alterna entre el tiempo transcurrido y el restante"])
        ]
        let datos = LecturaDatosDjay.analizar(elementos)
        XCTAssertEqual(Set(datos.keys), [1, 2], "El disco 3 está vacío")
        XCTAssertEqual(datos[1]?.titulo, "Montenegro (Original Mix)")
        XCTAssertEqual(datos[1]?.artista, "David Guetta")
        XCTAssertEqual(datos[1]?.duracion, 362)
        XCTAssertEqual(datos[1]?.bpm, 130)
        XCTAssertEqual(datos[1]?.pitch, 0)
        XCTAssertEqual(Tonalidad.nombre(datos[1]?.tonalidad), "Do menor")
        XCTAssertEqual(datos[2]?.duracion, 435)
        XCTAssertEqual(datos[2]?.pitch ?? 0, -10.3, accuracy: 0.001)

        var d = EstadoDisco(numero: 2)
        d.tiempo = 5
        datos[2]?.completar(&d)
        XCTAssertTrue(d.tieneCancion)
        XCTAssertEqual(d.titulo, "Deception")
        XCTAssertEqual(d.restante ?? 0, 430, accuracy: 0.001)
        XCTAssertEqual(d.pitchPorcentaje ?? 0, -10.3, accuracy: 0.01)
    }

    func testCompletarNoPisaLoQueLlegoPorOSC() {
        var d = EstadoDisco(numero: 1)
        d.titulo = "Por OSC"
        d.duracion = 200
        d.bpm = 128
        let datos = DatosCancion(titulo: "De la pantalla", duracion: 300, bpm: 130, pitch: 0, tonalidad: 1)
        datos.completar(&d)
        XCTAssertEqual(d.titulo, "Por OSC")
        XCTAssertEqual(d.duracion, 200)
        XCTAssertEqual(d.bpm, 128)
    }

    func testDetectorReproduccion() {
        var detector = DetectorReproduccion()
        var discos = [EstadoDisco(numero: 1), EstadoDisco(numero: 2)]
        var reloj = Date(timeIntervalSince1970: 1_000)
        discos[0].tiempo = 10
        discos[1].tiempo = 3
        detector.actualizar(&discos, ahora: reloj)
        XCTAssertFalse(discos[0].sonando, "Sin una segunda lectura no se sabe")
        for _ in 0..<10 {
            reloj += 0.033
            discos[0].tiempo += 0.033
            detector.actualizar(&discos, ahora: reloj)
        }
        XCTAssertTrue(discos[0].sonando, "El disco 1 avanza")
        XCTAssertFalse(discos[1].sonando, "El disco 2 está quieto")
        // Pausa: la posición deja de avanzar.
        for _ in 0..<20 {
            reloj += 0.033
            detector.actualizar(&discos, ahora: reloj)
        }
        XCTAssertFalse(discos[0].sonando)
        // Un salto grande (buscar en la canción) no cuenta como reproducción.
        reloj += 0.033
        discos[1].tiempo = 120
        detector.actualizar(&discos, ahora: reloj)
        XCTAssertFalse(discos[1].sonando)
    }

    func testTempoDeDiscosSincronizados() {
        var a = EstadoDisco(numero: 1); a.cargada = true; a.bpm = 140.62; a.bpmCancion = 130
        var b = EstadoDisco(numero: 2); b.cargada = true; b.bpm = 140.58; b.bpmCancion = 144.97
        var c = EstadoDisco(numero: 3); c.cargada = true; c.bpm = 125; c.bpmCancion = 125
        let grupos = Formato.agruparPorTempo([b, c, a], decimales: 1)
        XCTAssertEqual(grupos.map { $0.map(\.numero) }, [[1, 2], [3]])
        XCTAssertEqual(Formato.avisoTempoJuntos([a, b], opciones: .init()),
                       "Disco 1 y Disco 2, 140,6 BPM. Disco 1, más 8,2 por ciento; Disco 2, menos 3,0 por ciento")
        var sinPitch = Formato.OpcionesTempo(); sinPitch.incluirPitch = false
        XCTAssertEqual(Formato.avisoTempoJuntos([a, b], opciones: sinPitch), "Disco 1 y Disco 2, 140,6 BPM")
    }

    /// La voz llega en trozos a 22 050 Hz. Convertida con un solo conversor por anuncio no se
    /// pierden muestras ni hay saltos bruscos entre trozos (antes se oía sucia, con chasquidos).
    func testConversorVozSinCortes() throws {
        let origen = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 22_050, channels: 1))
        let destino = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let conversor = ConversorVoz(destino: destino)
        var salida: [Float] = []
        var fase = 0.0
        let trozos = 200, porTrozo = 256
        for _ in 0..<trozos {
            let b = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: origen, frameCapacity: AVAudioFrameCount(porTrozo)))
            b.frameLength = AVAudioFrameCount(porTrozo)
            let canal = try XCTUnwrap(b.floatChannelData?[0])
            for i in 0..<porTrozo {
                canal[i] = Float(sin(fase) * 0.6)
                fase += 2 * .pi * 440 / 22_050
            }
            let c = try XCTUnwrap(conversor.convertir(b))
            let d = try XCTUnwrap(c.floatChannelData?[0])
            salida += Array(UnsafeBufferPointer(start: d, count: Int(c.frameLength)))
        }
        let unidos = salida.count
        let cola = try XCTUnwrap(conversor.vaciar())
        let dc = try XCTUnwrap(cola.floatChannelData?[0])
        salida += Array(UnsafeBufferPointer(start: dc, count: Int(cola.frameLength)))

        let esperadas = Double(trozos * porTrozo) * 48_000 / 22_050
        XCTAssertEqual(Double(salida.count), esperadas, accuracy: 4, "No se pierden muestras entre trozos")
        // Una onda de 440 Hz a 48 kHz cambia como mucho unas 0,035 por muestra. Se miran las
        // uniones entre trozos; el final de la prueba corta la onda de golpe a propósito.
        var maximo: Float = 0
        for i in 1..<unidos { maximo = max(maximo, abs(salida[i] - salida[i - 1])) }
        XCTAssertLessThan(maximo, 0.06, "Sin saltos bruscos en las uniones")
        XCTAssertNil(conversor.vaciar(), "Después de vaciar no queda nada")
    }
}
