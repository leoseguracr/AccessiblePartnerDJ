#!/usr/bin/env python3
"""Simula un set corto de djay Pro por OSC, para probar la lista del set sin djay ni sonido.
Tres canciones: A en el Disco 1; luego entra B en el Disco 2 (A baja y se detiene);
luego C en el Disco 1 (B baja y se detiene). Al final, todo en pausa.
Esperado: A en 00:00, B cerca de 00:52 y C cerca de 01:42 (el disco principal cambia tras
superar al otro por 3 dB durante 1,5 s, más el suavizado del nivel).
Del segundo 20 al 45, B suena bajito (solo en los audífonos) y no debe anotarse antes de tiempo.
Uso: python3 -I herramientas/simular-set.py [puerto] [segundos en pausa al final]"""
import socket, struct, sys, time

puerto = int(sys.argv[1]) if len(sys.argv) > 1 else 10001
pausa_final = float(sys.argv[2]) if len(sys.argv) > 2 else 10

def cadena(s):
    b = s.encode() + b"\0"
    return b + b"\0" * ((4 - len(b) % 4) % 4)

def msg(direccion, valor):
    if isinstance(valor, str):
        return cadena(direccion) + cadena(",s") + cadena(valor)
    return cadena(direccion) + cadena(",f") + struct.pack(">f", float(valor))

def bundle(mensajes):
    d = cadena("#bundle") + b"\0" * 8
    for m in mensajes:
        d += struct.pack(">i", len(m)) + m
    return d

CANCIONES = {
    "A": ("Primera canción", "DJ Prueba", 300, 124, 0),
    "B": ("Segunda canción", "Artista Dos", 280, 126, 3),
    "C": ("Tercera canción", "Artista Tres", 260, 128, 5),
}

def cancion(n, clave):
    titulo, artista, dur, bpm, key = CANCIONES[clave]
    p = f"/djay/turntable{n}"
    return [msg(f"{p}/song/loaded", 1), msg(f"{p}/song/title", titulo), msg(f"{p}/song/artist", artista),
            msg(f"{p}/song/duration", dur), msg(f"{p}/song/bpm", bpm), msg(f"{p}/playback/bpm", bpm),
            msg(f"{p}/song/key", key), msg(f"/djay/mixer/turntable{n}/lineFader", 1)]

def estado(t):
    """(canción del disco 1, suena, nivel), (canción del disco 2, suena, nivel)."""
    if t < 50:
        # 20-25 s: B suena bajito en los audífonos; A sigue arriba.
        return ("A", True, -8), ("B", 20 <= t, -60 if t < 45 else -30)
    if t < 60:
        return ("A", True, -30), ("B", True, -8)
    if t < 70:
        return ("A", False, -60), ("B", True, -8)
    if t < 100:
        return ("C", False, -60), ("B", True, -8)
    if t < 110:
        return ("C", True, -8), ("B", True, -30)
    if t < 150:
        return ("C", True, -8), ("B", False, -60)
    return ("C", False, -60), ("B", False, -60)

s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
destino = ("127.0.0.1", puerto)
inicio = time.time()
tiempos = {1: 0.0, 2: 0.0}
anterior = {1: None, 2: None}
ultimo = inicio
total = 150 + pausa_final
while time.time() - inicio < total:
    ahora = time.time()
    t, dt = ahora - inicio, ahora - ultimo
    ultimo = ahora
    paquete = []
    for n, (clave, suena, nivel) in zip((1, 2), estado(t)):
        if clave != anterior[n]:
            tiempos[n] = 0.0
            anterior[n] = clave
        if suena:
            tiempos[n] += dt
        paquete += cancion(n, clave) + [
            msg(f"/djay/turntable{n}/playback/time", tiempos[n]),
            msg(f"/djay/mixer/turntable{n}/meter", nivel),
        ]
    s.sendto(bundle(paquete), destino)
    time.sleep(0.03)
print("simulación terminada")
