import Foundation

/// Decide cuándo avisar que una canción está por terminar. No habla: devuelve los avisos.
/// Es lógica pura para poder probarla sin djay.
struct VigilanteFinPista {

    struct Configuracion: Equatable {
        var activo = true
        var primerAviso = 30
        var segundoAvisoActivo = false
        var segundoAviso = 10
        var discos: Set<Int> = [1, 2, 3, 4]
    }

    struct Aviso: Equatable {
        let disco: Int
        let segundos: Int
    }

    private struct Seguimiento {
        var identidad = ""
        var restanteAnterior: Double?
        var primeroArmado = true
        var segundoArmado = true
    }

    private var seguimiento: [Int: Seguimiento] = [:]

    mutating func revisar(_ discos: [EstadoDisco], configuracion c: Configuracion) -> [Aviso] {
        var avisos: [Aviso] = []
        let primero = Double(c.primerAviso)
        let segundoValido = c.segundoAvisoActivo && c.segundoAviso < c.primerAviso && c.segundoAviso > 0
        let segundo = Double(c.segundoAviso)

        for d in discos {
            var s = seguimiento[d.numero] ?? Seguimiento()
            defer { seguimiento[d.numero] = s }

            // Canción nueva: se rearman los dos avisos. Si solo se completó un dato de la misma
            // canción (el artista llegó después), no: se repetiría un aviso ya dicho.
            if s.identidad != d.identidadCancion {
                if d.esLaMismaCancion(que: s.identidad) {
                    s.identidad = d.identidadCancion
                } else {
                    s = Seguimiento(identidad: d.identidadCancion)
                }
            }

            guard let restante = d.restante else {
                s.restanteAnterior = nil
                continue
            }
            defer { s.restanteAnterior = restante }

            // Si la persona vuelve atrás en la canción, los avisos se rearman.
            if restante > primero + 2 { s.primeroArmado = true }
            if restante > segundo + 2 { s.segundoArmado = true }

            guard c.activo, c.discos.contains(d.numero), d.sonando, restante > 0.4 else { continue }

            // Hace falta una lectura anterior de la misma canción (al cargar una canción, la duración
            // nueva puede llegar antes que la posición) y que la canción avance, no que salte atrás.
            guard let anterior = s.restanteAnterior, restante <= anterior + 0.5 else { continue }

            let segundosAhora = max(1, Int(restante.rounded()))
            if segundoValido, s.segundoArmado, restante <= segundo + 0.001 {
                s.segundoArmado = false
                s.primeroArmado = false
                avisos.append(Aviso(disco: d.numero, segundos: segundosAhora))
            } else if s.primeroArmado, restante <= primero + 0.001 {
                s.primeroArmado = false
                avisos.append(Aviso(disco: d.numero, segundos: segundosAhora))
            }
        }
        return avisos
    }
}
