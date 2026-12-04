# Etapa 5: luces con el SoundSwitch Control One

Investigación del 3 de diciembre de 2026. El controlador de luces de Leo es un SoundSwitch Control One. Lo que dice "sin confirmar" falta comprobarlo con el equipo.

## El equipo

- Dos salidas DMX de 3 pines (dos universos, 1024 canales), refresco de 37 Hz, alimentado por USB.
- Por USB es un equipo compuesto: interfaz DMX más una interfaz MIDI para sus pads, botones y luces. Su protocolo DMX es propio de SoundSwitch: no es un Enttec ni un DMX estándar por USB.
- Lo maneja el programa SoundSwitch. Sin computadora solo funciona conectado a equipos Engine DJ (Denon, Numark), que Leo no usa con djay.
- Precio del programa (época de SoundSwitch 2.0, sin confirmar hoy): 7,99 dólares al mes, 79,99 al año o licencia permanente de la versión 2 por 199,99. El Control One trae unos meses gratis.
- Una página de soporte de inMusic dice que en Mac funciona con Rosetta (programa para Intel). Sin confirmar en la versión actual. Riesgo: Apple va a limitar Rosetta después de macOS 27.
- No se encontró nada sobre su accesibilidad con VoiceOver. Hay que probarla.

## Lo que hay con djay

- SoundSwitch no tiene integración con djay. Su soporte dice que con djay solo sincroniza por Ableton Link o detectando el tempo, y así solo funcionan los Autoloops, sin los guiones de luces por canción.
- En el foro de Algoriddim apareció hoy un puente casero djay 6 a SoundSwitch por Link (Carabiner), sin código publicado.

## Cómo puede integrarlo la app

1. OS2L hacia SoundSwitch (la parte principal). OS2L es un protocolo abierto: SoundSwitch se anuncia por Bonjour como `_os2l._tcp` y recibe mensajes JSON por TCP, uno por línea. SoundSwitch lo usa para VirtualDJ. La app hablaría como VirtualDJ con lo que ya sabe de djay por OSC:
   - cada tiempo con su número y el tempo: `{"evt":"beat","change":false,"pos":42,"bpm":128.0}`; las luces cambian en los compases y frases reales;
   - qué discos suenan, el fader de cada uno y el crossfader, en modo interno o externo (lo de la etapa 4), para que SoundSwitch siga al disco que más se oye;
   - loops.
   El proyecto rkbx_os2l (Rekordbox a SoundSwitch, GitHub) muestra el formato que usa VirtualDJ (mensajes `subscribed` con disparadores como `deck 1 get_bpm`, `deck 1 level`, `crossfader`). Hay que comprobarlo con SoundSwitch real.
2. MIDI hacia SoundSwitch: la app crea su propio puerto MIDI virtual para disparar escenas fijas (Static Looks), bancos de Autoloops y efectos de encima (estrobo, apagón, humo) por nombre, con atajos globales y confirmación por voz. También en automático, por ejemplo con la sección de djay (estrobo en el drop, banco lento en el breakdown).
3. Ableton Link: la app ya está en Link con djay; SoundSwitch también lo acepta. Sirve de respaldo sin programar nada.
4. Más adelante: DMX directo sin SoundSwitch. El Control One usa un protocolo propio (solo hay un complemento para Windows, en alfa); sería más sencillo sumar interfaces DMX estándar (Enttec y similares) para otros equipos.

## Lo hecho (3 de diciembre de 2026)

- Puntos 1 y 2 hechos y probados con un SoundSwitch simulado (detalles en estabilidad.md).
- La app hace de VirtualDJ:
  - en SoundSwitch hay que elegir la entrada VirtualDJ con conexión automática y desactivar la mezcladora externa;
  - djay no envía la ruta de las canciones, así que SoundSwitch seguirá el ritmo con Autoloops y no con los guiones de cada canción.
- El reloj MIDI de la etapa 3 no se manda a los equipos cuyo nombre tiene «SoundSwitch» o «Control One».

## Lo que falta para empezar

- Conectar el Control One a la Mac Studio (hoy no está conectado).
- Instalar y activar SoundSwitch con la cuenta de Leo (no está instalado).
- Comprobar con VoiceOver qué partes de SoundSwitch se pueden usar.

## Fuentes

- Especificaciones: https://www.thomannmusic.com/soundswitch_control_one.htm
- SoundSwitch y djay: https://support.soundswitch.com/en/support/solutions/articles/69000847104-soundswitch-dj-software-compatibility-with-soundswitch
- Link con SoundSwitch: https://support.soundswitch.com/en/support/solutions/articles/69000847102-soundswitch-utilizing-ableton-link-with-soundswitch
- VirtualDJ y OS2L: https://support.soundswitch.com/en/support/solutions/articles/69000843900-soundswitch-virtual-dj-performance-mode-troubleshooting
- Especificación OS2L: https://os2l.org/
- Rekordbox a SoundSwitch por OS2L: https://github.com/fjel/rkbx_os2l
- Control One con QLC+ (Windows): https://github.com/jloops412/qlcplus-soundswitch-integration
- MIDI de VirtualDJ a SoundSwitch: https://github.com/79remat/virtualdj-soundswitch-midi-bridge
- Requisitos de SoundSwitch: https://support.inmusicstore.com/en/support/solutions/articles/69000844242-soundswitch-minimum-system-requirements-
- Suscripciones: https://inmusicsupport.freshdesk.com/en/support/solutions/articles/69000844235-soundswitch-software-subscriptions-explained
- Puente djay 6 por Link: https://community.algoriddim.com/t/vibe-coded-djay6-soundswitch-bridge/44075

## Medición con SoundSwitch y VirtualDJ reales (3 de diciembre de 2026)

- SoundSwitch 2.11.2, entrada VirtualDJ con "Auto connect", y VirtualDJ 8.5 (edición de la App Store) en la misma Mac.
- Se grabó el intercambio real con un intermediario: `docs/medidas/os2l-virtualdj-soundswitch-2026-12-03.txt`.
- Al conectarse, SoundSwitch pide 44 valores (`subscribe`, frecuencia "25"). VirtualDJ contesta todo en un solo envío, un objeto JSON por línea terminado en salto de línea. Sin canción cargada contesta solo los valores iniciales; no manda ruta, tiempo ni posición del pulso.
- El saludo de la app es igual al de VirtualDJ salvo `get_loop` (VirtualDJ manda 4, la app 8), que no importa.
- SoundSwitch anota "OS2LConnection.cpp:265 Error: std::exception" una vez por lectura que termina en salto de línea. Es inofensivo: los datos sí se leen.
- Con el VirtualDJ real conectado y sin canción, SoundSwitch también muestra "Virtual DJ, Not connected". Ese texto no sirve para saber si la app funciona. Falta saber si cambia con una canción sonando en VirtualDJ.
- VirtualDJ en `os2l = auto` solo se conecta cuando se usa un comando de luces; con `yes` se conecta al abrir. Ignora `os2lDirectIp` si encuentra a SoundSwitch por Bonjour. Por OSC solo respondió al comando de luces, no a cargar ni mover controles.
- SoundSwitch se cerró solo dos veces en las pruebas, ambas al recibir el estado de `play` como número o booleano en vez de "on"/"off" (probable, sin aislar). La app manda texto. También conviene que la app no reconecte en ráfaga.
- Accesibilidad de SoundSwitch: los botones grandes "Edit" y "Perform" y el engranaje de Preferencias no tienen nombre para VoiceOver; las Preferencias sí se leen (botones de radio con nombre).

### Prueba con la luz real (3 de diciembre de 2026, tarde)

- Luz de Leo: par LED RGBW genérico de 8 canales en la dirección A001. En SoundSwitch se usó la ficha de biblioteca Generic, «12 RGBW LED Par Light (Chn = 8)».
- Las luces se configuran por escenario. Las pestañas de la vista Edit (Blank Venue, Demonstration, Gigbar Move) no cambian el escenario de la pantalla DMX: esa pantalla editó el escenario Demonstration. Allí la luz quedó en 1-8; la SlimPAR 64 de demostración pasó de 1-3 a 225-227 y la primera Intimidator Trio de 4-18 a 289-303.
- Respaldo del archivo original de escenarios (SoundSwitchVenues.bin) en el espacio temporal de la sesión; también existe SoundSwitchVenues.bin.backup del 23 de noviembre, idéntico al original.
- La interfaz de SoundSwitch no se deja manejar por accesibilidad. Lo que sí funcionó: arrastrar con eventos reales en segundo plano (biblioteca a la cuadrícula DMX y entre direcciones), el menú File (Save Project, Switch Mode) y Escape en los diálogos. El recuadro de VoiceOver cubre toda la pantalla, así que los clics de pantalla completa se rechazan.
- Hallazgo: con un deck en play (play "on", ruta del archivo, tiempo, posición de pulso y eventos beat a 120 BPM), la etiqueta de SoundSwitch pasa de «Virtual DJ / Not connected» a «Virtual DJ / Connected». La etiqueta depende de que algo suene, no de la conexión TCP.
- Resultado: Leo confirmó que la luz física se movió al ritmo durante la prueba de un minuto (pulsos OS2L a 120 BPM imitando a VirtualDJ, enviados con el mismo formato de líneas que usa la app). La cadena OS2L, SoundSwitch, Control One, DMX y luz funciona de punta a punta. Falta repetirla con la app y djay reales.

### Prueba con la app y djay reales, y corrección (3 de diciembre de 2026, noche)

- Primera prueba con la app real (deck 1 de djay sonando a 140 BPM): SoundSwitch mostró «Virtual DJ / Connected», pero la luz no se movió.
- Causa: la conexión OS2L de SoundSwitch 2.11.2 (OS2LConnection.cpp) solo procesa mensajes `subscribed`; el mensaje `beat` no lo lee. La imitación que sí movió la luz mandaba además `deck 1 get_filepath`, `get_firstbeat`, `get_time elapsed absolute` (milisegundos, entero) y `get_beatpos` (tiempos, decimal). La app no mandaba esos cuatro.
- Corrección en PuenteOS2L: `posiciones(...)` manda `get_time elapsed absolute` y `get_beatpos` de cada disco con canción, en cada vuelta del modelo (unas 30 veces por segundo) mientras suena, y una vez al detenerse o moverse detenido; aplica el mismo adelanto que el `beat`. `valores(...)` agrega `get_filepath` con una ruta inventada «/djay/Artista - Título.mp3» (djay no envía la ruta real) y `get_firstbeat` 0. El mensaje `beat` se mantiene para otros programas OS2L.
- Prueba con la corrección instalada (Release, djay real, deck 1 a 140 BPM): la app manda unos 15 KB por segundo a SoundSwitch y Leo confirmó que la luz cambió de color al cambiar la sección de la canción. Pruebas automatizadas (122), Thread, Address y Undefined Behavior Sanitizer sin avisos; Release sin advertencias; sin informes de cierre.
- Al terminar: djay en pausa, el envío a SoundSwitch apagado en la app (como estaba) y Black Out activado en el modo Perform de SoundSwitch para apagar la luz.
- Cierre de la etapa: la app ya no reconecta en ráfaga; espera de 2 a 30 segundos entre intentos (detalles en estabilidad.md).
