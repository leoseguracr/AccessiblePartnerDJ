# Presentación

Accessible Partner DJ es una compañera de mezcla para quienes usan djay Pro 6 en Mac con VoiceOver. Escucha lo que djay envía por OSC y lo convierte en avisos de voz y tonos: cuánto le queda a una canción, el tempo nuevo al soltar el pitch, cuándo empieza el drop, qué se oye en la mezcla y más. También puede enviar el tempo de djay a cajas de ritmos por reloj MIDI, mover luces con SoundSwitch y anotar las canciones de cada set.

Este manual corresponde a la versión 0.2. La app está en español en una Mac en español, y en inglés con cualquier otro idioma.

## Cómo está organizado

- Los primeros capítulos explican cómo instalar la app y conectarla con djay Pro.
- Luego se recorre la ventana y cada una de sus pantallas, en el mismo orden en que aparecen.
- Al final están los ajustes, la lista de atajos y qué hacer si algo no funciona.

## Las teclas

Las teclas que se pulsan juntas se escriben unidas con un signo más. "Comando + T" significa mantener Comando y pulsar la T. VO es la tecla de VoiceOver: Control + Opción, o Bloqueo de mayúsculas si así lo configuraste.

## Licencia

Accessible Partner DJ es software libre, con licencia GPL versión 2 o posterior. Puedes usarla, compartirla, estudiar su código y modificarla. Se ofrece sin ninguna garantía. El código está en github.com/leoseguracr/AccessiblePartnerDJ.

djay Pro es una marca registrada de Algoriddim. Accessible Partner DJ es una app independiente, sin afiliación con Algoriddim. Usa Ableton Link, de Ableton AG. SoundSwitch es una marca de su dueño.

# Instalar la app

## Requisitos

- macOS 14 o superior, en una Mac con Apple Silicon o Intel.
- djay Pro 6 con OSC activado. Con versiones anteriores de djay solo funciona el aviso de tiempo restante.

## Pasos

- Abre el archivo de disco de Accessible Partner DJ que descargaste.
- Abre "Instalar Accessible Partner DJ.pkg".
- Sigue el instalador: Continuar, Instalar, y escribe la contraseña de la Mac.
- La app queda en la carpeta Aplicaciones con el nombre Accessible Partner DJ.

## Permisos que puede pedir

- Red local: la primera vez que la app usa Ableton Link o SoundSwitch, macOS pregunta si puede usar la red local. Hay que permitirlo para el reloj MIDI con Link y para las luces.
- Accesibilidad: sirve para leer los datos de las canciones que ya estaban cargadas en djay al abrir la app. Solo lee la pantalla de djay; no toca nada. Se da desde la pantalla En vivo o desde Ajustes, con el botón "Dar permiso de Accesibilidad".

# Conectar con djay Pro

djay Pro 6 envía por OSC lo que pasa en cada disco. La app lo escucha en esta misma Mac.

## Activar OSC en djay

- En djay Pro, abre los ajustes con Comando + coma.
- Ve a Avanzado.
- Activa "Activar OSC".
- En dirección IP escribe 127.0.0.1.
- En puerto escribe 10000, el mismo que muestra la app en Ajustes, Conexión con djay.

Después abre Accessible Partner DJ. Si en Ajustes está activado "Anunciar cuando se conecta o se pierde djay", la app dice "Conectado con djay" al empezar a recibir datos.

## Canciones ya cargadas

djay solo envía el título, la duración y el tempo de una canción al cargarla. Si abres la app con canciones ya cargadas, la app los lee una vez de la pantalla de djay, siempre que tenga el permiso de Accesibilidad. Si no lo tiene, la pantalla En vivo lo indica en ese disco: hay que volver a cargar la canción en djay o dar el permiso.

# La ventana y los menús

La ventana principal tiene una barra lateral con ocho pantallas. Cada una se abre con Comando y su número:

- Comando + 1: En vivo.
- Comando + 2: Fin de pista.
- Comando + 3: Tempo.
- Comando + 4: Secciones y frases.
- Comando + 5: Mezcla.
- Comando + 6: Reloj MIDI.
- Comando + 7: Luces.
- Comando + 8: Set.

Los ajustes generales se abren con Comando + coma.

Cerrar la ventana no cierra la app: los avisos siguen funcionando. Para salir, usa Comando + Q.

## El menú Avisos

- Decir tempos (Comando + T).
- Decir tiempo restante (Comando + R).
- Decir qué suena.
- Decir la sección.
- Repetir el último aviso.
- Probar aviso de fin de pista y Probar aviso de sección.
- Callar avisos (Comando + punto).

## En la barra de menús

En Ajustes, General, la opción "Mostrar en la barra de menús" pone un ícono de audífonos en la barra de menús con los avisos más usados.

# En vivo

Muestra el estado de los cuatro discos: la canción, cuánto le queda y la sección en que va. Tiene tres botones:

- Decir tempos: dice el tempo de cada disco con canción.
- Decir tiempo restante: dice cuánto le queda a cada disco que suena.
- Decir qué suena: dice el título y el artista de cada disco que suena.

Un disco sin canción aparece como Vacío.

# Fin de pista

Avisa cuando a una canción le quedan los segundos elegidos. Funciona con los cuatro discos y aunque djay muestre el tiempo transcurrido.

## Ajustes de esta pantalla

- Avisar cuando una canción está por terminar.
- Primer aviso: por omisión, 30 segundos antes del final. Con flecha arriba o abajo cambia de 5 en 5 segundos.
- Segundo aviso, más cerca del final: otro aviso cuando falta todavía menos, por ejemplo a los 10 segundos. Cambia de 1 en 1 segundo y debe ser menor que el primero para sonar.

## Cómo avisar

- Voz: dice el aviso. Sin voz, solo suena el tono.
- Tono antes de la voz.
- La frase del aviso se puede cambiar. Escribe [disco] donde va el nombre del disco y [segundos] donde van los segundos. La frase original es "[disco], quedan [segundos] segundos", y el botón "Volver a la frase original" la recupera.
- Probar aviso: suena un aviso de ejemplo con los ajustes elegidos.

# Tempo

Dice el nuevo tempo cuando sueltas el pitch de un disco, no mientras lo mueves. Por ejemplo: "Disco 2, 126,5 BPM, más 2,1 por ciento, 0,4 más rápido que Disco 1". No avisa al cargar una canción.

## Opciones

- Decir el porcentaje de pitch.
- Comparar con el otro disco que suena: si quedó más rápido o más lento, y por cuánto.
- Tono antes del aviso.
- Esperar después de mover el pitch: cuánto espera la app después de que dejas de mover el pitch para decir el tempo.
- Decimales del BPM: uno o dos.
- Decir los tempos ahora (Comando + T).

# Secciones y frases

djay Pro 6 marca las partes de cada canción, como Groove, Buildup, Drop, Breakdown y Outro. La app avisa justo cuando empieza cada una. Los nombres llegan de djay en inglés y se dicen como suenan en inglés.

## Secciones

- Avisar cuando cambia la sección.
- Cómo avisar: con tono, diciendo el nombre de la sección, o las dos cosas.
- Decir también la sección que sigue. Por ejemplo: "drop; después, groove". djay dice qué viene, pero no cuándo.
- Probar aviso de sección.

## Frases

- Beep al empezar cada frase: un beep corto en el primer tiempo de cada frase.
- Largo de la frase: 8 o 16 compases.
- Cuenta regresiva de cuatro tiempos: cuatro clics en el último compás antes de la frase; el cuarto es más agudo.
- Probar beep de frase.

Las frases se cuentan desde el último cambio de sección, porque en muchas canciones el compás 1 no es el inicio de una frase. Al abrir la app con una canción sonando, los beeps empiezan en el siguiente cambio de sección.

## Discos

La opción "Avisar de" permite que, con dos discos sonando en una mezcla, la app avise solo del que más se oye, para evitar avisos dobles.

# Mezcla

Ayudas para saber qué pasa en la mezcla.

## Modo de mezcla

- Interno: mezclas en djay, con o sin controladora. Cuentan los faders y el crossfader de djay. djay no avisa a qué lado del crossfader está asignado cada disco: elige en la app lo mismo que en djay.
- Externo: cada disco sale por su canal de una mezcladora conectada a la Mac por USB, como la Xone:96. Cuentan los faders de la mezcladora por MIDI. Para cada fader, pulsa "Aprender" y mueve ese fader de arriba abajo. La mezcladora no avisa dónde está un fader hasta que se mueve: al empezar, mueve cada fader una vez.

## Alertas

- Avisar si hay silencio en la pista: hay discos sonando pero ninguno se oye durante más de 2 segundos.
- Avisar si un disco satura.
- Avisar si la pista termina sin otro disco listo, unos segundos antes del final, a elección.

## Al cargar una canción

- Decir los datos de la canción: título, artista, tempo, tonalidad y duración.
- Decir si la tonalidad combina con el disco que más se oye, según la rueda de Camelot.

## Efectos, loops y Neural Mix

- Avisar los loops. Por ejemplo: "Disco 1: loop de 4 tiempos".
- Avisar los efectos. Los nombres llegan de djay en inglés; si djay no mandó el nombre, la app dice el número del efecto.
- Avisar los cambios de Neural Mix. Por ejemplo: "Disco 1: sin voces".

## Ayudas

- Decir si el disco que entra está cuadrado: diferencia de tempo y si sus tiempos van adelantados o atrasados, en milisegundos.
- Decir qué se oye en la mezcla: qué discos se oyen y cuáles suenan con el fader abajo.
- Avisos de cada disco por su lado: la voz de los discos 1 y 3 suena por la izquierda y la de los discos 2 y 4 por la derecha.

# Reloj MIDI

Envía el tempo de djay a los equipos MIDI de hardware conectados por USB o por otra interfaz, como una caja de ritmos. No va a otras apps ni al controlador de luces de SoundSwitch.

## Opciones

- Enviar reloj MIDI a los equipos conectados.
- Adelantar el reloj: si la caja de ritmos suena un poco después que djay, adelanta el reloj de 5 en 5 milisegundos.
- Seguir a djay por Ableton Link: con Link activado también en djay, el reloj sigue el tempo y el compás exactos de djay. En djay, Link se activa en el botón del volumen principal, en la barra superior. La app se une a Link solo cuando djay ya está en la sesión, para no cambiarle el tempo a djay.

## Arranque

- Cuándo arrancar o detener: al pulsar el atajo, los equipos no arrancan en ese instante sino en el siguiente tiempo, compás o frase.
- Detener los equipos ya: los detiene en este instante, sin esperar.

# Luces

Envía el ritmo y la mezcla a SoundSwitch, para que sus luces sigan la mezcla de djay. SoundSwitch recibe cada tiempo del disco que más se oye, su tempo y qué discos se oyen.

## Preparar SoundSwitch

En SoundSwitch, abre las preferencias, elige VirtualDJ como entrada con conexión automática y desactiva la mezcladora externa. djay no envía la ruta de las canciones, así que SoundSwitch sigue el ritmo con sus Autoloops y no con los guiones de luces de cada canción.

## Opciones

- Enviar el ritmo y la mezcla a SoundSwitch.
- Adelantar los tiempos: si las luces cambian un poco después del golpe, adelántalos de 10 en 10 milisegundos.
- Activar las escenas por MIDI: crea un puerto MIDI propio de la app para disparar escenas de SoundSwitch. En SoundSwitch hay que activar ese puerto como entrada MIDI.
- Para enseñarle una escena a SoundSwitch: haz clic derecho en una escena o un Autoloop de SoundSwitch y luego pulsa en la app el botón Disparar que le corresponde. Los efectos se enseñan igual.
- Decir la escena al dispararla, con el nombre que le pongas a cada una.
- Cambiar de escena con la sección: cuando cambia la sección del disco que más se oye, dispara la escena elegida para esa sección.

# Set

Anota las canciones de cada set con su hora y prepara los capítulos para la descripción de un video de YouTube.

- Anotar las canciones del set. Una canción se anota cuando es la que más se oye durante 30 segundos seguidos. El set termina solo tras 5 minutos sin música, al salir de la app o con el botón "Terminar el set".
- Cada set se guarda como texto en la carpeta Música, Registros AP-DJ, y se vuelve a escribir con cada canción nueva.
- Copiar para YouTube: copia los capítulos, una línea por canción.
- Desfase del video: se suma a cada capítulo menos el primero. Es positivo si empezaste a grabar el video antes que la música y negativo si empezaste después.
- Abrir la carpeta de registros.

# Ajustes

Se abren con Comando + coma.

## General

- Apariencia: claro, oscuro o automático.
- Mostrar en la barra de menús.
- Abrir al iniciar sesión.
- Anunciar cuando se conecta o se pierde djay.
- Discos que vigila la app: los avisos de fin de pista y de tempo solo suenan para los discos marcados.

## Voz de los avisos

- Voz: puede ser distinta de la de VoiceOver.
- Velocidad y volumen, sin cambiar el volumen del sistema.
- Probar la voz.

## Salida de audio

Elige tus audífonos de monitor para que los avisos no salgan por la sala. VoiceOver sigue saliendo por la salida del sistema. Si el dispositivo se desconecta, los avisos van por la salida del sistema.

## Conexión con djay

Muestra el estado, los mensajes por segundo, los pasos para activar OSC y el puerto de escucha, que debe ser el mismo que escribiste en djay (entre 1024 y 65535). Aquí también está el permiso de Accesibilidad para las canciones ya cargadas.

## Atajos globales

Los atajos globales funcionan aunque djay Pro u otra app esté al frente. Se activan con "Usar atajos globales". Las teclas que se mantienen son Opción + Mayúsculas + Comando, o Control + Mayúsculas + Comando; ninguna opción usa Control + Opción, que son las teclas de VoiceOver. La app revisa los menús de djay Pro y no activa una combinación que djay ya usa.

# Atajos globales

Con las teclas por omisión, Opción + Mayúsculas + Comando y:

- T: decir los tempos.
- R: decir el tiempo restante.
- A: decir qué suena.
- S: decir la sección.
- U: repetir el último aviso.
- C: callar los avisos.
- P: arrancar o detener los equipos MIDI.
- X: detener los equipos MIDI ya.
- F: decir si el disco que entra está cuadrado.
- M: decir qué se oye en la mezcla.
- L: disparar la siguiente escena de luces.
- E: encender o apagar el estrobo.
- B: encender o apagar el apagón de luces.
- G: terminar el set.

La letra de cada atajo se puede cambiar en Ajustes.

# Si algo no funciona

- No llegan avisos: revisa que en djay esté activado OSC con la dirección 127.0.0.1 y el mismo puerto que muestra la app en Ajustes, Conexión con djay. Ahí también se ven los mensajes por segundo.
- Falta el título o el tempo de una canción que ya estaba cargada: da el permiso de Accesibilidad o vuelve a cargar la canción en djay.
- Los avisos se oyen por la sala: en Ajustes, Salida de audio, elige tus audífonos.
- Un atajo global no responde: puede que esa combinación ya la use djay u otra app. Elige otra letra en Ajustes.
- El reloj MIDI o las luces no siguen a djay: revisa que macOS tenga permitido el uso de la red local para la app.
