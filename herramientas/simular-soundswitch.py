#!/usr/bin/env python3
"""Simula a SoundSwitch para probar el envío OS2L de Accessible Partner DJ sin SoundSwitch.
Se anuncia por Bonjour como «SoundSwitch prueba» (_os2l._tcp) e imprime cada línea que recibe,
con los milisegundos desde la anterior. Ctrl + C para salir.
Uso: python3 -I herramientas/simular-soundswitch.py [puerto]"""
import signal, socket, subprocess, sys, threading, time

# Ctrl + C o la orden de terminar cierran también el anuncio de Bonjour.
def salir(*_): raise KeyboardInterrupt
signal.signal(signal.SIGTERM, salir)
signal.signal(signal.SIGINT, salir)

puerto = int(sys.argv[1]) if len(sys.argv) > 1 else 0
servidor = socket.socket()
servidor.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
servidor.bind(("0.0.0.0", puerto))
servidor.listen(2)
puerto = servidor.getsockname()[1]
anuncio = subprocess.Popen(["dns-sd", "-R", "SoundSwitch prueba", "_os2l._tcp", "local", str(puerto)],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
print(f"SoundSwitch simulado en el puerto {puerto}. Activa en la app «Enviar el ritmo y la mezcla a SoundSwitch».", flush=True)

def atender(conexion, numero):
    print(f"Conexión {numero} abierta", flush=True)
    resto, anterior = b"", time.time()
    while True:
        datos = conexion.recv(65536)
        if not datos:
            break
        resto += datos
        while b"\n" in resto:
            linea, resto = resto.split(b"\n", 1)
            ahora = time.time()
            print(f"+{(ahora - anterior) * 1000:6.1f} ms  {linea.decode(errors='replace')}", flush=True)
            anterior = ahora
    print(f"Conexión {numero} cerrada", flush=True)

try:
    numero = 0
    while True:
        conexion, _ = servidor.accept()
        numero += 1
        threading.Thread(target=atender, args=(conexion, numero), daemon=True).start()
except KeyboardInterrupt:
    pass
finally:
    anuncio.terminate()
    servidor.close()
