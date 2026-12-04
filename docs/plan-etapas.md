# Accessible Partner DJ: plan por etapas

Sucesora de Finish Song. Es una app de compañía para el DJ: escucha lo que djay Pro 6 envía por OSC y lo convierte en avisos de voz, tonos, reloj MIDI para el hardware y control de luces, todo accesible con VoiceOver.

Decisiones de Leo (2 de diciembre de 2026):

- Nombre: Accessible Partner DJ.
- Se mantiene el aviso de fin de pista.
- Soporta cuatro discos.
- Tendrá todo lo propuesto, por etapas, en orden.
- Control de luces accesible.
- Reloj MIDI por USB hacia hardware externo, en especial la caja de ritmos Behringer RD-6-AM y la próxima Allen & Heath Xone:96, con el tempo sincronizado con djay Pro.
- Deja de ser solo un ícono en la barra de menús: tiene ventana propia, diseño según las guías de Apple e ícono por capas (Icon Composer).

Las etapas se cierran en orden. Ninguna etapa empieza sin cerrar la anterior con su auditoría de estabilidad y su prueba con VoiceOver.

## Etapa 1: la nueva app y la conexión con djay

- App nueva con ventana principal: barra lateral con En vivo, Fin de pista y Tempo; ventana de Ajustes (Comando + coma) con General, Voz y sonido, y Conexión con djay. Ícono opcional en la barra de menús, con un menú estándar.
- Receptor OSC (UDP, puerto configurable, 10000 por omisión) para los cuatro discos y la mezcladora.
- Fin de pista con los datos OSC (duración menos posición), con un segundo aviso opcional. Funciona aunque djay muestre el tiempo transcurrido.
- Respaldo para djay 5: la lectura de la interfaz de Finish Song, solo si la persona la activa.
- Tempo y pitch por disco: aviso al soltar el pitch, con BPM, porcentaje y diferencia con el otro disco que suena; botón y menú para decir los tempos cuando se pidan.
- Salida de voz y tonos por un dispositivo elegido (por ejemplo, los audífonos de monitor), con regreso a la salida del sistema si el dispositivo desaparece.
- Importa los ajustes de Finish Song la primera vez.
- Arranque al iniciar sesión, opcional.

## Etapa 2: frases y secciones, y atajos globales

- Tono y aviso hablado al cambiar de sección (verso, coro, etc.), con el tipo de la sección siguiente.
- Beep cada 8 o 16 compases en el primer tiempo, con cuenta regresiva opcional de cuatro tiempos.
- Atajos de teclado globales configurables: decir tempos, tiempo restante, qué suena.
- Comprobar con canciones reales que los compases coinciden con las frases.

## Etapa 3: reloj MIDI por USB

Decidido con Leo el 2 de diciembre de 2026: general, no solo para la RD-6.

- Reloj MIDI (24 pulsos por negra) a todos los equipos MIDI de hardware conectados, sin mensajes propios de ningún equipo.
- Tempo y compás por Ableton Link, que es más preciso; si djay no tiene Link activado, el tempo sale del disco que más se oye (OSC) y el compás se ajusta al arrancar.
- Atajo global que arranca o detiene los equipos en el siguiente tiempo, compás o frase; otro que los detiene ya.
- Compensación de latencia ajustable (adelantar o atrasar el reloj).
- Hecho: probado con la RD-6 real. Falta la regresión con VoiceOver y la prueba con djay y Link activado.
- La Xone:96 queda para cuando Leo la conecte.

## Etapa 4: ayudas de mezcla

La app funciona en los dos modos de djay, que se eligen en la pantalla Mezcla. Los mensajes de djay están en docs/osc-djay.md.

- Modo interno: djay hace la mezcla, con o sin controladora MIDI. Los faders de djay (o los de la controladora conectada a djay) llegan por OSC y no hay que aprender nada. djay envía la posición de su crossfader pero no a qué lado está asignado cada disco, así que el lado se elige en la app. En este modo la app no escucha ninguna mezcladora por MIDI.
- Modo externo: cada disco de djay sale por su propio canal de una mezcladora, como la Xone:96 de Leo o una Pioneer DJM, y los faders de djay quedan arriba y no cuentan. La app aprende cada fader de la mezcladora por MIDI: se pulsa Aprender, se mueve el fader y queda guardado. En la Xone:96 solo mandan MIDI los faders de los canales 1 a 4 y el crossfader; los faders A y B son analógicos y los interruptores de asignación del crossfader no mandan MIDI, así que el lado de cada disco se elige en la app. La mezcladora no avisa dónde está un fader hasta que se mueve: mientras tanto, la app no da ese disco por cerrado y, al preguntar qué se oye, dice qué falta. Lo que no está documentado de la Xone se medirá cuando Leo la tenga.
- Todas las ayudas se pueden activar o desactivar en la pantalla Mezcla; las que se piden con atajo se pueden dejar sin atajo en Ajustes.
- Al cargar una canción: título, artista, tempo, tonalidad, duración y si la tonalidad combina con el disco que más se oye (rueda de Camelot).
- Alertas de mezcla: silencio en la pista (hay discos sonando pero ninguno se oye por los faders o el crossfader, y se dice cuál de los dos), saturación de un disco y pista por terminar sin otro disco listo.
- Ayuda para cuadrar: un atajo dice si el disco que se prepara va adelantado o atrasado respecto al que más se oye, en milisegundos, y la diferencia de tempo.
- Efectos, loops y Neural Mix anunciados al cambiar.
- Avisos por lado (opcional): la voz de los discos 1 y 3 por la izquierda, la de los discos 2 y 4 por la derecha.

## Etapa 5: luces

Equipo de Leo: SoundSwitch Control One (USB, 2 universos DMX). Investigación y plan en luces-soundswitch.md.

- Hecho (con SoundSwitch simulado):
  - La app habla con SoundSwitch como VirtualDJ por OS2L: cada tiempo del disco que más se oye con su tempo, y qué discos suenan, su nivel en la mezcla y sus loops.
  - Puerto MIDI virtual «Accessible Partner DJ, luces»: 8 escenas con nombre, estrobo, apagón y humo, con atajos globales y aviso por voz.
  - Escenas automáticas según la sección de djay.
  - Pantalla Luces (Comando + 7).
- Regresión con VoiceOver aprobada e instalada (3 de diciembre de 2026).
- Probado con SoundSwitch 2.11.2 real, el Control One y la luz de Leo (3 de diciembre de 2026): la luz cambia con las secciones de djay. SoundSwitch es poco accesible con VoiceOver (detalles en luces-soundswitch.md).
- Reintentos graduales de conexión con SoundSwitch (2 a 30 segundos). Etapa cerrada el 3 de diciembre de 2026.
- Más adelante: la ruta de las canciones para los guiones de SoundSwitch, y DMX directo o interfaces DMX estándar para otros equipos.

## Etapa 6: extras

- Vibración en el Apple Watch o el iPhone en cada frase o primer tiempo. Pospuesta por decisión de Leo (3 de diciembre de 2026): necesita apps propias para iPhone y Apple Watch; si se retoma, empezar por el reloj con avisos de frase y de sección, o probar antes la vibración del mando de PS5.
- Lista del set con horas, para descripciones de YouTube y reels. Decidido con Leo (3 de diciembre de 2026):
  - una canción entra cuando es la que más se oye durante al menos 30 segundos;
  - el set empieza con la primera canción que se oye y termina tras unos minutos sin sonar, o con un botón o un atajo;
  - un archivo de texto por set en la carpeta Música de su Inicio, subcarpeta «Registros AP-DJ», con líneas «00:00 Artista - Título» para los capítulos de YouTube y un desfase ajustable;
  - pantalla «Set» con la lista, «Copiar para YouTube» y abrir la carpeta.
  - Hecha el 3 de diciembre de 2026 (sin commit): pantalla Set (Comando + 8), atajo global «Terminar el set» (Opción + Mayúsculas + Comando + G por omisión), interruptor «Anotar las canciones del set» (activado por omisión). El set termina solo tras 5 minutos sin música y se cierra y se escribe al salir de la app. El archivo se vuelve a escribir con cada canción, así no se pierde si la Mac se apaga. En una mezcla que va y viene, la misma canción no se anota dos veces mientras siga cargada en su disco. Lógica en `Motores/RegistroSet.swift`, archivo en `Motores/GuardadoSets.swift`, simulador en `herramientas/simular-set.py`.
- Inglés además de español. Hecho el 3 de diciembre de 2026 (sin commit): 553 textos y el aviso de red local traducidos; una Mac en español ve la app en español y cualquier otro idioma, en inglés. Números, fechas, notas musicales y la voz por omisión siguen el idioma de la app; la pronunciación de las secciones en español solo se usa con la app en español. La frase de fin de pista acepta las marcas de los dos idiomas ([disco] o [deck], [segundos] o [seconds]). Herramientas en `herramientas/i18n` (ver su LEEME).
- Distribución firmada con Developer ID y notarizada: script en `~/Developer/Distribucion/AccessiblePartnerDJ/construir-pkg.sh` (PKG dentro de DMG, universal, guías y textos del instalador en español e inglés, copia en iCloud Drive, carpeta «Accessible Partner DJ»).
