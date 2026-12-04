import Foundation

/// Guarda cada set como texto en Música, carpeta «Registros AP-DJ». Escribe en una cola aparte para
/// no frenar el ciclo de la app; las escrituras salen en orden, así la última siempre gana.
final class GuardadoSets: Sendable {

    static let nombreCarpeta = "Registros AP-DJ"

    let carpeta: URL
    private let cola = DispatchQueue(label: "com.leosegura.AccessiblePartnerDJ.sets", qos: .utility)

    init(carpeta: URL = GuardadoSets.carpetaPorOmision()) {
        self.carpeta = carpeta
    }

    /// ~/Music/Registros AP-DJ (la carpeta Música de la persona).
    static func carpetaPorOmision() -> URL {
        let musica = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music", isDirectory: true)
        return musica.appendingPathComponent(nombreCarpeta, isDirectory: true)
    }

    /// Un nombre que todavía no existe en la carpeta ni se usó en esta sesión: «Set …, 21.30 (2).txt».
    func nombreLibre(_ deseado: String, ocupados: Set<String>) -> String {
        let base = (deseado as NSString).deletingPathExtension
        let ext = (deseado as NSString).pathExtension
        var nombre = deseado
        var n = 2
        while ocupados.contains(nombre) || existe(nombre), n < 1_000 {
            nombre = "\(base) (\(n))" + (ext.isEmpty ? "" : ".\(ext)")
            n += 1
        }
        return nombre
    }

    /// Escribe el set en segundo plano. `alTerminar` recibe el error, o nil si salió bien.
    func guardar(_ set: SetDJ, alTerminar: @escaping @Sendable (String?) -> Void) {
        cola.async { [carpeta] in
            alTerminar(Self.escribir(set, en: carpeta))
        }
    }

    /// Escribe el set y espera a que termine (al cerrar la app). Devuelve el error, o nil.
    @discardableResult
    func guardarYa(_ set: SetDJ) -> String? {
        cola.sync { Self.escribir(set, en: carpeta) }
    }

    /// Crea la carpeta si falta. Devuelve el error, o nil.
    @discardableResult
    func crearCarpeta() -> String? {
        do {
            try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
            return nil
        } catch {
            return String(localized: "No se pudo crear la carpeta \(Self.nombreCarpeta) en Música: \(error.localizedDescription)")
        }
    }

    private func existe(_ nombre: String) -> Bool {
        FileManager.default.fileExists(atPath: carpeta.appendingPathComponent(nombre).path)
    }

    private static func escribir(_ set: SetDJ, en carpeta: URL) -> String? {
        guard !set.archivo.isEmpty, !set.archivo.contains("/") else {
            return String(localized: "El set no tiene un nombre de archivo válido.")
        }
        do {
            try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
            let destino = carpeta.appendingPathComponent(set.archivo)
            try Data(TextoSet.archivo(set).utf8).write(to: destino, options: .atomic)
            return nil
        } catch {
            return String(localized: "No se pudo guardar el set en Música, \(nombreCarpeta): \(error.localizedDescription)")
        }
    }
}
