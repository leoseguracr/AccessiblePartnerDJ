import XCTest
import Network
import os
@testable import Accessible_Partner_DJ

/// Etapa 5: luces con SoundSwitch (OS2L y escenas por MIDI).
final class PruebasLuces: XCTestCase {

    // MARK: - JSON y saludo

    func testNumerosYTextosComoVirtualDJ() {
        XCTAssertEqual(PuenteOS2L.numero(128), "128")
        XCTAssertEqual(PuenteOS2L.numero(128.25), "128.25")
        XCTAssertEqual(PuenteOS2L.numero(0.5), "0.5")
        XCTAssertEqual(PuenteOS2L.numero(.nan), "0")
        XCTAssertEqual(PuenteOS2L.comillas("a\"b\\c\n"), "\"a\\\"b\\\\c\\n\"")
        XCTAssertEqual(PuenteOS2L.subscrito("deck 1 play", .texto("on")),
                       "{\"evt\":\"subscribed\",\"trigger\":\"deck 1 play\",\"value\":\"on\"}")
    }

    func testSaludoIgualQueVirtualDJ() throws {
        let saludo = PuenteOS2L.saludo()
        XCTAssertEqual(saludo.map(\.pausaMs), [0, 30, 50, 50, 50, 50, 50])
        XCTAssertEqual(saludo.flatMap(\.lineas).count, 4 + 5 + 4 + 8 + 4 + 4 + 4)
        XCTAssertEqual(saludo[0].lineas[0],
                       "{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_text '%SOUNDSWITCH_ID'\",\"value\":\"\"}")
        XCTAssertEqual(saludo[1].lineas.last, "{\"evt\":\"subscribed\",\"trigger\":\"crossfader\",\"value\":0.5}")
        let roll = saludo[5].lineas[0]
        XCTAssertTrue(roll.hasPrefix("{\"evt\":\"subscribed\",\"trigger\":\"deck 1 loop_roll 0.03125 ? constant 0.03125 : deck 1 loop_roll 0.0625"))
        XCTAssertTrue(roll.hasSuffix("deck 1 loop_roll 4 ? constant 4 : constant 0\",\"value\":0}"))
        XCTAssertTrue(try XCTUnwrap(saludo.last).lineas[3].contains("deck 4 get_text '%SOUNDSWITCH_ID'\",\"value\":\"{00000000-0000-0000-0000-000000000000}\""))
        // Cada línea es JSON válido.
        for linea in saludo.flatMap(\.lineas) {
            XCTAssertNoThrow(try JSONSerialization.jsonObject(with: Data(linea.utf8)), linea)
        }
    }

    // MARK: - Valores de los discos

    private func d(_ n: Int, sonando: Bool = true, bpm: Double = 128, nivel: Double = 1,
                   loop: Bool = false, tiempos: Double? = nil) -> PuenteOS2L.Disco {
        .init(numero: n, sonando: sonando, bpm: bpm, nivel: nivel, loop: loop, tiemposLoop: tiempos)
    }

    func testValoresSoloCuandoCambian() {
        var p = PuenteOS2L()
        let primeras = p.valores([d(1), d(2, sonando: false, nivel: 0)])
        XCTAssertEqual(primeras.count, 12)
        XCTAssertTrue(primeras.contains("{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_filepath\",\"value\":\"\"}"))
        XCTAssertTrue(primeras.contains("{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_firstbeat\",\"value\":0}"))
        XCTAssertTrue(primeras.contains("{\"evt\":\"subscribed\",\"trigger\":\"deck 1 play\",\"value\":\"on\"}"))
        XCTAssertTrue(primeras.contains("{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_bpm\",\"value\":128}"))
        XCTAssertTrue(primeras.contains("{\"evt\":\"subscribed\",\"trigger\":\"deck 2 level\",\"value\":0}"))
        XCTAssertEqual(p.valores([d(1), d(2, sonando: false, nivel: 0)]), [])
        // Cambios muy pequeños no se envían.
        XCTAssertEqual(p.valores([d(1, bpm: 128.003, nivel: 0.999), d(2, sonando: false, nivel: 0)]), [])
        let cambios = p.valores([d(1, bpm: 128.5, nivel: 0.5, loop: true, tiempos: 4), d(2, sonando: false, nivel: 0)])
        XCTAssertEqual(Set(cambios), [
            "{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_bpm\",\"value\":128.5}",
            "{\"evt\":\"subscribed\",\"trigger\":\"deck 1 level\",\"value\":0.5}",
            "{\"evt\":\"subscribed\",\"trigger\":\"deck 1 loop\",\"value\":\"on\"}",
            "{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_loop\",\"value\":4}"
        ])
        // Después de reconectar se manda todo otra vez.
        p.reiniciar()
        XCTAssertEqual(p.valores([d(1), d(2, sonando: false, nivel: 0)]).count, 12)
    }

    func testRutaInventadaCambiaConLaCancion() {
        XCTAssertEqual(PuenteOS2L.ruta(artista: "CERES, Charlotte de Witte", titulo: "Amor", disco: 1),
                       "/djay/CERES, Charlotte de Witte - Amor.mp3")
        XCTAssertEqual(PuenteOS2L.ruta(artista: "AC/DC", titulo: " Back in Black ", disco: 2), "/djay/AC-DC - Back in Black.mp3")
        XCTAssertEqual(PuenteOS2L.ruta(artista: "", titulo: "", disco: 3), "/djay/Disco 3.mp3")
        var e = EstadoDisco(numero: 1)
        XCTAssertEqual(PuenteOS2L.Disco(e).ruta, "", "Sin canción no hay ruta")
        e.cargada = true
        e.titulo = "Amor"
        XCTAssertEqual(PuenteOS2L.Disco(e).ruta, "/djay/Amor.mp3")
        var p = PuenteOS2L()
        _ = p.valores([PuenteOS2L.Disco(e)])
        e.titulo = "Twilight"
        XCTAssertEqual(p.valores([PuenteOS2L.Disco(e)]),
                       ["{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_filepath\",\"value\":\"/djay/Twilight.mp3\"}"])
    }

    func testPosicionesComoVirtualDJ() {
        var p = PuenteOS2L()
        let t0 = Date(timeIntervalSinceReferenceDate: 1000)
        let suena = PuenteOS2L.Posicion(numero: 1, sonando: true, segundos: 12.3456, tiempos: 24.69125, bpm: 120)
        XCTAssertEqual(p.posiciones([suena], ahora: t0), [
            "{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_time elapsed absolute\",\"value\":12346}",
            "{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_beatpos\",\"value\":24.691}"
        ])
        // Antes del intervalo no se repite; después sí, aunque no cambie.
        XCTAssertEqual(p.posiciones([suena], ahora: t0.addingTimeInterval(0.01)), [])
        XCTAssertEqual(p.posiciones([suena], ahora: t0.addingTimeInterval(PuenteOS2L.intervaloPosicion)).count, 2)
        // Detenido: una vez, y otra solo si se mueve.
        let quieto = PuenteOS2L.Posicion(numero: 2, sonando: false, segundos: 3, tiempos: 6, bpm: 120)
        XCTAssertEqual(p.posiciones([quieto], ahora: t0).count, 2)
        XCTAssertEqual(p.posiciones([quieto], ahora: t0.addingTimeInterval(1)), [])
        var movido = quieto
        movido.segundos = 4
        movido.tiempos = 8
        XCTAssertEqual(p.posiciones([movido], ahora: t0.addingTimeInterval(2)).count, 2)
        // Después de reconectar se manda todo otra vez.
        p.reiniciar()
        XCTAssertEqual(p.posiciones([movido], ahora: t0.addingTimeInterval(2)).count, 2)
    }

    func testPosicionesConAdelantoYValoresRaros() {
        var p = PuenteOS2L()
        let t0 = Date(timeIntervalSinceReferenceDate: 1000)
        let suena = PuenteOS2L.Posicion(numero: 3, sonando: true, segundos: 10, tiempos: 20, bpm: 120)
        XCTAssertEqual(p.posiciones([suena], ahora: t0, adelanto: 0.5), [
            "{\"evt\":\"subscribed\",\"trigger\":\"deck 3 get_time elapsed absolute\",\"value\":10500}",
            "{\"evt\":\"subscribed\",\"trigger\":\"deck 3 get_beatpos\",\"value\":21}"
        ])
        // Sin tempo válido se adelanta el tiempo pero no la posición en tiempos.
        var sinTempo = suena
        sinTempo.numero = 4
        sinTempo.bpm = 0
        XCTAssertEqual(p.posiciones([sinTempo], ahora: t0, adelanto: 0.5).last,
                       "{\"evt\":\"subscribed\",\"trigger\":\"deck 4 get_beatpos\",\"value\":20}")
        // Números no finitos, segundos negativos y discos fuera de 1 a 4.
        XCTAssertEqual(p.posiciones([.init(numero: 1, sonando: true, segundos: .nan, tiempos: 1, bpm: 120),
                                     .init(numero: 2, sonando: true, segundos: 1, tiempos: .infinity, bpm: 120),
                                     .init(numero: 5, sonando: true, segundos: 1, tiempos: 1, bpm: 120)], ahora: t0), [])
        XCTAssertEqual(p.posiciones([.init(numero: 1, sonando: false, segundos: -2, tiempos: -4, bpm: 120)], ahora: t0), [
            "{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_time elapsed absolute\",\"value\":0}",
            "{\"evt\":\"subscribed\",\"trigger\":\"deck 1 get_beatpos\",\"value\":-4}"
        ])
    }

    func testNivelDelDiscoSegunModoDeMezcla() {
        var e = EstadoDisco(numero: 2)
        e.sonando = true
        e.bpm = 124
        e.fader = 0.5
        e.gananciaCrossfader = 0.5
        XCTAssertEqual(PuenteOS2L.Disco(e).nivel, 0.25, accuracy: 1e-9)
        // Modo externo con el fader de la mezcladora sin conocer: se supone abierto.
        e.modoExterno = true
        e.gananciaCrossfader = 1
        XCTAssertEqual(PuenteOS2L.Disco(e).nivel, 1, accuracy: 1e-9)
        e.faderMezcladora = 0
        XCTAssertEqual(PuenteOS2L.Disco(e).nivel, 0, accuracy: 1e-9)
    }

    // MARK: - Tiempos

    /// Simula 6 segundos de un disco a `bpm` con vueltas cada 33 ms y devuelve la hora real a la
    /// que saldría cada tiempo (vuelta más demora programada).
    private func simular(bpm: Double, inicio: Double = 10.3, adelanto: Double = 0,
                         segundos: Double = 6) -> [(hora: Double, pos: Int, cambio: Bool)] {
        var p = PuenteOS2L()
        var salidas: [(Double, Int, Bool)] = []
        var t = 0.0
        while t < segundos {
            let posicion = inicio + t * bpm / 60
            if let tiempo = p.tiempo(principal: 1, posicion: posicion, bpm: bpm, adelanto: adelanto) {
                salidas.append((t + tiempo.falta, tiempo.posicion, tiempo.linea.contains("\"change\":true")))
            }
            t += 0.033
        }
        return salidas
    }

    func testCadaTiempoSaleUnaVezYASuHora() throws {
        let bpm = 120.0
        let salidas = simular(bpm: bpm)
        // 6 s a 120 BPM: 12 tiempos, menos el primero, que solo sincroniza.
        XCTAssertGreaterThanOrEqual(salidas.count, 10)
        for (i, s) in salidas.enumerated() {
            // Hora exacta del tiempo `pos` partiendo de la posición 10,3.
            let exacta = (Double(s.pos) - 10.3) * 60 / bpm
            XCTAssertEqual(s.hora, exacta, accuracy: 0.0015, "tiempo \(s.pos)")
            if i > 0 { XCTAssertEqual(s.pos, salidas[i - 1].pos + 1) }
        }
        XCTAssertTrue(try XCTUnwrap(salidas.first).cambio, "el primer tiempo avisa el cambio")
        XCTAssertFalse(salidas.dropFirst().contains { $0.cambio })
    }

    func testTiemposConTempoRapido() {
        let bpm = 174.0
        let salidas = simular(bpm: bpm, inicio: 3.95)
        for (i, s) in salidas.enumerated() where i > 0 {
            XCTAssertEqual(s.pos, salidas[i - 1].pos + 1)
            XCTAssertEqual(s.hora, (Double(s.pos) - 3.95) * 60 / bpm, accuracy: 0.0015)
        }
        XCTAssertGreaterThanOrEqual(salidas.count, 16)
    }

    func testAdelantoSacaLosTiemposAntes() throws {
        let bpm = 120.0
        let salidas = simular(bpm: bpm, adelanto: 0.08)
        let s = try XCTUnwrap(salidas.dropFirst().first)
        XCTAssertEqual(s.hora, (Double(s.pos) - 10.3) * 60 / bpm - 0.08, accuracy: 0.0015)
    }

    func testPosicionMarcaElCompas() throws {
        var p = PuenteOS2L()
        _ = p.tiempo(principal: 1, posicion: 7.99, bpm: 120)
        let t = try XCTUnwrap(p.tiempo(principal: 1, posicion: 7.995, bpm: 120))
        XCTAssertEqual(t.posicion, 8)
        XCTAssertEqual(t.posicion % 4, 0, "en un múltiplo de 4 empieza el compás")
        XCTAssertNoThrow(try JSONSerialization.jsonObject(with: Data(t.linea.utf8)))
        XCTAssertTrue(t.linea.hasPrefix("{\"evt\":\"beat\",\"change\":true,\"pos\":8,\"bpm\":120,"))
    }

    func testSaltoYCambioDeDiscoResincronizan() throws {
        var p = PuenteOS2L()
        _ = p.tiempo(principal: 1, posicion: 20.5, bpm: 120)
        XCTAssertNotNil(p.tiempo(principal: 1, posicion: 20.97, bpm: 120))
        _ = p.tiempo(principal: 1, posicion: 21.2, bpm: 120)
        // Cue: la canción salta atrás. No sale nada hasta el siguiente tiempo.
        XCTAssertNil(p.tiempo(principal: 1, posicion: 2.1, bpm: 120))
        let tras = try XCTUnwrap(p.tiempo(principal: 1, posicion: 2.97, bpm: 120))
        XCTAssertEqual(tras.posicion, 3)
        XCTAssertTrue(tras.linea.contains("\"change\":true"))
        // Otro disco pasa a ser el principal: el siguiente tiempo avisa el cambio.
        _ = p.tiempo(principal: 2, posicion: 3.5, bpm: 120)
        let otro = try XCTUnwrap(p.tiempo(principal: 2, posicion: 3.98, bpm: 120))
        XCTAssertTrue(otro.linea.contains("\"change\":true"))
        // Nada suena: no sale nada y se vuelve a sincronizar.
        XCTAssertNil(p.tiempo(principal: nil, posicion: nil, bpm: 0))
        XCTAssertNil(p.tiempo(principal: 2, posicion: 4.99, bpm: 120), "primero sincroniza")
    }

    func testVueltaTardeEnviaElTiempoEnSeguida() throws {
        var p = PuenteOS2L()
        _ = p.tiempo(principal: 1, posicion: 5.5, bpm: 120)
        // La vuelta llega cuando el tiempo 6 ya pasó.
        let t = try XCTUnwrap(p.tiempo(principal: 1, posicion: 6.02, bpm: 120))
        XCTAssertEqual(t.posicion, 6)
        XCTAssertEqual(t.falta, 0)
        XCTAssertNil(p.tiempo(principal: 1, posicion: 6.1, bpm: 120))
    }

    func testTempoInvalidoNoEnvia() {
        var p = PuenteOS2L()
        XCTAssertNil(p.tiempo(principal: 1, posicion: 1, bpm: 0))
        XCTAssertNil(p.tiempo(principal: 1, posicion: .infinity, bpm: 120))
        XCTAssertNil(p.tiempo(principal: 1, posicion: 1, bpm: .nan))
    }

    // MARK: - Escenas

    func testNotasDeEscenasYEfectos() {
        XCTAssertEqual(EscenasLuces.nota(escena: 0), 36)
        XCTAssertEqual(EscenasLuces.nota(escena: 7), 43)
        XCTAssertNil(EscenasLuces.nota(escena: 8))
        XCTAssertNil(EscenasLuces.nota(escena: -1))
        let notas = (0..<EscenasLuces.cantidad).compactMap { EscenasLuces.nota(escena: $0) } + EfectoLuces.allCases.map(\.nota)
        XCTAssertEqual(Set(notas).count, notas.count, "cada escena y efecto tiene su nota")
        XCTAssertEqual(SalidaMIDILuces.palabra(36, encendida: true), 0x2090_247F)
        XCTAssertEqual(SalidaMIDILuces.palabra(48, encendida: false), 0x2080_3000)
    }

    func testSeccionesDeDjay() {
        XCTAssertEqual(SeccionLuces.de("Build Up"), .buildup)
        XCTAssertEqual(SeccionLuces.de("drop"), .drop)
        XCTAssertEqual(SeccionLuces.de("Break-down"), .breakdown)
        XCTAssertNil(SeccionLuces.de("Verse"))
        XCTAssertNil(SeccionLuces.de(""))
    }

    func testEscenaAutomaticaAlCambiarDeSeccion() {
        var a = AutomataLuces()
        let mapa: [SeccionLuces: Int] = [.drop: 2, .breakdown: 5]
        XCTAssertNil(a.revisar(principal: 1, seccion: "Groove", mapa: mapa), "groove no tiene escena")
        XCTAssertEqual(a.revisar(principal: 1, seccion: "Drop", mapa: mapa), 2)
        XCTAssertNil(a.revisar(principal: 1, seccion: "Drop", mapa: mapa), "misma sección: nada")
        XCTAssertEqual(a.revisar(principal: 1, seccion: "Breakdown", mapa: mapa), 5)
        // El otro disco pasa a ser el principal y está en su drop.
        XCTAssertEqual(a.revisar(principal: 2, seccion: "Drop", mapa: mapa), 2)
        XCTAssertNil(a.revisar(principal: nil, seccion: "", mapa: mapa))
        XCTAssertEqual(a.revisar(principal: 2, seccion: "Drop", mapa: mapa), 2, "al volver a sonar, dispara otra vez")
        XCTAssertNil(a.revisar(principal: 2, seccion: "Outro", mapa: [.outro: 9]), "escena fuera de rango")
    }

    func testRelojNoVaAlControladorDeLuces() {
        XCTAssertTrue(MotorReloj.esControladorDeLuces("SoundSwitch Control One"))
        XCTAssertTrue(MotorReloj.esControladorDeLuces("CONTROL ONE MIDI"))
        XCTAssertFalse(MotorReloj.esControladorDeLuces("RHYTHM DESIGNER RD-6"))
    }

    // MARK: - Ajustes

    @MainActor
    func testAjustesDeLucesSeGuardan() throws {
        let nombre = "pruebas-luces-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: nombre))
        defer { defaults.removePersistentDomain(forName: nombre) }
        let a = Ajustes(defaults: defaults, importarFinishSong: false)
        XCTAssertFalse(a.lucesOS2L)
        XCTAssertFalse(a.lucesMIDI)
        XCTAssertTrue(a.lucesAnunciar)
        XCTAssertFalse(a.lucesAutomatico)
        XCTAssertEqual(a.lucesAdelantoMs, 0)
        XCTAssertEqual(a.lucesEscenas, (1...8).map { "Escena \($0)" })
        a.lucesOS2L = true
        a.lucesAdelantoMs = 40
        a.lucesEscenas[1] = "Azules lentos"
        a.lucesEscenas[2] = "   "
        a.lucesPorSeccion[.drop] = 1
        let otra = Ajustes(defaults: defaults, importarFinishSong: false)
        XCTAssertTrue(otra.lucesOS2L)
        XCTAssertEqual(otra.lucesAdelantoMs, 40)
        XCTAssertEqual(otra.lucesEscenas[1], "Azules lentos")
        XCTAssertEqual(otra.lucesEscenas[2], "Escena 3", "un nombre vacío vuelve al de siempre")
        XCTAssertEqual(otra.lucesPorSeccion, [.drop: 1])
        XCTAssertEqual(otra.atajosTeclas[.escenaSiguiente], "L")
        XCTAssertEqual(otra.atajosTeclas[.estrobo], "E")
        XCTAssertEqual(otra.atajosTeclas[.apagon], "B")
    }

    func testEscenasGuardadasRaras() {
        XCTAssertEqual(Ajustes.leerEscenas(nil).count, 8)
        XCTAssertEqual(Ajustes.leerEscenas(["Uno"]), ["Uno"] + (2...8).map { "Escena \($0)" })
        XCTAssertEqual(Ajustes.leerEscenas(Array(repeating: "x", count: 20)).count, 8)
        XCTAssertEqual(Ajustes.leerEscenas([String(repeating: "a", count: 90)])[0].count, 40)
    }

    func testReintentosEsperanCadaVezMas() {
        let esperas = (0..<8).map { ClienteOS2L.esperaReintento(intento: $0) }
        XCTAssertEqual(esperas, [2, 4, 8, 16, 30, 30, 30, 30])
        XCTAssertEqual(ClienteOS2L.esperaReintento(intento: -3), 2)
        XCTAssertEqual(ClienteOS2L.esperaReintento(intento: Int.max), 30)
    }

    func testSoloUnaConexionLargaReiniciaLosReintentos() {
        // Sin llegar a conectarse, o con una conexión que se cae enseguida, se sigue esperando más.
        XCTAssertEqual(ClienteOS2L.intentosTrasCorte(3, duro: nil), 3)
        XCTAssertEqual(ClienteOS2L.intentosTrasCorte(3, duro: 2), 3)
        // Una conexión que duró se considera buena: el siguiente reintento vuelve a ser rápido.
        XCTAssertEqual(ClienteOS2L.intentosTrasCorte(3, duro: ClienteOS2L.duracionConexionBuena), 0)
        XCTAssertEqual(ClienteOS2L.intentosTrasCorte(4, duro: 600), 0)
    }

    /// Prueba con red de verdad: un servicio OS2L de prueba anunciado por Bonjour corta cada
    /// conexión, y el cliente debe esperar 2, 4 y 8 segundos entre un intento y el siguiente.
    func testReconexionEsperaCadaVezMasConUnServicioQueCorta() throws {
        let nombre = "Prueba reintentos \(UUID().uuidString.prefix(6))"
        let horas = OSAllocatedUnfairLock(initialState: [Date]())
        let cola = DispatchQueue(label: "com.leocomunicaciones.AccessiblePartnerDJ.pruebaReintentos")
        let servicio = try NWListener(using: .tcp)
        servicio.service = NWListener.Service(name: nombre, type: "_os2l._tcp")
        servicio.newConnectionHandler = { conexion in
            horas.withLock { $0.append(Date()) }
            conexion.start(queue: cola)
            conexion.cancel()
        }
        servicio.start(queue: cola)
        defer { servicio.cancel() }

        // Espera a que el anuncio se vea por Bonjour: si el cliente arranca antes, elige otro
        // servicio (por ejemplo, el SoundSwitch real de la Mac).
        let visto = OSAllocatedUnfairLock(initialState: false)
        let buscador = NWBrowser(for: .bonjour(type: "_os2l._tcp", domain: nil), using: NWParameters())
        buscador.browseResultsChangedHandler = { resultados, _ in
            let esta = resultados.contains { r in
                if case let .service(n, _, _, _) = r.endpoint { return n == nombre }
                return false
            }
            if esta { visto.withLock { $0 = true } }
        }
        buscador.start(queue: cola)
        defer { buscador.cancel() }
        let limiteAnuncio = Date().addingTimeInterval(8)
        while Date() < limiteAnuncio, !visto.withLock({ $0 }) {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        try XCTSkipIf(!visto.withLock { $0 }, "Bonjour no está disponible en esta máquina")

        let cliente = ClienteOS2L(prefijoServicio: nombre) { _ in }
        cliente.iniciar()
        defer { cliente.detener() }

        let limite = Date().addingTimeInterval(25)
        while Date() < limite, horas.withLock({ $0.count }) < 4 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        let h = horas.withLock { $0 }
        XCTAssertEqual(h.count, 4, "intentos: \(h.count)")
        guard h.count >= 4 else { return }
        let pausas = zip(h.dropFirst(), h).map { $0.timeIntervalSince($1) }
        for (pausa, esperada) in zip(pausas, [2.0, 4.0, 8.0]) {
            XCTAssertEqual(pausa, esperada, accuracy: 0.6, "pausas: \(pausas)")
        }
    }
}
