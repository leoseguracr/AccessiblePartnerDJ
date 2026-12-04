# Mensajes OSC de djay Pro 6 para Mac

Lista sacada del propio programa de djay (textos del ejecutable, 3 de diciembre de 2026) y comprobada en parte con una captura real. Todas las direcciones empiezan por `/djay`. N es el número de disco, de 1 a 4.

## Lo que djay manda sin parar

Estos mensajes llegan unas 50 veces por segundo, en un paquete agrupado, aunque nada cambie:

- `/djay/mixer/turntableN/meter`: nivel del disco en dB, como número decimal. Con el disco en silencio vale -300.
- `/djay/turntableN/playback/time`: posición en segundos.
- `/djay/turntableN/playback/bar`, `beat`, `phase` y `barPhase`: compás, tiempo y fases. Solo llegan mientras el disco suena.

## Lo que djay manda solo cuando cambia

Canción y reproducción (ya los usa la app):

- `/djay/turntableN/song/loaded`, `duration`, `bpm`, `key`, `title`, `artist`, `genre` y `album`.
- `/djay/turntableN/playback/playing`, `bpm` y `key`.
- `/djay/turntableN/playback/segment/type` y `segment/upcomingType`.

Loops:

- `/djay/turntableN/loop/active`, `beats`, `inTime` y `outTime`.

Efectos (M es la ranura del efecto):

- `/djay/turntableN/fx/M/type`, `active` y `dryWet`.
- `/djay/turntableN/fx/M/parameterContinuousValue`, `parameterSteppedValue` y `parameterIsStepped`.

Neural Mix (X es la parte: voces, armonía, batería o bajo):

- `/djay/turntableN/neuralmix/X/audibleVolume`, `level`, `mute` y `solo`.
- `/djay/turntableN/neuralmix/eq/...`: el ecualizador de Neural Mix.

Mezcladora interna de djay:

- `/djay/mixer/turntableN/lineFader`: fader del canal.
- `/djay/mixer/turntableN/externalLineFader`: fader de una mezcladora externa conectada a djay por MIDI.
- `/djay/mixer/turntableN/eq/...`: ecualizador del canal.
- `/djay/mixer/turntableN/filter/position` y `filter/type`.
- `/djay/mixer/crossfader`.

## Lo que djay no manda

- El nivel del máster, los auriculares y el CUE (escucha previa).
- Los puntos de cue.
- Saturación como tal: hay que deducirla del nivel de cada disco (`meter`).

## Formatos comprobados con djay real (3 de diciembre de 2026)

- `/djay/mixer/crossfader`: de 0 a 1. 0 es todo al lado A (izquierda).
- `meter`: se mide antes del fader. Con canciones normales la mediana ronda -3 dB, los picos llegan a +2,5 dB y entre 2 y 3 de cada 100 lecturas pasan de 0 dB. Por eso la saturación no se deduce de lecturas sueltas sobre 0 dB.
- Loops: al activar uno llegan `inTime`, `outTime` y `active` como números decimales; `beats` llega después y como texto (por ejemplo "4"). La app calcula el largo con la entrada, la salida y el tempo.
- Neural Mix: las partes llegan en minúsculas y en inglés: `vocals`, `drums`, `bass` y `harmonic`. Cada una manda `audibleVolume`, `solo` y `mute`.
- Los botones de Instant FX no mandan OSC.
- Efectos del panel (`fx/M/...`): al encender o apagar uno llega solo `fx/M/active`, como número decimal (1 o 0). En la prueba no llegó `type`, así que la app no supo el nombre y dijo el número («Disco 1: efecto 1 activado»). Falta ver si djay manda `type` al elegir otro efecto: el selector de efectos no se pudo manejar por Accesibilidad.

## djay Pro 6.0.2: numeración de compases (4 de diciembre de 2026)

djay 6.0.2 trae el ajuste Apariencia, Ondas, Numeración de compases, con las opciones «Por sección» (la de fábrica) y «Continua». Se guarda en `DJWaveformBarNumbersBySection`.

Prueba con djay real, Disco 1 sonando, capturando el OSC en el puerto 10000:

- Con «Por sección», la pantalla de djay vuelve a numerar desde 1 en cada sección, pero `playback/bar` siguió continuo: la sección Buildup empezó en el compás 49 y el OSC siguió en 49, 50, 51.
- Con «Continua», `playback/bar` también continuo (61 a 69).

Conclusión: el ajuste solo cambia lo que se ve en la forma de onda. No afecta las frases, la cuenta regresiva, el arranque del reloj MIDI ni las luces de la app. djay quedó otra vez en «Por sección».

Visto también en esa prueba: con el disco en pausa, djay siguió mandando `playback/time` y `bar` con el valor fijo de la posición, y con 0 en los discos sin reproducir desde que se abrió djay. La app ya distingue si un disco suena por el avance de la posición, así que no le afecta.
