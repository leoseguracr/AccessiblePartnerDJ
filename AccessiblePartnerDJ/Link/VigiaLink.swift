import Darwin
import Foundation

/// En qué punto está la app respecto a la sesión de Ableton Link.
enum FaseLink: Sendable, Equatable {
    /// El ajuste de Link está apagado.
    case apagado
    /// La app no está en Link: solo oye si otras apps lo usan.
    case escuchando
    /// La app está en la sesión de Link.
    case conectado
}

/// Decide cuándo la app entra a la sesión de Link y cuándo sale. Puro, para poder probarlo.
///
/// Por qué: cuando dos sesiones de Link se encuentran, gana la más antigua y la otra app adopta
/// su tempo y su compás. Si la app estuviera sola en Link desde antes, al activar Link en djay
/// djay tomaría el tempo de la app (pasó en las pruebas: el Disco 1 bajó de 140 a 120 BPM).
/// Por eso la app espera fuera de Link, oyendo los anuncios, y entra solo cuando otra app lleva
/// un rato en la sesión: así la sesión de la app siempre es la más nueva y nunca manda.
/// Si las otras apps se van, la app sale enseguida y vuelve a esperar.
struct GuardiaLink: Sendable, Equatable {
    /// Sin anuncios por más de esto, la otra app ya no está (Link anuncia cada 250 ms).
    static let hueco: Double = 1.0
    /// Anuncios seguidos durante al menos esto antes de entrar. Link considera iguales dos
    /// sesiones con menos de medio segundo de diferencia; esto deja la de la otra app más antigua.
    static let espera: Double = 1.5
    /// Al entrar, tiempo para encontrar a la otra app en la sesión antes de rendirse y salir.
    static let busqueda: Double = 4.0

    private(set) var fase: FaseLink = .apagado
    private(set) var primerAnuncio: Double?
    private(set) var ultimoAnuncio: Double?
    private(set) var entrada: Double?
    private(set) var tuvoPares = false

    /// Llegó un anuncio de una app con Link (hora en segundos, reloj monótono).
    mutating func anuncio(en t: Double) {
        if let u = ultimoAnuncio, t - u <= Self.hueco, t >= u {
            // Sigue la misma racha de anuncios.
        } else {
            primerAnuncio = t
        }
        ultimoAnuncio = t
    }

    /// Revisa la situación y devuelve la fase nueva.
    /// - Parameters:
    ///   - quiere: el ajuste de Link está activado.
    ///   - pares: apps que Link ve en la sesión (solo cuenta en `.conectado`).
    mutating func revisar(en t: Double, quiere: Bool, pares: Int) -> FaseLink {
        guard quiere else {
            fase = .apagado
            olvidar()
            return fase
        }
        switch fase {
        case .apagado:
            fase = .escuchando
            olvidar()
            entrarSiHayOtraApp(en: t)
        case .escuchando:
            entrarSiHayOtraApp(en: t)
        case .conectado:
            if pares > 0 {
                tuvoPares = true
            } else if tuvoPares || t - (entrada ?? t) >= Self.busqueda {
                fase = .escuchando
                olvidar()
            }
        }
        return fase
    }

    private mutating func entrarSiHayOtraApp(en t: Double) {
        guard let p = primerAnuncio, let u = ultimoAnuncio,
              t - u <= Self.hueco, t - p >= Self.espera else { return }
        fase = .conectado
        entrada = t
        tuvoPares = false
    }

    private mutating func olvidar() {
        primerAnuncio = nil
        ultimoAnuncio = nil
        entrada = nil
        tuvoPares = false
    }
}

/// Oye, sin unirse a la sesión, los anuncios que las apps con Ableton Link envían por la red
/// (multidifusión 224.76.78.75, puerto 20808), incluidas las de esta misma Mac.
///
/// `@unchecked Sendable`: el descriptor y la fuente solo se tocan en `cola`, que también recibe
/// los anuncios. Se crea con `abrir` y se cierra con `cerrar`, ambos llamados en `cola`.
final class VigiaLink: @unchecked Sendable {

    static let grupo = "224.76.78.75"
    static let puerto: UInt16 = 20808
    /// Cabecera de los mensajes de descubrimiento de Link, versión 1.
    static let cabecera: [UInt8] = Array("_asdp_v".utf8) + [1]

    enum Fallo: Error, Equatable {
        case socket(Int32), opcion(Int32), enlace(Int32), grupo
    }

    private let descriptor: Int32
    private let fuente: DispatchSourceRead

    private init(descriptor: Int32, fuente: DispatchSourceRead) {
        self.descriptor = descriptor
        self.fuente = fuente
    }

    /// Abre la escucha. `alAnunciar` se llama en `cola` con cada anuncio de vida de otra app.
    static func abrir(cola: DispatchQueue, alAnunciar: @escaping @Sendable () -> Void) -> Result<VigiaLink, Fallo> {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return .failure(.socket(errno)) }
        var si: Int32 = 1
        let largo = socklen_t(MemoryLayout<Int32>.size)
        guard setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &si, largo) == 0,
              setsockopt(fd, SOL_SOCKET, SO_REUSEPORT, &si, largo) == 0 else {
            let e = errno
            close(fd)
            return .failure(.opcion(e))
        }
        let banderas = fcntl(fd, F_GETFL)
        if banderas >= 0 { _ = fcntl(fd, F_SETFL, banderas | O_NONBLOCK) }

        var dir = sockaddr_in()
        dir.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        dir.sin_family = sa_family_t(AF_INET)
        dir.sin_port = puerto.bigEndian
        dir.sin_addr = in_addr(s_addr: INADDR_ANY)
        let enlazado = withUnsafePointer(to: &dir) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard enlazado == 0 else {
            let e = errno
            close(fd)
            return .failure(.enlace(e))
        }

        // Antes de crear la fuente: una fuente que se suelta sin activarse cierra la app.
        guard unirse(fd) > 0 else {
            close(fd)
            return .failure(.grupo)
        }
        let fuente = DispatchSource.makeReadSource(fileDescriptor: fd, queue: cola)
        let vigia = VigiaLink(descriptor: fd, fuente: fuente)
        fuente.setEventHandler { [fd] in
            var memoria = [UInt8](repeating: 0, count: 64)
            while true {
                let n = memoria.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, 0) }
                if n <= 0 { break }
                if esAnuncio(memoria.prefix(n)) { alAnunciar() }
            }
        }
        fuente.setCancelHandler { [fd] in close(fd) }
        fuente.resume()
        return .success(vigia)
    }

    /// Se une al grupo de Link en cada interfaz IPv4 activa (la de esta Mac siempre).
    /// Se puede repetir: así entra también a las redes que aparecen después. Devuelve en cuántas
    /// interfaces está.
    @discardableResult
    func unirse() -> Int { Self.unirse(descriptor) }

    private static func unirse(_ descriptor: Int32) -> Int {
        var lista: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&lista) == 0, let primera = lista else { return 0 }
        defer { freeifaddrs(lista) }
        var unidas = 0
        var actual: UnsafeMutablePointer<ifaddrs>? = primera
        while let i = actual {
            actual = i.pointee.ifa_next
            let banderas = Int32(i.pointee.ifa_flags)
            guard let a = i.pointee.ifa_addr, a.pointee.sa_family == sa_family_t(AF_INET),
                  banderas & IFF_UP != 0, banderas & IFF_MULTICAST != 0 else { continue }
            let interfaz = a.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            var pedido = ip_mreq(imr_multiaddr: in_addr(s_addr: inet_addr(grupo)), imr_interface: interfaz)
            let r = setsockopt(descriptor, IPPROTO_IP, IP_ADD_MEMBERSHIP, &pedido, socklen_t(MemoryLayout<ip_mreq>.size))
            // EADDRINUSE: ya estaba unida a esa interfaz.
            if r == 0 || errno == EADDRINUSE { unidas += 1 }
        }
        return unidas
    }

    func cerrar() {
        fuente.cancel()
    }

    deinit {
        // Por si nadie la cerró: cancelar dos veces no hace nada, y así el descriptor se cierra.
        fuente.cancel()
    }

    /// Un anuncio de vida (o la respuesta a uno) de una app con Link. La despedida no cuenta.
    static func esAnuncio<C: Collection>(_ bytes: C) -> Bool where C.Element == UInt8 {
        guard bytes.count > cabecera.count, bytes.prefix(cabecera.count).elementsEqual(cabecera) else { return false }
        let tipo = bytes[bytes.index(bytes.startIndex, offsetBy: cabecera.count)]
        return tipo == 1 || tipo == 2
    }
}
