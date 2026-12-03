import XCTest
@testable import Accessible_Partner_DJ

/// Cálculo del momento del disparo y planificación de los pulsos del reloj MIDI.
final class PruebasReloj: XCTestCase {

    // MARK: - Tiempos que faltan según djay

    func testHastaElSiguienteCompas() {
        let p = PosicionDjay(compas: 5.25, bpm: 120, compasesHastaFrase: nil)
        XCTAssertEqual(CalculoDisparo.tiemposHasta(.compas, djay: p, margen: 0.12, compasesFrase: 8) ?? -1, 3, accuracy: 1e-9)
    }

    func testHastaElSiguienteTiempo() {
        let p = PosicionDjay(compas: 5.30, bpm: 120, compasesHastaFrase: nil)
        XCTAssertEqual(CalculoDisparo.tiemposHasta(.tiempo, djay: p, margen: 0.12, compasesFrase: 8) ?? -1, 0.8, accuracy: 1e-9)
    }

    func testCompasMuyCercaSaltaAlOtro() {
        // Faltan 0,02 tiempos: no alcanza el margen, se dispara en el compás siguiente.
        let p = PosicionDjay(compas: 5.995, bpm: 120, compasesHastaFrase: nil)
        XCTAssertEqual(CalculoDisparo.tiemposHasta(.compas, djay: p, margen: 0.12, compasesFrase: 8) ?? -1, 4.02, accuracy: 1e-9)
    }

    func testHastaLaFrase() {
        let p = PosicionDjay(compas: 14.5, bpm: 128, compasesHastaFrase: 2.5)
        XCTAssertEqual(CalculoDisparo.tiemposHasta(.frase, djay: p, margen: 0.13, compasesFrase: 16) ?? -1, 10, accuracy: 1e-9)
        let cerca = PosicionDjay(compas: 14.99, bpm: 128, compasesHastaFrase: 0.01)
        XCTAssertEqual(CalculoDisparo.tiemposHasta(.frase, djay: cerca, margen: 0.13, compasesFrase: 16) ?? -1, 64.04, accuracy: 1e-9)
        let sinDatos = PosicionDjay(compas: 14.5, bpm: 128, compasesHastaFrase: nil)
        XCTAssertNil(CalculoDisparo.tiemposHasta(.frase, djay: sinDatos, margen: 0.13, compasesFrase: 16))
    }

    // MARK: - Plan con djay en la sesión de Link

    func testFraseConLinkSeAjustaAlCompasDeLink() {
        // djay dice que faltan 2,5 compases (10 tiempos); por el atraso del OSC, Link ya avanzó 0,15.
        let p = PosicionDjay(compas: 14.5, bpm: 128, compasesHastaFrase: 2.5)
        let plan = CalculoDisparo.planear(momento: .frase, orden: .arrancar, tiempoAhora: 1001.15, ahoraMicros: 5_000_000,
                                          tempoLink: 128, compartido: true, djay: p, compasesFrase: 16)
        XCTAssertEqual(plan.tiempo, 1012)
        XCTAssertNil(plan.realinearEn, "Con djay en Link no se toca la línea de tiempo")
        XCTAssertEqual(plan.momento, .frase)
        XCTAssertEqual(plan.compasesFaltantes, 3)
        XCTAssertEqual(plan.pulso, 1012 * 24)
    }

    func testCompasConLink() {
        let plan = CalculoDisparo.planear(momento: .compas, orden: .arrancar, tiempoAhora: 1001.99, ahoraMicros: 0,
                                          tempoLink: 120, compartido: true, djay: nil, compasesFrase: 16)
        XCTAssertEqual(plan.tiempo, 1004)
        XCTAssertEqual(plan.momento, .compas)
        let justo = CalculoDisparo.planear(momento: .compas, orden: .arrancar, tiempoAhora: 1003.95, ahoraMicros: 0,
                                           tempoLink: 120, compartido: true, djay: nil, compasesFrase: 16)
        XCTAssertEqual(justo.tiempo, 1008, "Sin margen suficiente pasa al compás siguiente")
    }

    func testTiempoConLink() {
        let plan = CalculoDisparo.planear(momento: .tiempo, orden: .detener, tiempoAhora: -3.5, ahoraMicros: 0,
                                          tempoLink: 120, compartido: true, djay: nil, compasesFrase: 16)
        XCTAssertEqual(plan.tiempo, -3, "También con tiempos negativos")
    }

    func testFraseSinDatosPasaACompasYLoDice() {
        let p = PosicionDjay(compas: 14.5, bpm: 128, compasesHastaFrase: nil)
        let plan = CalculoDisparo.planear(momento: .frase, orden: .arrancar, tiempoAhora: 1001.0, ahoraMicros: 0,
                                          tempoLink: 128, compartido: true, djay: p, compasesFrase: 16)
        XCTAssertEqual(plan.momento, .compas)
        XCTAssertEqual(plan.tiempo, 1004)
        let aviso = CalculoDisparo.avisoArmado(.arrancar, plan: plan, pedido: .frase)
        XCTAssertTrue(aviso.hasPrefix("Todavía no hubo un cambio de sección"), aviso)
        XCTAssertTrue(aviso.hasSuffix("Arranca en el siguiente compás."), aviso)
    }

    // MARK: - Plan sin otras apps en Link

    func testSoloSeAlineaConElCompasDeDjay() {
        // djay está a mitad del compás 5 (faltan 2 tiempos = 1 segundo a 120 BPM).
        let p = PosicionDjay(compas: 5.5, bpm: 120, compasesHastaFrase: nil)
        let plan = CalculoDisparo.planear(momento: .compas, orden: .arrancar, tiempoAhora: 10.3, ahoraMicros: 7_000_000,
                                          tempoLink: 120, compartido: false, djay: p, compasesFrase: 16)
        XCTAssertEqual(plan.tiempo, 16, "Un múltiplo de 4 de la línea propia")
        XCTAssertEqual(plan.realinearEn, 8_000_000, "Y ese tiempo cae justo en el compás de djay")
    }

    func testSoloAlDetenerNoSeMueveLaLinea() {
        let p = PosicionDjay(compas: 5.5, bpm: 120, compasesHastaFrase: nil)
        let plan = CalculoDisparo.planear(momento: .compas, orden: .detener, tiempoAhora: 10.3, ahoraMicros: 7_000_000,
                                          tempoLink: 120, compartido: false, djay: p, compasesFrase: 16)
        XCTAssertNil(plan.realinearEn, "Los equipos están en marcha: mover la línea los desfasaría")
        XCTAssertEqual(plan.tiempo, 12)
    }

    func testAvisos() {
        let frase = PlanDisparo(tiempo: 16, realinearEn: nil, momento: .frase, tiemposFaltantes: 9)
        XCTAssertEqual(CalculoDisparo.avisoArmado(.arrancar, plan: frase, pedido: .frase), "Arranca en la próxima frase, en 3 compases.")
        let cerca = PlanDisparo(tiempo: 16, realinearEn: nil, momento: .frase, tiemposFaltantes: 2)
        XCTAssertEqual(CalculoDisparo.avisoArmado(.detener, plan: cerca, pedido: .frase), "Se detiene en la próxima frase, en el siguiente compás.")
        let tiempo = PlanDisparo(tiempo: 16, realinearEn: nil, momento: .tiempo, tiemposFaltantes: 0.5)
        XCTAssertEqual(CalculoDisparo.avisoArmado(.arrancar, plan: tiempo, pedido: .tiempo), "Arranca en el siguiente tiempo.")
    }

    // MARK: - Pulsos

    /// 120 BPM: un tiempo cada 500 000 microsegundos; un pulso cada 20 833.
    private func tiempoEn(_ t: Int64) -> Double { Double(t) / 500_000 }
    private func microsEn(_ b: Double) -> Int64 { Int64((b * 500_000).rounded()) }

    func testPulsosSinRepetirNiSaltar() {
        let a = PlanificadorPulsos.planear(desde: 0, hasta: 100_000, ultimo: nil, tiempoEn: tiempoEn, microsEn: microsEn,
                                           disparo: nil, enMarcha: false)
        XCTAssertEqual(a.pulsos.map(\.micros), [0, 20_833, 41_667, 62_500, 83_333])
        XCTAssertTrue(a.pulsos.allSatisfy { $0.mensajes == [0xF8] })
        let b = PlanificadorPulsos.planear(desde: 90_000, hasta: 200_000, ultimo: a.ultimo, tiempoEn: tiempoEn, microsEn: microsEn,
                                           disparo: nil, enMarcha: false)
        XCTAssertEqual(b.pulsos.map(\.micros), [104_167, 125_000, 145_833, 166_667, 187_500])
        let c = PlanificadorPulsos.planear(desde: 195_000, hasta: 200_000, ultimo: b.ultimo, tiempoEn: tiempoEn, microsEn: microsEn,
                                           disparo: nil, enMarcha: false)
        XCTAssertTrue(c.pulsos.isEmpty, "Nada nuevo en la ventana")
        XCTAssertEqual(c.ultimo, 187_500)
    }

    func testArranqueEnElPulsoExacto() {
        let r = PlanificadorPulsos.planear(desde: 480_000, hasta: 530_000, ultimo: 479_167, tiempoEn: tiempoEn, microsEn: microsEn,
                                           disparo: (.arrancar, 24), enMarcha: false)
        XCTAssertEqual(r.pulsos.map(\.micros), [500_000, 520_833])
        XCTAssertEqual(r.pulsos.first?.mensajes, [0xFA, 0xF8], "Start justo antes del pulso del primer tiempo")
        XCTAssertEqual(r.disparado, .arrancar)
        XCTAssertEqual(r.pulsos.dropFirst().first?.mensajes, [0xF8])
    }

    func testArranqueYaEnMarchaNoRepiteStart() {
        let r = PlanificadorPulsos.planear(desde: 480_000, hasta: 520_000, ultimo: 479_167, tiempoEn: tiempoEn, microsEn: microsEn,
                                           disparo: (.arrancar, 24), enMarcha: true)
        XCTAssertEqual(r.pulsos.first?.mensajes, [0xF8])
        XCTAssertEqual(r.disparado, .arrancar)
    }

    func testDetener() {
        let r = PlanificadorPulsos.planear(desde: 480_000, hasta: 520_000, ultimo: 479_167, tiempoEn: tiempoEn, microsEn: microsEn,
                                           disparo: (.detener, 24), enMarcha: true)
        XCTAssertEqual(r.pulsos.first?.mensajes, [0xFC, 0xF8])
        XCTAssertEqual(r.disparado, .detener)
    }

    func testDisparoAtrasadoSaleEnElSiguientePulso() {
        let r = PlanificadorPulsos.planear(desde: 480_000, hasta: 520_000, ultimo: 479_167, tiempoEn: tiempoEn, microsEn: microsEn,
                                           disparo: (.arrancar, 10), enMarcha: false)
        XCTAssertEqual(r.pulsos.first?.mensajes, [0xFA, 0xF8])
        XCTAssertEqual(r.pulsos.count(where: { $0.mensajes.contains(0xFA) }), 1, "Un solo Start")
    }

    func testLineaDeTiempoMovidaNoDuplicaPulsos() {
        // La línea se corre 10 ms: no deben salir dos pulsos casi juntos ni pulsos ya pasados.
        let corrida: (Int64) -> Double = { Double($0 - 10_000) / 500_000 }
        let corridaMicros: (Double) -> Int64 = { Int64(($0 * 500_000).rounded()) + 10_000 }
        let r = PlanificadorPulsos.planear(desde: 90_000, hasta: 200_000, ultimo: 83_333, tiempoEn: corrida, microsEn: corridaMicros,
                                           disparo: nil, enMarcha: false)
        let horas = r.pulsos.map(\.micros)
        XCTAssertFalse(horas.isEmpty)
        XCTAssertTrue(horas.allSatisfy { $0 >= 90_000 })
        XCTAssertEqual(horas, horas.sorted())
        for (x, y) in zip(horas, horas.dropFirst()) { XCTAssertGreaterThan(y - x, 15_000) }
    }

    func testTrasUnaPausaNoHayRafaga() {
        let r = PlanificadorPulsos.planear(desde: 1_000_000, hasta: 1_020_000, ultimo: 0, tiempoEn: tiempoEn, microsEn: microsEn,
                                           disparo: nil, enMarcha: false)
        XCTAssertEqual(r.pulsos.map(\.micros), [1_000_000], "Los pulsos perdidos no se mandan de golpe")
    }

    func testPalabraUMP() {
        XCTAssertEqual(MotorReloj.palabraUMP(0xF8), 0x10F8_0000)
        XCTAssertEqual(MotorReloj.palabraUMP(0xFA), 0x10FA_0000)
        XCTAssertEqual(MotorReloj.palabraUMP(0xFC), 0x10FC_0000)
    }
}

/// Cuándo la app entra a la sesión de Ableton Link y cuándo sale, para no imponerle su tempo a djay.
final class PruebasGuardiaLink: XCTestCase {

    /// Anuncios cada 250 ms (como los de Link) entre dos horas.
    private func anunciar(_ g: inout GuardiaLink, desde a: Double, hasta b: Double) {
        var t = a
        while t <= b + 1e-9 {
            g.anuncio(en: t)
            t += 0.25
        }
    }

    func testSinOtraAppSoloEscucha() {
        var g = GuardiaLink()
        XCTAssertEqual(g.revisar(en: 0, quiere: true, pares: 0), .escuchando)
        XCTAssertEqual(g.revisar(en: 30, quiere: true, pares: 0), .escuchando)
    }

    func testEntraTrasUnRatoDeAnunciosSeguidos() {
        var g = GuardiaLink()
        _ = g.revisar(en: 0, quiere: true, pares: 0)
        anunciar(&g, desde: 10, hasta: 11.25)
        XCTAssertEqual(g.revisar(en: 11.3, quiere: true, pares: 0), .escuchando, "Todavía no pasó la espera")
        anunciar(&g, desde: 11.5, hasta: 11.5)
        XCTAssertEqual(g.revisar(en: 11.55, quiere: true, pares: 0), .conectado)
    }

    func testUnAnuncioSueltoNoBasta() {
        // Por ejemplo, el último anuncio de la propia app justo al salir.
        var g = GuardiaLink()
        _ = g.revisar(en: 0, quiere: true, pares: 0)
        g.anuncio(en: 1)
        for t in stride(from: 1.0, through: 10, by: 0.1) {
            XCTAssertEqual(g.revisar(en: t, quiere: true, pares: 0), .escuchando)
        }
    }

    func testUnHuecoReiniciaLaEspera() {
        var g = GuardiaLink()
        _ = g.revisar(en: 0, quiere: true, pares: 0)
        anunciar(&g, desde: 1, hasta: 2)
        anunciar(&g, desde: 3.5, hasta: 4.5)
        XCTAssertEqual(g.revisar(en: 4.5, quiere: true, pares: 0), .escuchando)
        anunciar(&g, desde: 4.75, hasta: 5)
        XCTAssertEqual(g.revisar(en: 5, quiere: true, pares: 0), .conectado)
    }

    func testAnunciosViejosNoHacenEntrar() {
        var g = GuardiaLink()
        _ = g.revisar(en: 0, quiere: true, pares: 0)
        anunciar(&g, desde: 1, hasta: 3)
        XCTAssertEqual(g.revisar(en: 4.5, quiere: true, pares: 0), .escuchando, "La otra app ya se fue")
    }

    func testSaleSiLaOtraAppSeVa() {
        var g = GuardiaLink()
        _ = g.revisar(en: 0, quiere: true, pares: 0)
        anunciar(&g, desde: 1, hasta: 3)
        XCTAssertEqual(g.revisar(en: 3, quiere: true, pares: 0), .conectado)
        XCTAssertEqual(g.revisar(en: 3.5, quiere: true, pares: 1), .conectado)
        XCTAssertEqual(g.revisar(en: 60, quiere: true, pares: 1), .conectado)
        XCTAssertEqual(g.revisar(en: 60.1, quiere: true, pares: 0), .escuchando, "Sale enseguida")
        XCTAssertNil(g.primerAnuncio)
        XCTAssertEqual(g.revisar(en: 61, quiere: true, pares: 0), .escuchando)
    }

    func testSiNoEncuentraALaOtraAppSaleTrasLaBusqueda() {
        var g = GuardiaLink()
        _ = g.revisar(en: 0, quiere: true, pares: 0)
        anunciar(&g, desde: 1, hasta: 3)
        XCTAssertEqual(g.revisar(en: 3, quiere: true, pares: 0), .conectado)
        XCTAssertEqual(g.revisar(en: 6.9, quiere: true, pares: 0), .conectado)
        XCTAssertEqual(g.revisar(en: 7.0, quiere: true, pares: 0), .escuchando)
    }

    func testApagarElAjusteSaleDeLink() {
        var g = GuardiaLink()
        _ = g.revisar(en: 0, quiere: true, pares: 0)
        anunciar(&g, desde: 1, hasta: 3)
        XCTAssertEqual(g.revisar(en: 3, quiere: true, pares: 1), .conectado)
        XCTAssertEqual(g.revisar(en: 4, quiere: false, pares: 1), .apagado)
        XCTAssertEqual(g.revisar(en: 5, quiere: true, pares: 0), .escuchando, "Al volver a activarlo espera de nuevo")
    }

    func testReconoceLosAnunciosDeLink() {
        let cabecera = Array("_asdp_v".utf8) + [1]
        XCTAssertTrue(VigiaLink.esAnuncio(cabecera + [1, 5, 0, 0]), "Anuncio de vida")
        XCTAssertTrue(VigiaLink.esAnuncio(cabecera + [2, 5, 0, 0]), "Respuesta")
        XCTAssertFalse(VigiaLink.esAnuncio(cabecera + [3, 0, 0, 0]), "La despedida no cuenta")
        XCTAssertFalse(VigiaLink.esAnuncio(cabecera), "Sin tipo")
        XCTAssertFalse(VigiaLink.esAnuncio(Array("_asdp_v".utf8) + [2, 1]), "Otra versión")
        XCTAssertFalse(VigiaLink.esAnuncio([UInt8]()))
    }
}
