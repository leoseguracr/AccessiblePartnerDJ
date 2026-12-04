import XCTest
@testable import Accessible_Partner_DJ

/// Etapa 4: mezcladora externa por MIDI, alertas de mezcla, aviso al cargar, efectos y cuadre.
final class PruebasMezcla: XCTestCase {

    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000)

    private func disco(_ n: Int, sonando: Bool = false) -> EstadoDisco {
        var d = EstadoDisco(numero: n)
        d.sonando = sonando
        return d
    }

    // MARK: - Mezcladora externa

    func testControlMIDISeGuardaYSeLee() {
        let c = ControlMIDI(fuente: "XONE:96", canal: 16, numero: 7)
        XCTAssertEqual(ControlMIDI(codificado: c.codificado), c)
        XCTAssertNil(ControlMIDI(codificado: "XONE:96\t17\t7"), "Canal fuera de rango")
        XCTAssertNil(ControlMIDI(codificado: "\t1\t7"), "Sin nombre de equipo")
        XCTAssertNil(ControlMIDI(codificado: "basura"))
    }

    func testControlDePalabraUMP() throws {
        let cc = try XCTUnwrap(EntradaMIDI.controlDe(0x20BF_0742))
        XCTAssertEqual(cc.0, 16)
        XCTAssertEqual(cc.1, 7)
        XCTAssertEqual(cc.2, 66)
        XCTAssertNil(EntradaMIDI.controlDe(0x2090_1040), "Una nota no es un control")
        XCTAssertNil(EntradaMIDI.controlDe(0x40BF_0742), "Solo mensajes MIDI 1.0 (tipo 2)")
    }

    func testAprendizEligeElControlQueRecorre() {
        var a = AprendizMIDI()
        let ruido = ControlMIDI(fuente: "X", canal: 1, numero: 1)
        let fader = ControlMIDI(fuente: "X", canal: 1, numero: 2)
        // Un control que tiembla no se elige.
        for v in [60, 62, 61, 63, 60] { XCTAssertNil(a.recibir(ruido, valor: v)) }
        XCTAssertNil(a.recibir(fader, valor: 100))
        XCTAssertNil(a.recibir(fader, valor: 90))
        XCTAssertEqual(a.recibir(fader, valor: 70), fader)
        a.reiniciar()
        XCTAssertNil(a.recibir(fader, valor: 70), "Tras reiniciar empieza de cero")
    }

    func testGananciaDelCrossfader() {
        XCTAssertEqual(MezcladoraExterna.gananciaCrossfader(posicion: 0, lado: .a), 1)
        XCTAssertEqual(MezcladoraExterna.gananciaCrossfader(posicion: 1, lado: .a), 0)
        XCTAssertEqual(MezcladoraExterna.gananciaCrossfader(posicion: 0.5, lado: .a), 1)
        XCTAssertEqual(MezcladoraExterna.gananciaCrossfader(posicion: 0.5, lado: .b), 1)
        XCTAssertEqual(MezcladoraExterna.gananciaCrossfader(posicion: 0, lado: .b), 0)
        XCTAssertEqual(MezcladoraExterna.gananciaCrossfader(posicion: 0.75, lado: .a), 0.5, accuracy: 0.001)
        XCTAssertEqual(MezcladoraExterna.gananciaCrossfader(posicion: 1, lado: .ninguno), 1)
    }

    func testAplicarFadersDeLaMezcladora() {
        let f1 = ControlMIDI(fuente: "XONE:96", canal: 16, numero: 1)
        let f2 = ControlMIDI(fuente: "XONE:96", canal: 16, numero: 2)
        let xf = ControlMIDI(fuente: "XONE:96", canal: 16, numero: 5)
        var discos = (1...4).map { disco($0, sonando: true) }
        discos[2].fader = 0   // en modo externo el fader de djay no cuenta
        MezcladoraExterna.aplicar(.init(modo: .externo, valores: [f1: 0, xf: 0],
                                        asignaciones: [.fader1: f1, .fader2: f2, .crossfader: xf],
                                        lados: [1: .a, 2: .b], crossfaderDjay: 1, ladosDjay: [3: .a]), a: &discos)
        XCTAssertEqual(discos[0].faderMezcladora, 0)
        XCTAssertFalse(discos[0].abiertoEnMezcla, "Fader abajo")
        XCTAssertNil(discos[1].faderMezcladora, "Asignado pero sin mover: no se sabe")
        XCTAssertEqual(discos[1].gananciaCrossfader, 0, "Crossfader del todo al lado A")
        XCTAssertFalse(discos[1].abiertoEnMezcla)
        XCTAssertNil(discos[2].faderConocido, "Sin asignar en modo externo: no se sabe")
        XCTAssertTrue(discos[2].abiertoEnMezcla, "Lo que no se sabe no se da por cerrado")
        XCTAssertEqual(discos[2].gananciaCrossfader, 1, "El crossfader de djay no cuenta en modo externo")
        XCTAssertEqual(VigilanteSecciones.nivelAudible(discos[0]), -120)
    }

    func testModoInternoUsaFadersYCrossfaderDeDjay() {
        let f1 = ControlMIDI(fuente: "XONE:96", canal: 16, numero: 1)
        var discos = (1...4).map { disco($0, sonando: true) }
        discos[0].fader = 0.6
        discos[1].fader = 0
        MezcladoraExterna.aplicar(.init(modo: .interno, valores: [f1: 0], asignaciones: [.fader1: f1],
                                        lados: [1: .b], crossfaderDjay: 0, ladosDjay: [1: .a, 3: .b]), a: &discos)
        XCTAssertNil(discos[0].faderMezcladora, "En modo interno no cuenta lo que llegue por MIDI")
        XCTAssertEqual(discos[0].faderEfectivo, 0.6, accuracy: 0.0001)
        XCTAssertTrue(discos[0].abiertoEnMezcla, "Lado A con el crossfader en A")
        XCTAssertFalse(discos[1].abiertoEnMezcla, "Fader de djay abajo")
        XCTAssertEqual(discos[2].gananciaCrossfader, 0, "Lado B con el crossfader del todo en A")
        XCTAssertFalse(discos[2].abiertoEnMezcla)
        XCTAssertTrue(discos[3].abiertoEnMezcla, "Sin crossfader: no le afecta")
    }

    func testModoInternoSinCrossfaderDeDjayTodaviaNoCierraNada() {
        var discos = [disco(1, sonando: true), disco(2, sonando: true)]
        MezcladoraExterna.aplicar(.init(modo: .interno, crossfaderDjay: nil, ladosDjay: [1: .a, 2: .b]), a: &discos)
        XCTAssertTrue(discos.allSatisfy(\.abiertoEnMezcla))
    }

    func testCrossfaderDeDjay() {
        XCTAssertEqual(DecodificadorDjay.crossfader(direccion: "/djay/mixer/crossfader", valor: .decimal(0.25)), 0.25)
        XCTAssertNil(DecodificadorDjay.crossfader(direccion: "/djay/mixer/turntable1/lineFader", valor: .decimal(0.25)))
        XCTAssertEqual(MezcladoraExterna.posicionCrossfaderDjay(0.25, bipolar: false), 0.25)
        XCTAssertEqual(MezcladoraExterna.posicionCrossfaderDjay(0, bipolar: true), 0.5)
        XCTAssertEqual(MezcladoraExterna.posicionCrossfaderDjay(-1, bipolar: true), 0)
        XCTAssertEqual(MezcladoraExterna.posicionCrossfaderDjay(7, bipolar: false), 1)
        // La dirección del crossfader no es de un disco: no cambia ninguno.
        var discos = [disco(1)]
        XCTAssertNil(DecodificadorDjay.aplicar(direccion: "/djay/mixer/crossfader", valor: .decimal(0), a: &discos))
    }

    func testFaderExternoDeDjay() {
        var discos = [disco(1)]
        DecodificadorDjay.aplicar(direccion: "/djay/mixer/turntable1/externalLineFader", valor: .decimal(0), a: &discos)
        XCTAssertEqual(discos[0].faderExternoDjay, 0)
        XCTAssertEqual(discos[0].faderEfectivo, 0, "El fader externo de djay manda sobre el interno")
        discos[0].modoExterno = true
        discos[0].faderMezcladora = 0.8
        XCTAssertEqual(discos[0].faderEfectivo, 0.8, accuracy: 0.0001, "En modo externo, el de la mezcladora manda")
        discos[0].modoExterno = false
        XCTAssertEqual(discos[0].faderEfectivo, 0, "En modo interno no cuenta el de la mezcladora")
    }

    func testTextoMezclaEnModoExterno() {
        let f2 = ControlMIDI(fuente: "XONE:96", canal: 16, numero: 2)
        var discos = (1...3).map { disco($0, sonando: true) }
        for i in discos.indices { discos[i].modoExterno = true }
        discos[0].faderMezcladora = 1
        let texto = ModeloApp.textoMezcla(sonando: discos, modo: .externo, asignaciones: [.fader2: f2])
        XCTAssertEqual(texto, "Se oye Disco 1. No sé dónde está el fader de Disco 3: falta aprenderlo en la mezcladora. No sé dónde está el fader de Disco 2: muévelo una vez.")
        discos[0].faderMezcladora = 0
        XCTAssertEqual(ModeloApp.textoMezcla(sonando: [discos[0]], modo: .externo, asignaciones: [:]),
                       "No se oye ningún disco. Disco 1 suena con el fader abajo.")
    }

    func testTextoMezclaEnModoInterno() {
        var discos = [disco(1, sonando: true), disco(2, sonando: true), disco(3, sonando: true)]
        discos[1].fader = 0
        discos[2].gananciaCrossfader = 0
        XCTAssertTrue(discos[2].cortadoPorCrossfader)
        XCTAssertFalse(discos[1].cortadoPorCrossfader, "Con el fader abajo, la causa es el fader")
        XCTAssertEqual(ModeloApp.textoMezcla(sonando: discos, modo: .interno, asignaciones: [:]),
                       "Se oye Disco 1. Disco 2 suena con el fader abajo. El crossfader corta el Disco 3.")
    }

    func testSilencioConElCrossfader() {
        var v = VigilanteMezcla()
        var d1 = disco(1, sonando: true), d2 = disco(2, sonando: true)
        d1.fader = 0
        d2.gananciaCrossfader = 0
        let c = VigilanteMezcla.Configuracion()
        _ = v.revisar([d1, d2], principal: nil, ahora: t0, configuracion: c)
        let alertas = v.revisar([d1, d2], principal: nil, ahora: t0.addingTimeInterval(2.5), configuracion: c)
        XCTAssertEqual(alertas, [.silencio(discos: [1, 2], porCrossfader: [2])])
        XCTAssertEqual(VigilanteMezcla.texto(alertas[0]),
                       "Silencio: el Disco 1 suena con el fader abajo y el crossfader corta el Disco 2.")
    }

    // MARK: - Mensajes nuevos de djay

    func testDecodificaLoopsEfectosYNeuralMix() {
        var discos = [disco(1)]
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/loop/active", valor: .decimal(1), a: &discos)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/loop/beats", valor: .decimal(4), a: &discos)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/fx/1/type", valor: .texto("Echo"), a: &discos)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/fx/1/active", valor: .decimal(1), a: &discos)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/neuralmix/Vocals/mute", valor: .decimal(1), a: &discos)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/neuralmix/eq/low", valor: .decimal(0.3), a: &discos)
        XCTAssertEqual(discos[0].loopActivo, true)
        XCTAssertEqual(discos[0].loopTiempos, 4)
        XCTAssertEqual(discos[0].efectos[1], EfectoDisco(tipo: "Echo", activo: true))
        XCTAssertEqual(discos[0].partesNeural["Vocals"]?.silenciada, true)
        XCTAssertNil(discos[0].partesNeural["eq"], "La ecualización de Neural Mix no es una parte")
    }

    func testVaciarConservaLaMezcladora() {
        var discos = [disco(1)]
        discos[0].faderMezcladora = 0.4
        discos[0].efectos[1] = EfectoDisco(tipo: "Echo", activo: true)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/song/loaded", valor: .decimal(0), a: &discos)
        XCTAssertEqual(discos[0].faderMezcladora, 0.4)
        XCTAssertEqual(discos[0].efectos[1]?.activo, true, "Los efectos son del disco, no de la canción")
    }

    // MARK: - Alertas

    func testSilencioEnLaPista() {
        var v = VigilanteMezcla()
        var d = disco(1, sonando: true)
        d.fader = 0
        let c = VigilanteMezcla.Configuracion()
        XCTAssertEqual(v.revisar([d], principal: nil, ahora: t0, configuracion: c), [])
        XCTAssertEqual(v.revisar([d], principal: nil, ahora: t0.addingTimeInterval(1), configuracion: c), [])
        XCTAssertEqual(v.revisar([d], principal: nil, ahora: t0.addingTimeInterval(2.1), configuracion: c),
                       [.silencio(discos: [1])])
        XCTAssertEqual(v.revisar([d], principal: nil, ahora: t0.addingTimeInterval(3), configuracion: c), [],
                       "Se avisa una sola vez")
        d.fader = 1
        XCTAssertEqual(v.revisar([d], principal: 1, ahora: t0.addingTimeInterval(4), configuracion: c), [])
        XCTAssertEqual(VigilanteMezcla.texto(.silencio(discos: [1])), "Silencio: el Disco 1 suena con el fader abajo.")
        XCTAssertEqual(VigilanteMezcla.texto(.silencio(discos: [1, 2])), "Silencio: Disco 1 y Disco 2 suenan con el fader abajo.")
    }

    func testSilencioEnModoExternoConFaderDesconocido() {
        var v = VigilanteMezcla()
        var d = disco(1, sonando: true)
        d.modoExterno = true
        d.fader = 0   // el de djay no cuenta y el de la mezcladora no se conoce
        let c = VigilanteMezcla.Configuracion()
        _ = v.revisar([d], principal: nil, ahora: t0, configuracion: c)
        XCTAssertEqual(v.revisar([d], principal: nil, ahora: t0.addingTimeInterval(5), configuracion: c), [],
                       "Sin saber dónde está el fader no se avisa silencio")
        d.faderMezcladora = 0
        _ = v.revisar([d], principal: nil, ahora: t0.addingTimeInterval(6), configuracion: c)
        XCTAssertEqual(v.revisar([d], principal: nil, ahora: t0.addingTimeInterval(8.5), configuracion: c),
                       [.silencio(discos: [1])])
    }

    func testSilencioApagado() {
        var v = VigilanteMezcla()
        var d = disco(1, sonando: true)
        d.fader = 0
        var c = VigilanteMezcla.Configuracion()
        c.silencio = false
        _ = v.revisar([d], principal: nil, ahora: t0, configuracion: c)
        XCTAssertEqual(v.revisar([d], principal: nil, ahora: t0.addingTimeInterval(5), configuracion: c), [])
    }

    func testSaturacion() {
        let c = VigilanteMezcla.Configuracion()
        var d = disco(2, sonando: true)
        // Una canción normal: picos sueltos sobre 0 dB (como en djay real) no avisan.
        var v0 = VigilanteMezcla()
        for i in 0..<300 {
            d.nivel = i % 10 == 0 ? 2.5 : -3
            XCTAssertEqual(v0.revisar([d], principal: 2, ahora: t0.addingTimeInterval(Double(i) / 30), configuracion: c), [],
                           "Los picos sueltos no son saturación")
        }
        // Una canción que entra muy fuerte: la mayor parte de las lecturas sobre 0 dB.
        var v = VigilanteMezcla()
        var avisos: [(Double, [VigilanteMezcla.Alerta])] = []
        for i in 0..<600 {
            d.nivel = i % 4 == 0 ? -1 : 1.5
            let s = Double(i) / 30
            let a = v.revisar([d], principal: 2, ahora: t0.addingTimeInterval(s), configuracion: c)
            if !a.isEmpty { avisos.append((s, a)) }
        }
        XCTAssertEqual(avisos.first?.1, [.saturacion(disco: 2)])
        XCTAssertEqual(avisos.first?.0 ?? 0, 1.8, accuracy: 0.1, "Se avisa tras casi 2 s de nivel alto")
        XCTAssertEqual(avisos.count, 2, "Con la pausa de 15 s, en 20 s se avisa dos veces")
        // Un disco con el fader abajo no avisa saturación.
        var v2 = VigilanteMezcla()
        d.fader = 0
        d.nivel = 3
        for i in 0..<120 {
            XCTAssertEqual(v2.revisar([d], principal: nil, ahora: t0.addingTimeInterval(Double(i) / 30), configuracion: c)
                .filter { if case .saturacion = $0 { return true } else { return false } }, [])
        }
    }

    func testTiemposDelLoop() {
        XCTAssertEqual(DecodificadorDjay.tiempos(.texto("4")), 4)
        XCTAssertEqual(DecodificadorDjay.tiempos(.texto("1/2")), 0.5)
        XCTAssertEqual(DecodificadorDjay.tiempos(.decimal(8)), 8)
        XCTAssertNil(DecodificadorDjay.tiempos(.texto("")))
        XCTAssertNil(DecodificadorDjay.tiempos(.texto("1/0")))
        var discos = [disco(1)]
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/loop/beats", valor: .texto("1/4"), a: &discos)
        XCTAssertEqual(discos[0].loopTiempos, 0.25)
        XCTAssertEqual(VigilanteEfectos.textoLoop(0.25), "loop de un cuarto de tiempo")
    }

    func testLargoDelLoopPorSuInicioYFin() {
        // Como en djay real: al activar un loop de 4 tiempos llegan inTime, outTime y active, sin beats.
        var discos = [disco(1)]
        discos[0].bpmCancion = 140
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/loop/inTime", valor: .decimal(213.24), a: &discos)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/loop/outTime", valor: .decimal(214.9524), a: &discos)
        DecodificadorDjay.aplicar(direccion: "/djay/turntable1/loop/active", valor: .decimal(1), a: &discos)
        XCTAssertEqual(discos[0].tiemposDelLoop, 4)
        XCTAssertEqual(EstadoDisco.redondearTiempos(0.52), 0.5)
        XCTAssertEqual(EstadoDisco.redondearTiempos(0.13), 0.125)
        XCTAssertEqual(EstadoDisco.redondearTiempos(7.9), 8)
        XCTAssertNil(EstadoDisco.redondearTiempos(0))
        // Sin tempo de la canción se usa lo que diga beats.
        var otro = disco(2)
        otro.loopInicio = 10; otro.loopFin = 12; otro.loopTiempos = 2
        XCTAssertEqual(otro.tiemposDelLoop, 2)
    }

    func testNeuralMixConNombresEnMinusculas() {
        // djay real envía las partes en minúsculas: /djay/turntable1/neuralmix/vocals/solo
        XCTAssertEqual(VigilanteEfectos.frasesParte("vocals").vuelve, "vuelven las voces")
        XCTAssertEqual(VigilanteEfectos.frasesParte("drums").sin, "sin batería")
        XCTAssertEqual(VigilanteEfectos.frasesParte("harmonic").solo, "solo armonía")
        XCTAssertEqual(VigilanteEfectos.frasesParte("bass").vuelve, "vuelve el bajo")
        XCTAssertEqual(VigilanteEfectos.frasesParte("Vocals").sinSolo, "sin solo de voces")
    }

    func testSinRelevo() {
        var v = VigilanteMezcla()
        var d1 = disco(1, sonando: true)
        d1.cargada = true
        d1.titulo = "A"
        d1.duracion = 300
        d1.tiempo = 260
        let d2 = disco(2)
        let c = VigilanteMezcla.Configuracion()
        XCTAssertEqual(v.revisar([d1, d2], principal: 1, ahora: t0, configuracion: c), [.sinRelevo(disco: 1, segundos: 40)])
        XCTAssertEqual(v.revisar([d1, d2], principal: 1, ahora: t0.addingTimeInterval(1), configuracion: c), [],
                       "Una vez por canción")
        // Con otro disco listo no avisa.
        var w = VigilanteMezcla()
        var listo = disco(2)
        listo.cargada = true
        listo.duracion = 300
        XCTAssertEqual(w.revisar([d1, listo], principal: 1, ahora: t0, configuracion: c), [])
        XCTAssertEqual(VigilanteMezcla.texto(.sinRelevo(disco: 1, segundos: 40)),
                       "Disco 1 termina en \(Formato.tiempoHablado(40)) y no hay otro disco listo.")
    }

    // MARK: - Al cargar

    func testCargaEsperaLosDatosYNoAvisaAlArrancar() {
        var v = VigilanteCarga()
        var d = disco(2)
        // Al arrancar, lo que llega no es una carga nueva.
        XCTAssertEqual(v.revisar([d], ahora: t0, discosVigilados: [1, 2, 3, 4]), [])
        d.cargada = true
        d.titulo = "Vieja"
        XCTAssertEqual(v.revisar([d], ahora: t0.addingTimeInterval(1), discosVigilados: [1, 2, 3, 4]), [])
        XCTAssertEqual(v.revisar([d], ahora: t0.addingTimeInterval(3), discosVigilados: [1, 2, 3, 4]), [])
        // Carga nueva después del arranque.
        d.titulo = "Nueva"
        XCTAssertEqual(v.revisar([d], ahora: t0.addingTimeInterval(10), discosVigilados: [1, 2, 3, 4]), [])
        XCTAssertEqual(v.revisar([d], ahora: t0.addingTimeInterval(10.5), discosVigilados: [1, 2, 3, 4]), [])
        XCTAssertEqual(v.revisar([d], ahora: t0.addingTimeInterval(11.3), discosVigilados: [1, 2, 3, 4]), [2])
        XCTAssertEqual(v.revisar([d], ahora: t0.addingTimeInterval(12), discosVigilados: [1, 2, 3, 4]), [], "Una sola vez")
        // Un disco no vigilado no se anuncia.
        d.titulo = "Otra"
        _ = v.revisar([d], ahora: t0.addingTimeInterval(20), discosVigilados: [1])
        XCTAssertEqual(v.revisar([d], ahora: t0.addingTimeInterval(22), discosVigilados: [1]), [])
    }

    func testCargaNoAnunciaLoLeidoDeLaPantalla() {
        var v = VigilanteCarga()
        var d = disco(1)
        _ = v.revisar([d], ahora: t0, discosVigilados: [1])
        // Pasado el arranque, la app lee de la pantalla de djay una canción que ya estaba cargada.
        d.cargada = true
        d.titulo = "Ya estaba"
        v.absorber([d])
        XCTAssertEqual(v.revisar([d], ahora: t0.addingTimeInterval(10), discosVigilados: [1]), [])
        XCTAssertEqual(v.revisar([d], ahora: t0.addingTimeInterval(12), discosVigilados: [1]), [])
    }

    func testTextoDeCarga() {
        var d = disco(2)
        d.cargada = true
        d.titulo = "Amor"
        d.artista = "CERES"
        d.bpm = 140
        d.tonalidad = 17          // Fa menor
        d.duracion = 362
        var r = disco(1, sonando: true)
        r.tonalidad = 7           // Do menor
        let texto = VigilanteCarga.texto(d, referencia: r, compatibilidad: true)
        XCTAssertTrue(texto.hasPrefix("Disco 2: "), texto)
        XCTAssertTrue(texto.contains("Amor"), texto)
        XCTAssertTrue(texto.contains("140,0 BPM"), texto)
        XCTAssertTrue(texto.contains("Fa menor, 4 A"), texto)
        XCTAssertTrue(texto.contains(Formato.tiempoHablado(362)), texto)
        XCTAssertTrue(texto.hasSuffix("Combina con el Disco 1."), texto)
        XCTAssertFalse(VigilanteCarga.texto(d, referencia: r, compatibilidad: false).contains("Combina"))
    }

    func testCamelot() throws {
        let doMayor = try XCTUnwrap(Tonalidad.camelot(0))
        XCTAssertEqual(doMayor.numero, 8)
        XCTAssertEqual(doMayor.letra, "B")
        let laMenor = try XCTUnwrap(Tonalidad.camelot(1))
        XCTAssertEqual(laMenor.numero, 8)
        XCTAssertEqual(laMenor.letra, "A")
        let solMayor = try XCTUnwrap(Tonalidad.camelot(14))
        XCTAssertEqual(solMayor.numero, 9)
        // Coincide con la lectura de la interfaz de djay en notación Camelot.
        for n in 0..<24 {
            let c = try XCTUnwrap(Tonalidad.camelot(n))
            XCTAssertEqual(Tonalidad.desdeTexto("\(c.numero) \(c.letra)"), n)
        }
        XCTAssertEqual(Tonalidad.relacion(0, 0), .misma)
        XCTAssertEqual(Tonalidad.relacion(0, 1), .relativa)
        XCTAssertEqual(Tonalidad.relacion(0, 14), .vecina)
        XCTAssertEqual(Tonalidad.relacion(0, 2), .choca)
        XCTAssertNil(Tonalidad.relacion(nil, 0))
    }

    // MARK: - Efectos, loops y Neural Mix

    func testEfectosSoloAvisanCambiosConocidos() {
        var v = VigilanteEfectos()
        let c = VigilanteEfectos.Configuracion()
        var d = disco(1)
        XCTAssertTrue(v.revisar([d], configuracion: c).isEmpty, "La primera vez solo toma nota")
        d.loopActivo = true
        d.loopTiempos = 4
        XCTAssertEqual(v.revisar([d], configuracion: c).map(\.texto), ["loop de 4 tiempos"])
        d.loopTiempos = 0.5
        XCTAssertEqual(v.revisar([d], configuracion: c).map(\.texto), ["loop de medio tiempo"])
        d.loopActivo = false
        XCTAssertEqual(v.revisar([d], configuracion: c).map(\.texto), ["loop quitado"])
        // djay envía los efectos y Neural Mix solo al cambiar: lo primero que llega ya es un cambio.
        d.efectos[1] = EfectoDisco(tipo: "Echo", activo: true)
        XCTAssertEqual(v.revisar([d], configuracion: c).map(\.texto), ["Echo activado"])
        d.efectos[1]?.activo = false
        XCTAssertEqual(v.revisar([d], configuracion: c).map(\.texto), ["Echo desactivado"])
        d.efectos[2] = EfectoDisco(tipo: "Flanger", activo: false)
        XCTAssertTrue(v.revisar([d], configuracion: c).isEmpty, "Llega apagado: no hay cambio")
        // Como en djay real: al poner el solo de voces llegan todas las partes a la vez.
        d.partesNeural["vocals"] = ParteNeural(solo: true, silenciada: false)
        d.partesNeural["drums"] = ParteNeural()
        d.partesNeural["bass"] = ParteNeural()
        d.partesNeural["harmonic"] = ParteNeural()
        XCTAssertEqual(v.revisar([d], configuracion: c).map(\.texto), ["solo voces"])
        d.partesNeural["vocals"]?.solo = false
        XCTAssertEqual(v.revisar([d], configuracion: c).map(\.texto), ["sin solo de voces"])
        d.partesNeural["vocals"]?.silenciada = true
        XCTAssertEqual(v.revisar([d], configuracion: c).map(\.texto), ["sin voces"])
        d.partesNeural["vocals"]?.silenciada = false
        XCTAssertEqual(v.revisar([d], configuracion: c).map(\.texto), ["vuelven las voces"])
        d.partesNeural["drums"]?.silenciada = true
        XCTAssertEqual(v.revisar([d], configuracion: c).map(\.texto), ["sin batería"])
    }

    func testEfectosApagados() {
        var v = VigilanteEfectos()
        let c = VigilanteEfectos.Configuracion(loops: false, efectos: false, neural: false)
        var d = disco(1)
        _ = v.revisar([d], configuracion: c)
        d.loopActivo = true
        XCTAssertTrue(v.revisar([d], configuracion: c).isEmpty)
    }

    // MARK: - Cuadre

    func testCuadre() throws {
        var p = disco(1, sonando: true)
        p.bpm = 120
        p.faseCompas = 1.0
        var e = disco(2, sonando: true)
        e.bpm = 120.3
        e.faseCompas = 1.1
        let r = try XCTUnwrap(Cuadre.comparar(entrante: e, principal: p))
        XCTAssertEqual(r.desfaseMs, 50, accuracy: 0.5)
        XCTAssertEqual(r.diferenciaBPM, 0.3, accuracy: 0.0001)
        XCTAssertEqual(r.tiemposCorridos, 0)
        XCTAssertEqual(Cuadre.texto(r, entrante: 2, principal: 1),
                       "Disco 2 contra el Disco 1: 0,30 BPM más rápido, adelantado 50 milisegundos.")
        // Cruzando el final del compás.
        e.faseCompas = 0.02
        p.faseCompas = 3.98
        e.bpm = 120
        let r2 = try XCTUnwrap(Cuadre.comparar(entrante: e, principal: p))
        XCTAssertEqual(r2.desfaseMs, 20, accuracy: 0.5)
        XCTAssertEqual(r2.tiemposCorridos, 0)
        // Un tiempo corrido en el compás, con los tiempos juntos.
        e.faseCompas = 2.0
        p.faseCompas = 1.0
        let r3 = try XCTUnwrap(Cuadre.comparar(entrante: e, principal: p))
        XCTAssertEqual(r3.tiemposCorridos, 1)
        XCTAssertEqual(Cuadre.texto(r3, entrante: 2, principal: 1),
                       "Disco 2 contra el Disco 1: mismo tempo, en fase, corrido 1 tiempo en el compás.")
        // Atrasado.
        e.faseCompas = 0.9
        let r4 = try XCTUnwrap(Cuadre.comparar(entrante: e, principal: p))
        XCTAssertEqual(r4.desfaseMs, -50, accuracy: 0.5)
        e.sonando = false
        XCTAssertNil(Cuadre.comparar(entrante: e, principal: p))
    }

    // MARK: - Ajustes

    @MainActor
    func testAjustesDeMezclaSeGuardan() throws {
        let nombre = "pruebas-mezcla-\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: nombre))
        defer { d.removePersistentDomain(forName: nombre) }
        let a = Ajustes(defaults: d, importarFinishSong: false)
        XCTAssertTrue(a.mezclaAsignaciones.isEmpty)
        XCTAssertTrue(a.alertaSilencio)
        XCTAssertEqual(a.segundosRelevo, 45)
        XCTAssertFalse(a.avisosPorLado)
        let c = ControlMIDI(fuente: "XONE:96", canal: 16, numero: 3)
        a.mezclaAsignaciones[.fader3] = c
        a.mezclaLados[2] = .b
        a.segundosRelevo = 60
        let otra = Ajustes(defaults: d, importarFinishSong: false)
        XCTAssertEqual(otra.mezclaAsignaciones[.fader3], c)
        XCTAssertEqual(otra.mezclaLados[2], .b)
        XCTAssertEqual(otra.segundosRelevo, 60)
        XCTAssertEqual(otra.atajosTeclas[.cuadrar], "F")
        XCTAssertEqual(otra.atajosTeclas[.decirMezcla], "M")
    }

    func testLista() {
        XCTAssertEqual(Formato.lista([]), "")
        XCTAssertEqual(Formato.lista(["a"]), "a")
        XCTAssertEqual(Formato.lista(["a", "b"]), "a y b")
        XCTAssertEqual(Formato.lista(["a", "b", "c"]), "a, b y c")
    }
}
