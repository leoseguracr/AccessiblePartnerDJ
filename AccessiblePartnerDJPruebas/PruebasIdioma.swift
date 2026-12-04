import XCTest
@testable import Accessible_Partner_DJ

/// El inglés de la app: el paquete trae los dos idiomas, el respaldo es el inglés y cada texto
/// traducido conserva sus marcadores de formato. Las pruebas corren en español (esquema: idioma es).
final class PruebasIdioma: XCTestCase {

    func testPaqueteEnEspanolEInglesConRespaldoEnIngles() {
        let b = Bundle.main
        XCTAssertTrue(b.localizations.contains("es"))
        XCTAssertTrue(b.localizations.contains("en"))
        XCTAssertEqual(b.developmentLocalization, "en", "Una Mac en otro idioma debe ver la app en inglés")
        XCTAssertEqual(Bundle.preferredLocalizations(from: b.localizations, forPreferences: ["fr"]), ["en"])
        XCTAssertEqual(Bundle.preferredLocalizations(from: b.localizations, forPreferences: ["de", "it"]), ["en"])
        XCTAssertEqual(Bundle.preferredLocalizations(from: b.localizations, forPreferences: ["es-CR"]), ["es"])
        XCTAssertEqual(Bundle.preferredLocalizations(from: b.localizations, forPreferences: ["es-MX", "en"]), ["es"])
        XCTAssertTrue(Idioma.esEspanol, "Las pruebas corren con la app en español")
        XCTAssertEqual(Idioma.locale.identifier, "es_CR")
    }

    private func tabla(_ idioma: String) throws -> [String: String] {
        let ruta = try XCTUnwrap(Bundle.main.path(forResource: "Localizable", ofType: "strings",
                                                  inDirectory: nil, forLocalization: idioma))
        return try XCTUnwrap(NSDictionary(contentsOfFile: ruta) as? [String: String])
    }

    private func marcadores(_ texto: String) -> [String] {
        let patron = try? NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|llu|lu|d|u|@|lf|f|\\.\\d+f)")
        let rango = NSRange(texto.startIndex..., in: texto)
        return (patron?.matches(in: texto, range: rango) ?? []).compactMap { Range($0.range, in: texto).map { String(texto[$0]) } }
    }

    func testTraduccionesCompletasConLosMismosMarcadores() throws {
        let es = try tabla("es"), en = try tabla("en")
        XCTAssertGreaterThan(en.count, 500)
        XCTAssertEqual(Set(es.keys), Set(en.keys), "Cada texto en español tiene su versión en inglés")
        for (clave, valor) in en {
            XCTAssertFalse(valor.trimmingCharacters(in: .whitespaces).isEmpty, "Vacío: \(clave)")
            XCTAssertEqual(marcadores(clave), marcadores(valor), "Marcadores distintos: \(clave) => \(valor)")
            // Los espacios del borde importan cuando el texto se pega a otro.
            XCTAssertEqual(clave.hasPrefix(" "), valor.hasPrefix(" "), "Espacio inicial: \(clave)")
            XCTAssertEqual(clave.hasSuffix(" "), valor.hasSuffix(" "), "Espacio final: \(clave)")
        }
        XCTAssertEqual(en["%@ satura."], "%@ is clipping.")
        XCTAssertEqual(en["[disco], quedan [segundos] segundos"], "[deck], [seconds] seconds left")
        XCTAssertEqual(Formato.plantillasOriginales, [es["[disco], quedan [segundos] segundos"], en["[disco], quedan [segundos] segundos"]])
    }

    func testFraseDeFinDePistaConMarcasDeLosDosIdiomas() {
        XCTAssertEqual(Formato.avisoFinPista(plantilla: "[deck], [seconds] seconds left", disco: 2, segundos: 30),
                       "Disco 2, 30 seconds left")
        XCTAssertEqual(Formato.avisoFinPista(plantilla: "[DECK]: [segundos]", disco: 1, segundos: 12), "Disco 1: 12")
        XCTAssertEqual(Formato.plantillaOriginalEspanol, Formato.plantillaFinPista, "En español la frase original no cambia")
    }

    func testNotasYFechaEnEspanol() {
        XCTAssertEqual(Tonalidad.nombre(0), "Do mayor")
        XCTAssertEqual(Tonalidad.nombre(1), "La menor")
        var c = DateComponents()
        c.year = 2026; c.month = 12; c.day = 3; c.hour = 21; c.minute = 30
        let fecha = Calendar(identifier: .gregorian).date(from: c) ?? Date()
        XCTAssertEqual(TextoSet.fecha(fecha), "3 de diciembre de 2026")
    }

    func testEscenasPorOmisionEnElIdiomaActual() {
        let leidas = Ajustes.leerEscenas(["Escena 1", "Scene 2", "Humo y láser", "", "  "])
        XCTAssertEqual(leidas.count, EscenasLuces.cantidad)
        XCTAssertEqual(leidas[0], EscenasLuces.nombrePorOmision(0))
        XCTAssertEqual(leidas[1], EscenasLuces.nombrePorOmision(1))
        XCTAssertEqual(leidas[2], "Humo y láser")
        XCTAssertEqual(leidas[3], EscenasLuces.nombrePorOmision(3))
        XCTAssertEqual(leidas[4], EscenasLuces.nombrePorOmision(4))
        XCTAssertEqual(leidas[7], EscenasLuces.nombrePorOmision(7))
    }

    func testLaFraseOriginalSeGuardaNeutraYSeMuestraEnElIdiomaActual() {
        // Pasar el foco por el campo vuelve a escribir la frase: en inglés no debe quedar guardada en inglés.
        XCTAssertEqual(Formato.plantillaParaGuardar("[deck], [seconds] seconds left"), Formato.plantillaOriginalEspanol)
        XCTAssertEqual(Formato.plantillaParaGuardar(Formato.plantillaFinPista), Formato.plantillaOriginalEspanol)
        XCTAssertEqual(Formato.plantillaParaMostrar("[deck], [seconds] seconds left"), Formato.plantillaFinPista)
        XCTAssertEqual(Formato.plantillaParaMostrar(Formato.plantillaOriginalEspanol), Formato.plantillaFinPista)
        // Una frase propia se guarda y se muestra tal cual.
        XCTAssertEqual(Formato.plantillaParaGuardar("[disco] termina en [segundos]"), "[disco] termina en [segundos]")
        XCTAssertEqual(Formato.plantillaParaMostrar("[deck] ends in [seconds]"), "[deck] ends in [seconds]")
    }
}
