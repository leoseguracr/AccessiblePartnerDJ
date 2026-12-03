#!/usr/bin/env python3
"""Simula a djay Pro 6 enviando OSC, para probar Accessible Partner DJ sin djay.
Disco 1: suena y cruza los 30 segundos restantes. Disco 2: en pausa; a los 3 s se mueve el pitch.
Uso: python3 -I herramientas/simular-djay.py [puerto] [segundos]"""
import socket, struct, sys, time

puerto = int(sys.argv[1]) if len(sys.argv) > 1 else 10001
duracion_prueba = float(sys.argv[2]) if len(sys.argv) > 2 else 8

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

s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
destino = ("127.0.0.1", puerto)
fijos = [
    msg("/djay/turntable1/song/loaded", 1), msg("/djay/turntable1/song/title", "Canci\\303\\263n de prueba"),
    msg("/djay/turntable1/song/artist", "DJ Leo"), msg("/djay/turntable1/song/duration", 70),
    msg("/djay/turntable1/song/bpm", 124), msg("/djay/turntable1/playback/bpm", 124),
    msg("/djay/turntable1/playback/playing", 1), msg("/djay/turntable1/song/key", 1),
    msg("/djay/mixer/turntable1/lineFader", 1),
    msg("/djay/turntable2/song/loaded", 1), msg("/djay/turntable2/song/title", "Segunda"),
    msg("/djay/turntable2/song/duration", 200), msg("/djay/turntable2/song/bpm", 120),
    msg("/djay/turntable2/playback/playing", 0),
]
inicio = time.time()
while time.time() - inicio < duracion_prueba:
    t = time.time() - inicio
    bpm2 = 120 if t < 3 else (120 + min(1, (t - 3) / 0.5) * 2.4)
    # Compás y tiempo a 120 BPM (un compás cada 2 s); secciones de 16 compases desde el compás 21,
    # para oír pronto los cambios, los beeps de frase y la cuenta regresiva.
    t1 = 37 + t
    compas = int(t1 / 2) + 1
    dentro = t1 % 2
    nombres = ["Groove", "Buildup", "Drop", "Breakdown"]
    bloque = max(0, (compas - 21) // 16)
    seccion = nombres[bloque % 4] if compas >= 21 else "Intro"
    siguiente = nombres[(bloque + 1) % 4] if compas >= 21 else "Groove"
    paquete = fijos + [
        msg("/djay/turntable1/playback/bar", float(compas)),
        msg("/djay/turntable1/playback/beat", float(int(dentro / 0.5) + 1)),
        msg("/djay/turntable1/playback/barPhase", dentro * 2),
        msg("/djay/turntable1/playback/segment/type", seccion),
        msg("/djay/turntable1/playback/segment/upcomingType", siguiente),
        msg("/djay/mixer/turntable1/meter", -8.0),
        msg("/djay/turntable1/playback/time", t1),   # quedan 33 al empezar
        msg("/djay/turntable2/playback/time", 10),
        msg("/djay/turntable2/playback/bpm", bpm2),
    ]
    s.sendto(bundle(paquete), destino)
    time.sleep(0.02)
print("simulación terminada")
