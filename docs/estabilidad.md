# Informe de estabilidad: etapa 1

Fecha: 2 de diciembre de 2026. macOS 27.2, Xcode con SDK de macOS 27.2.

## Compilación

- Swift 6 con concurrencia estricta completa y advertencias tratadas como errores: compila sin advertencias, en Debug y en Release.
- Sin desenvolvimientos forzados ni `try!` en el código de la app.
- Las devoluciones de llamada de los marcos del sistema (Network, AVAudioEngine, AVSpeechSynthesizer, notificaciones de Core Audio) se pasan a su propia cola o al actor principal; no tocan la interfaz desde hilos ajenos.

## Pruebas automatizadas

30 pruebas, todas correctas. Cubren:

- El lector OSC, incluidos 2000 paquetes aleatorios sin que se caiga.
- Los textos de djay con caracteres escapados.
- El decodificador de discos, los nombres de tonalidad.
- El aviso de fin de pista (primer y segundo aviso, rearmado al volver atrás o cambiar de canción, sin aviso falso al cargar).
- El aviso de tempo (espera, cambio mínimo, sin aviso al cargar).
- Los formatos hablados, los límites de los ajustes y la detección del modo de pruebas.
- La frase del aviso con marcas legibles ([disco], [segundos]) y la conversión de la frase vieja de Finish Song.
- Las canciones ya cargadas al abrir la app: lectura de los textos de djay, conversión de tonalidades (Camelot, Open Key y musical), que no se pise lo que llegó por OSC, y la detección de si un disco suena por el avance de su posición.

La CI de GitHub (`.github/workflows/compilar.yml`) compila en Release, rechaza advertencias y corre las pruebas en cada cambio, cuando el proyecto esté en GitHub.

## Sanitizadores

Con el simulador de djay (`herramientas/simular-djay.py`) enviando datos y luego cerrando la app con un evento de Apple:

- Thread Sanitizer: sin informes.
- Address Sanitizer y Undefined Behavior Sanitizer: sin informes.
- La app se cerró en ambos casos.

## Recorrido completo probado

Abrir la app, recibir datos, avisar, perder la conexión y cerrar:

1. "Conectado con djay".
2. "Disco 1, quedan 30 segundos", justo al cruzar los 30 segundos.
3. "Disco 2, 122,4 BPM, más 2,0 por ciento, 1,6 más lento que Disco 1", al mover el pitch.
4. "Se perdió la conexión con djay", 1,5 segundos después de dejar de recibir datos.
5. Cierre con Comando + Q: la app se cierra. Un vigilante fuerza el cierre a los 3 segundos si algo se traba.

También se probó con djay Pro 6 real: "Conectado con djay" y los cuatro discos vacíos.

## Casos límite corregidos en esta auditoría

- Puerto ocupado: si otra app ya escucha en el puerto, la app lo anuncia ("El puerto 10002 está ocupado por otra app...") en vez de repartirse los datos sin avisar. Probado.
- Cambios de salida de audio: si el motor de audio se detiene por un cambio de dispositivo, se reinicia de inmediato, con un tope de tres reintentos seguidos para no entrar en un ciclo.
- Al cargar una canción, la duración nueva puede llegar antes que la posición: el aviso de fin de pista espera una segunda lectura para no avisar en falso.

## Informes de cierre

`~/Library/Logs/DiagnosticReports`: ningún informe de Accessible Partner DJ.

## Prueba de regresión con VoiceOver (2 de diciembre de 2026)

Hecha en la app instalada, con VoiceOver activo, djay Pro 6 abierto con dos canciones y la Mac libre (autorizado por Leo). Se comprobó lo que dijo VoiceOver en cada paso.

Funciona:
- Barra lateral con flechas, también con pulsaciones rápidas; Comando + 1, 2 y 3.
- Tabulador por todos los controles de En vivo, Fin de pista, Tempo y Ajustes.
- Comando + T, Comando + R, Comando + punto, Comando + W en Ajustes y Comando + Q (también después de reproducir en djay). La app se vuelve a abrir bien.
- Detección de reproducir y pausar en djay real.

Corregido durante la prueba:
- Al abrir la ventana o usar Comando + número, el foco caía en "Ocultar barra lateral" o en la ventana vacía: ahora va a la lista de funciones.
- El ajuste de segundos del aviso decía "8,5 %"; ahora dice "30 segundos antes del final" y cambia con las flechas.
- La frase del aviso usaba códigos técnicos (%@ y %d); ahora usa [disco] y [segundos]. La frase importada de Finish Song se convierte sola.
- La velocidad de la voz decía "50 por ciento"; ahora dice "Normal" o el porcentaje de la velocidad normal.
- Las pestañas de Ajustes se leían como "botón", "volumen alto" y "clavija de conector de cable": Ajustes ahora tiene una barra lateral, que VoiceOver lee bien.
- Las casillas de discos decían solo "Disco 1"; ahora dicen "Vigilar el disco 1".
- El paso 5 de Conexión decía el puerto como "10.000"; ahora "10000".
- Fallo de diseño encontrado con djay real: djay solo envía el título, la duración, el tempo y si suena cuando cambian. Si la app se abría con canciones ya cargadas, los discos salían vacíos y no habría aviso de fin de pista. Ahora:
  - "Sonando" se deduce de que avance la posición, que djay envía siempre.
  - Con permiso de Accesibilidad, la app lee una vez los datos de la interfaz de djay (alrededor de 1 segundo). Probado contra djay real con una herramienta aparte: leyó bien título, artista, duración, tempo, pitch y tonalidad de los dos discos, y dejó fuera los vacíos.
  - Sin permiso, la tarjeta del disco y Comando + T lo explican y ofrecen el botón "Dar permiso de Accesibilidad".

Thread Sanitizer con el código nuevo y el simulador: sin informes; la app se cerró.

## Prueba con djay real y permiso de Accesibilidad (2 de diciembre de 2026)

Leo dio el permiso de Accesibilidad. Con djay Pro 6 y sus dos canciones:
- Al abrir la app, leyó las dos canciones ya cargadas (título, artista, tempo, pitch, tonalidad y tiempo restante), también la que estaba en pausa al principio.
- Aviso de tempo al mover el pitch: "Disco 1, 135,9 BPM, más 4,5 por ciento".
- Con la sincronización de djay, mover un disco mueve el otro. Antes la app daba dos avisos casi iguales, uno tras otro. Ahora da uno solo: "Disco 1 y Disco 2, 135,9 BPM. Disco 1, más 4,6 por ciento; Disco 2, menos 6,3 por ciento".
- Aviso de fin de pista: "Disco 1, quedan 30 segundos", una sola vez, al cruzar los 30 segundos. El tiempo restante de la app coincidió con el de djay.
- 30 pruebas automatizadas, todas correctas.

## Voz sucia (2 de diciembre de 2026)

Leo notó la voz de los avisos sucia, algo distorsionada, con cualquier voz y cualquier salida. Causa: cada trozo de voz del sintetizador (22 050 Hz) pasaba por un conversor de frecuencia nuevo hasta los 48 kHz del motor. El conversor guarda unas muestras de cada trozo para el siguiente, y con uno nuevo por trozo esas muestras se perdían. Medido con una frase real: se perdían 22 543 de 356 051 muestras (casi medio segundo) y había 77 saltos bruscos, que se oyen como chasquidos.

Corrección: `ConversorVoz` usa un solo conversor por anuncio, dentro de la cola de audio, y al final lo vacía para no cortar la última sílaba. Con la misma frase: ninguna muestra perdida y ningún salto brusco. Prueba nueva `testConversorVozSinCortes`; 31 pruebas correctas. Thread, Address y Undefined Behavior Sanitizer con el simulador hablando por los audífonos: sin informes, y la app se cerró bien. Leo lo escuchó y confirmó que la voz ya se oye limpia.

## Etapa 2: secciones, frases, atajos globales y apariencia (2 de diciembre de 2026)

Lo nuevo:
- Avisos de sección (Intro, Drop, Breakdown...) con el nombre en inglés, escrito para que la voz en español lo diga como en inglés ("grúv", "bíldap"). Se elige voz y tono, solo voz o solo tono.
- Beep al empezar cada frase de 8 o 16 compases, con cuenta regresiva opcional de 4 tiempos. Las frases se cuentan desde el último cambio de sección, porque la cuadrícula de djay no empieza en el compás 1.
- Solo se avisa con el disco sonando y la posición avanzando sin saltos: al saltar o mover la posición, también en pausa, djay manda cambios en ráfaga que no se avisan.
- Por omisión solo avisa el disco que más se oye (medidor y fader); cambia de disco solo si otro lo supera por 3 dB durante 1,5 segundos.
- Atajos globales con Opción + Mayúsculas + Comando, que funcionan con djay al frente. La app lee los atajos de los menús de djay por accesibilidad y no registra ninguna combinación que choque con ellos; la Q queda fuera (cierra la sesión del Mac). Si otra app ya usa una combinación, la página Atajos globales lo dice.
- Modo claro, oscuro y automático; ayuda de VoiceOver en todos los controles; ventana Acerca de con el logo de DJ Leo; el texto de djay 5 ya no menciona otras apps.

Auditoría:
- Compila sin advertencias con concurrencia estricta de Swift 6. Sin desenvolvimientos forzados, `try!` ni `as!`; el puntero del manejador de atajos se comprueba por tipo antes de convertirlo.
- 41 pruebas automatizadas, todas correctas, 10 de ellas nuevas para secciones, frases, saltos, pausa, disco principal, pronunciación y atajos.
- El simulador de djay ahora manda compases, secciones y medidor. Con él, Thread Sanitizer y Address + Undefined Behavior Sanitizer: sin informes, y la app se cerró bien. El registro mostró los avisos de sección justo en el tiempo 1, la cuenta regresiva cada medio segundo (120 BPM) y el beep de frase 8 compases después del cambio de sección.
- Fallo encontrado en esa prueba: un aviso de sección esperó 8 segundos detrás de los avisos de tempo y de fin de pista, y se dijo cuando ya no valía. Ahora un aviso de sección que no empieza a sonar en 4 segundos se descarta (el tono de sección sí suena a tiempo) y queda en el registro como "Aviso vencido".
- Sin informes de cierres en DiagnosticReports. Instalada en Aplicaciones.

## Etapa 2 con djay real y VoiceOver (2 de diciembre de 2026)

Con autorización de Leo, con VoiceOver activo y su djay Pro 6:
- Regresión con VoiceOver: Secciones y frases (Comando + 4), Ajustes (General con Apariencia, Conexión con djay y Atajos globales) y Acerca de. Todos los controles se leen con su nombre y su valor. Los menús se recorren con flechas y se cierran con Escape. Cada atajo dice su combinación y su estado ("Opción + Mayúsculas + Comando + R. La misma letra ya está en «Decir el tiempo restante»"). Comando + W cierra Ajustes y Acerca de, y Comando + Q cierra la app.
- Apariencia: con el sistema en modo oscuro, "Clara" puso la ventana clara (brillo medio 244 de 255) y "Automática" la devolvió a oscura (40).
- Los seis atajos globales funcionaron con djay al frente, y djay siguió al frente.
- Reproduciendo el disco 2 en djay: los avisos de sección llegaron al empezar cada sección ("bíldap; después, drop", "drop; después, grúv", "áutro; después, trim") y el beep de frase cayó 16 compases después del cambio de sección.
- Fallo encontrado: si una frase y un cambio de sección caían en el mismo compás, sonaban los dos tonos encimados, porque djay manda la sección nueva unos 35 ms después del compás. Ahora el beep de frase espera una vuelta, y si llega la sección suena solo su tono. Prueba nueva `testFraseYSeccionEnElMismoCompasSuenaSoloLaSeccion`; 42 pruebas correctas; Thread Sanitizer sin informes.
- Incidente: tras la primera reproducción en djay, VoiceOver dejó de hablar: su cursor quedó en la biblioteca de djay aunque la app estaba al frente. Se reinició VoiceOver con aviso por voz. No se repitió al pasar de djay a la app ni en otra reproducción con avisos, en la que VoiceOver siguió el foco todo el tiempo, así que no se sabe la causa. djay usaba más del 100 % del procesador en ese momento. Si vuelve a pasar en uso real, conviene anotar qué se estaba haciendo.
- Ajustes de Leo devueltos como estaban: atajos, apariencia automática y beeps de frase desactivados.
- Sin informes de cierres de la app, de djay ni de VoiceOver en DiagnosticReports.

## Decimales con el sistema en inglés (2 de diciembre de 2026)

La CI de GitHub corrió por primera vez en una Mac con el sistema en inglés y falló una prueba: los avisos decían "140.6 BPM" en vez de "140,6 BPM", porque los números seguían el idioma del sistema. Como los avisos son en español, ahora los decimales llevan siempre coma. Las 42 pruebas pasan con el sistema en español y también simulando inglés de Estados Unidos.

## Etapa 3: reloj MIDI y Ableton Link (2 de diciembre de 2026)

Qué se agregó:

- Ableton Link 4.1.1 (extensión en C `abl_link`, con asio standalone) en `Externos/link`, compilado dentro de la app con `AccessiblePartnerDJ/Link/PuenteLink.cpp`. Sus cabeceras entran como cabeceras de sistema, para que sus advertencias no rompan la compilación con advertencias como errores. Licencia GPL versión 2; el crédito está en Acerca de.
- `MotorReloj`: un hilo propio (calidad de servicio interactiva) despierta cada 2 ms y programa con CoreMIDI, con su hora exacta, los pulsos de los próximos 20 ms según la línea de tiempo de Link. Así un atraso del hilo no mueve los pulsos. Envía a todos los destinos MIDI que pertenecen a un equipo, menos el bus IAC y los desconectados.
- Start (FA) va justo antes del pulso del primer tiempo; Stop (FC) en el pulso elegido. "Detener ya" y salir de la app mandan Stop al instante.
- `CalculoDisparo` (funciones puras) calcula el siguiente tiempo, compás o frase. Con djay en Link, manda la cuadrícula de Link. Sin otras apps en Link, la línea propia se alinea con el compás de djay al arrancar, usando la posición del OSC corregida por su antigüedad.
- Estado compartido entre el hilo y la app protegido con `OSAllocatedUnfairLock`; sin `!` forzados, `try!` ni `as!` en el código nuevo.

Pruebas:

- 18 pruebas nuevas (cálculo del disparo, pulsos sin repetir ni saltar, línea de tiempo movida, pausa del hilo, compases hasta la frase). 62 pruebas correctas.
- Con la RD-6 real y el motor del reloj, en un programa de prueba: arranque 0,8 ms después del compás planeado; bombos cada 500,0 ms a 120 BPM (de 499,7 a 500,3) y cada 468,8 ms al pasar a 128 BPM (de 468,5 a 469,0).
- Ese mismo programa con Thread Sanitizer, y con Address y Undefined Behavior Sanitizer: sin informes y con la misma precisión.
- La app real con el simulador de djay (en el puerto 10001, porque djay estaba abierto mandando OSC al 10000) y el botón de arranque pulsado por accesibilidad, sin teclas ni foco: la RD-6 arrancó en el compás 29, primer tiempo de la frase de 8 compases contada desde el cambio de sección del compás 21.
- Fallo encontrado y corregido: sin Link, el arranque salía 36 ms tarde, porque la posición de djay tenía la antigüedad del último paquete OSC y de la vuelta del ciclo. Con la corrección: 1,4 ms con Thread Sanitizer y 2,0 ms con Address y Undefined Behavior Sanitizer. Sin informes de ninguno; "Detener ya" detuvo la RD-6 al instante y la app se cerró bien (2,2 s con Thread Sanitizer).
- Primera prueba descartada: con djay abierto, su OSC se mezcló con el del simulador y la frase salió en el compás equivocado. Las pruebas con el simulador deben usar otro puerto si djay está abierto.
- Sin informes de cierre en DiagnosticReports. Compilación Release sin advertencias.

## Etapa 3 con djay real, Ableton Link y VoiceOver (2 de diciembre de 2026)

Con autorización de Leo se activó Ableton Link en djay (queda activado) y se hicieron la regresión con VoiceOver y la prueba con djay real.

Regresión con VoiceOver, en la app real:

- Las filas de la barra lateral se anuncian al bajar con flechas, también con pulsaciones rápidas.
- Todos los controles de Reloj MIDI se anuncian con nombre y valor. El paso de "Adelantar el reloj" se anuncia al cambiar y quedó otra vez en 0. El menú "Cuándo arrancar o detener" se lee completo y Escape lo cierra sin cambiar nada.
- Los 8 atajos globales funcionan.

Arranque con djay real por Link:

- La app vio a djay en la sesión de Link. Con el atajo global, djay al frente, la RD-6 arrancó en el tiempo de Link 72,002 (un compás exacto); sus bombos cayeron de 0,5 a 1,0 ms después de cada tiempo de Link. Armar en la frase y detener en la frase funcionaron.

Fallo serio encontrado y corregido: la app le imponía su tempo a djay.

- Qué pasó: la app activaba Link al abrirse y quedaba sola en la sesión, con 120 BPM. Al activar Link en djay, djay adoptó ese tempo: el Disco 1 pasó de 140 BPM con pitch en cero a 120 BPM, menos 14,3 %. Causa: cuando dos sesiones de Link se encuentran, gana la más antigua, y la de la app era más antigua que la nueva de djay.
- Se devolvió el Disco 1 a 140 BPM con pitch en cero, fijando el tempo de la sesión de Link desde una herramienta de prueba, y se comprobó en la pantalla En vivo.
- Corrección: la app ya no entra a Link al abrirse. `VigiaLink` oye, sin unirse, los anuncios que las apps con Link envían cada 250 ms (multidifusión 224.76.78.75, puerto 20808, en la interfaz local y en las de red). `GuardiaLink` (lógica pura) hace entrar a la app solo tras 1,5 s de anuncios seguidos de otra app, así la sesión de la otra app es siempre la más antigua (Link considera iguales las sesiones con menos de medio segundo de diferencia). En cuanto la app queda sola, sale de la sesión y vuelve a esperar. Si en 4 s no encuentra a la otra app, también sale. Mientras espera, el tempo sale del disco que más se oye en djay, como antes.
- La vigía corre en su propia cola, nunca en el hilo de los pulsos ni en el principal. Una revisión encontró y corrigió un caso que habría cerrado la app: si la escucha no lograba unirse a ninguna red, se soltaba una fuente de eventos sin activar.
- 9 pruebas nuevas de la guardia y del reconocimiento de anuncios. 71 pruebas correctas, sin advertencias.

Prueba decisiva con djay real, con la app compilada con Thread Sanitizer:

- Se apagó Link en djay y se abrió la app; esperó 15 s fuera de Link, con su tempo propio de 120 BPM. Al activar Link en djay, la app entró a la sesión y el Disco 1 siguió en 140 BPM con pitch en cero.
- Con djay y la app en Link, el botón Arrancar arrancó la RD-6 en el tiempo de Link 12,002, a 140 BPM; bombos de 0,6 a 1,0 ms después de cada tiempo de Link.
- Al apagar Link en djay, la app salió de la sesión; al volver a activarlo, entró otra vez. El Disco 1 siguió en 140 BPM.
- Sin informes de Thread Sanitizer. La app se cerró bien en 2,2 s.
- El mismo escenario con Address y Undefined Behavior Sanitizer: djay siguió en 140 BPM, arranque en el tiempo de Link 12,002, bombos de 0,6 a 0,9 ms; sin informes; la app se cerró en 0,3 s.
- Versión Release instalada, sin advertencias y sin informes de cierre en DiagnosticReports. Con djay en Link, la app entró a la sesión y el Disco 1 siguió en 140 BPM. Repaso con VoiceOver de Reloj MIDI con el tabulador: cada control se anuncia con su nombre y valor, como antes.

## Etapa 4: ayudas de mezcla y faders de la Xone:96 (3 de diciembre de 2026)

Qué se agregó:

- Pantalla Mezcla. La app lee por MIDI los faders de los canales 1 a 4 y el crossfader de una mezcladora externa, como la Xone:96, con aprendizaje: se pulsa "Aprender", se mueve el fader y queda asignado cuando recorre al menos 24 pasos de 127. Un fader que solo tiembla no cuenta. El lado del crossfader de cada disco se elige en la app, porque los interruptores de la Xone no mandan MIDI.
- Alertas: silencio en la pista, saturación de un disco que se oye y pista que termina sin otro disco listo.
- Aviso al cargar una canción, con tempo, tonalidad, Camelot y si combina con el disco que más se oye.
- Avisos de loops, efectos y Neural Mix, ayuda para cuadrar (diferencia de tempo y desfase en milisegundos) y "qué se oye en la mezcla". Atajos globales F y M.
- Opción para que la voz de los discos 1 y 3 suene por la izquierda y la de los discos 2 y 4 por la derecha.

Estabilidad:

- La entrada MIDI recibe en el hilo de CoreMIDI y solo toca un estado protegido por candado; conectar y desconectar equipos va en su propia cola. Solo se escuchan equipos de hardware (no el controlador IAC). Como mucho se guardan 512 movimientos entre lecturas.
- Asignar un control que ya era de otro fader lo quita del otro y lo dice; nada se descarta en silencio.
- Dos fallos encontrados en el primer recorrido y corregidos: las canciones que djay ya tenía cargadas al abrir la app se anunciaban como cargas nuevas, y esos avisos largos retrasaban los que la persona pedía. Ahora las canciones conocidas al arrancar se absorben sin anunciar.
- El umbral de saturación quedó por encima de 0 dB, para que una canción masterizada a -0,1 dB no lo dispare.
- 21 pruebas nuevas. 92 pruebas correctas, Swift 6 sin advertencias.

Recorrido con djay simulado por OSC y una Xone:96 simulada por MIDI:

- Conectar y desconectar la mezcladora en caliente; aprender los faders 1, 2 y 3; reasignar un control con aviso; olvidar un fader.
- Alerta de silencio con los dos faders abajo; cuadre ("mismo tempo, adelantado 48 milisegundos"); qué se oye; aviso de carga con Camelot ("No combina con el Disco 1"); "Echo activado" y "sin voces".
- Con Thread Sanitizer: sin informes, la app se cerró en 2,3 s. Con Address y Undefined Behavior Sanitizer: los mismos avisos, sin informes, cierre en 0,4 s.
- Versión Release instalada sin advertencias. Sin informes de cierre en DiagnosticReports.

## Etapa 4: modos interno y externo (3 de diciembre de 2026)

A pedido de Leo, la etapa 4 funciona en los dos modos de djay:

- Modo interno (djay mezcla, con o sin controladora): cuentan el fader de djay y su crossfader, que antes no se leía (`/djay/mixer/crossfader`). El lado de cada disco se elige en la app porque djay no lo envía. Por omisión ningún disco tiene lado, así el crossfader no cierra nada hasta que la persona lo configure. La app no escucha la mezcladora por MIDI en este modo.
- Modo externo (Xone:96, Pioneer DJM): cuentan los faders y el crossfader de la mezcladora. El fader y el crossfader de djay no cuentan. Un fader sin asignar o sin mover queda desconocido: no se da por cerrado (no hay avisos de silencio falsos) y "qué se oye" dice qué falta.
- La entrada MIDI se abre y se cierra al cambiar de modo, sin reiniciar la app.
- Ahora el aviso de silencio y "qué se oye" dicen la causa real: el fader abajo o el crossfader que corta el disco.
- djay podría enviar el crossfader de 0 a 1 o de -1 a 1. La app supone 0 a 1 y se corrige sola si llega un valor negativo. Comprobado después con djay real: de 0 a 1.
- 99 pruebas correctas, Swift 6 sin advertencias.
- Recorrido nuevo del modo interno con djay simulado y una Xone simulada conectada. La app no la escuchó y siguió el fader y el crossfader de djay: "El crossfader corta el Disco 2", "Se oye Disco 1 y Disco 2" con el crossfader al centro, y el aviso de silencio con su causa. El recorrido del modo externo se repitió completo.
- Los dos recorridos con Thread Sanitizer y con Address y Undefined Behavior Sanitizer: sin informes. La app se cerró en 2,3 s y 0,4 s.
- Versión Release instalada sin advertencias. Sin informes de cierre en DiagnosticReports. Se quitó de los ajustes de Leo la asignación de faders que dejaron las pruebas.

## Etapa 4 con djay real y VoiceOver (3 de diciembre de 2026)

Con autorización de Leo para mandar teclas y tomar el foco durante esta prueba.

- Regresión con VoiceOver de la pantalla Mezcla en los dos modos. El menú se lee "Interno: en djay, con o sin controladora, Dónde se hace la mezcla, botón emergente" con su ayuda; las opciones se leen con flechas; Escape cierra sin cambiar y Retorno elige; las secciones cambian al cambiar de modo. VO más flechas lee el estado de los faders, los equipos, los encabezados y los pies.
- Pantallas ya aprobadas sin cambios: En vivo, Fin de pista, Tempo, Secciones y Reloj MIDI. La barra lateral con flechas, lenta y rápida (cinco flechas seguidas terminan en "En vivo"). Ajustes con su barra lateral y la lista de atajos; Comando + W cierra Ajustes. Comando + Q cerró la app al instante.
- Recorrido encadenado con djay real en modo interno: "Se oye Disco 1 y Disco 2"; "Se oye Disco 1. El crossfader corta el Disco 2."; "Disco 2 contra el Disco 1: mismo tempo, en fase."; "Silencio: el Disco 1 suena con el fader abajo y el crossfader corta el Disco 2."; "Disco 1: loop de 4 tiempos." y "loop quitado"; "Disco 1: solo voces." y "sin solo de voces".
- Corregido con lo que mostró djay real:
  - Avisos de saturación falsos, porque el medidor se mide antes del fader y las canciones normales pasan de 0 dB a ratos. Regla nueva: al menos 60 de cada 100 lecturas sobre 0 dB en una ventana de 2 segundos, con 15 segundos de pausa entre avisos. Sin avisos falsos en unos 100 segundos con dos discos sonando.
  - El primer cambio de Neural Mix y de efectos no se anunciaba. Ya se anuncia.
  - El loop se anunciaba sin largo, porque `beats` llega tarde. Ahora el largo sale de la entrada, la salida y el tempo.
  - El crossfader de djay va de 0 a 1: comprobado.
- Incidente: durante la prueba djay devolvió el tempo del Disco 2 de 140 BPM (más 1,4 por ciento) a 138 BPM (pitch en cero). No lo hizo la app: solo escribe el tempo de Link cuando no hay otros equipos en Link. Un paso de tempo por Accesibilidad sube 1,2 por ciento, así que no se pudo dejar exacto en 140 y quedó en 138.
- 102 pruebas correctas, Swift 6 sin advertencias. Los recorridos simulados de los dos modos, con Thread Sanitizer y con Address y Undefined Behavior Sanitizer, dieron todos los avisos esperados y ningún informe. Sin informes de cierre en DiagnosticReports.
- Se devolvieron los ajustes de Leo: se borraron el modo y los lados del crossfader que dejaron las pruebas, y la app quedó abierta en segundo plano.

## Etapa 4: efectos del panel con djay real (3 de diciembre de 2026)

Con autorización de Leo, desde el menú Disco 1, FX, de djay.

- Encender y apagar los efectos 1 y 2 del Disco 1: djay manda solo `fx/M/active`, sin el nombre del efecto. La app dijo «Disco 1: efecto 2 activado», «efecto 2 desactivado», «efecto 1 activado» y «efecto 1 desactivado».
- Caso límite: si un efecto ya estaba encendido antes de abrir la app, al apagarlo no hay aviso, porque la app no sabía que estaba encendido. Se deja así a propósito: avisar de todo valor desconocido podría dar avisos falsos si djay manda su estado al cargar una canción.
- Se aclaró la ayuda de "Avisar los efectos": si djay todavía no mandó el nombre, la app dice el número del efecto.
- 102 pruebas correctas y versión Release instalada, sin advertencias ni informes de cierre. Solo cambió el texto de una ayuda, así que no se repitió la regresión con VoiceOver.
- djay quedó como estaba: los tres efectos del Disco 1 apagados.

## Etapa 5: luces con SoundSwitch, con SoundSwitch simulado (3 de diciembre de 2026)

Sin SoundSwitch instalado ni el Control One conectado, la prueba se hizo con un SoundSwitch simulado: un servidor OS2L anunciado por Bonjour como «SoundSwitch prueba» (`_os2l._tcp`), djay simulado por OSC y un escucha MIDI en el puerto «Accessible Partner DJ, luces». Los botones se pulsaron por Accesibilidad, sin mandar teclas ni tomar el foco.

- La app encontró el servicio por Bonjour, se conectó y mandó el saludo de VirtualDJ en el orden y con las pausas de rkbx_os2l (unos 280 ms), y después el estado de los cuatro discos.
- Tiempos del disco que más se oye, con la versión Release: uno por tiempo, con números seguidos y el compás alineado con el de djay (pos múltiplo de 4 en el primer tiempo). Intervalo de 477 a 491 ms a 124 BPM (ideal 483,9) y de 0,8 a 8,5 ms de atraso frente a djay simulado. El Control One refresca a 37 Hz (27 ms por cuadro), así que el error no se nota. Para la demora de las luces está el ajuste "Adelantar los tiempos".
- Con el crossfader del todo al Disco 2: «deck 1 level 0» al instante. A los 1,8 s el disco de referencia pasó al 2, con `change=true`. Ese tiempo viene de la detección del disco que más se oye, que ya estaba aprobada.
- Al cambiar el tempo a 128 BPM: «deck 2 get_bpm 128» y un tiempo con `change=true` a los 0,2 s. El loop se mandó como «deck 2 loop on» y «get_loop 4», y al quitarlo, «loop off».
- Escenas por MIDI, todas en el canal 1:
  - el botón "Disparar Rojo" mandó la nota 36, encendida y apagada a los 120 ms, y dijo «Rojo»;
  - la casilla Estrobo mandó la nota 48 al encenderse y la soltó al apagarse; dijo «Estrobo encendido» y «Estrobo apagado»;
  - la sección Drop disparó sola la escena 3 (nota 38) a los 60 ms, sin aviso, como está previsto.
- Al cerrarse SoundSwitch la app dijo «Se cortó la conexión con SoundSwitch» y siguió buscando. Al volver, se reconectó, repitió el saludo, mandó todo el estado otra vez y avisó «Conectado con SoundSwitch».
- Apagar el envío con SoundSwitch conectado: cerró la conexión, no mandó nada más y no avisó de corte (lo apagó la persona). Al encenderlo, una conexión nueva.
- Auditoría: se corrigieron dos carreras poco probables.
  - Un aviso atrasado de una conexión ya cerrada podía cerrar la conexión nueva, o dejar la pantalla en "Buscando" con el envío apagado. Ahora cada aviso comprueba que es de la conexión actual, y el modelo vuelve a leer el estado del cliente actual.
  - Si SoundSwitch se reiniciaba a mitad del saludo, lo pendiente del saludo viejo podía mezclarse con el nuevo. Ahora cada paso comprueba la conexión.
- Las casillas de efectos tienen su etiqueta vinculada (AXTitleUIElement), que es lo que lee VoiceOver.
- 119 pruebas correctas, 17 de ellas nuevas de luces. Swift 6 y Release sin advertencias. Recorridos con Thread Sanitizer y con Address y Undefined Behavior Sanitizer: sin informes. La app se cerró en 2,3 s, 0,4 s y 0,4 s. Sin informes de cierre en DiagnosticReports.
- La app de prueba leyó de la interfaz de djay real 140 BPM en los discos 3 y 4. Es lo de siempre: completa los datos con lo que muestra djay.
- Ajustes de Leo:
  - pulsar el interruptor en la prueba guardó «lucesOS2L»; se borró, y la prueba ya lo hace sola;
  - todo lo demás quedó igual;
  - la app instalada no se tocó.

## Etapa 5 con VoiceOver y la versión instalada (3 de diciembre de 2026)

Con autorización de Leo («Sí, hazla ahora») para mandar teclas y tomar el foco.

- Versión Release instalada (la anterior se cerró con Salir), firmada con su equipo y el mismo identificador.
- Pantalla Luces:
  - Comando + 7 dice «Luces».
  - Con el tabulador se leen todos los controles con su nombre y estado: los dos interruptores, «Decir la escena al dispararla», los ocho campos «Nombre de la escena N», los botones «Disparar Escena N», Estrobo, Apagón y Humo, «Cambiar de escena con la sección» y los menús «Escena en Intro» a «Escena en Outro».
  - Los controles que dependen de un interruptor apagado se saltan.
- Con el teclado:
  - Espacio en «Disparar Escena 1» dijo «Escena 1»;
  - Espacio en Estrobo dijo «Estrobo encendido» y «Estrobo apagado»;
  - en los menús, Escape cierra sin cambiar y Retorno elige (se guardó y se volvió a «Ninguna»).
- «Adelantar los tiempos» se lee «sin adelanto, Adelantar los tiempos, secuenciador», con su ayuda. Las flechas dicen cada valor, también con cinco pulsaciones rápidas seguidas (10 a 50 milisegundos y de vuelta).
- Al encender el envío, VO más flechas lee el estado completo: «Buscando SoundSwitch en esta Mac y en la red local...».
- Con un SoundSwitch simulado, la app instalada lo encontró por Bonjour. La pantalla pasó a «Conectado con SoundSwitch prueba.» y se anunciaron «Conectado con SoundSwitch» y «Se cortó la conexión con SoundSwitch». Esto confirma el permiso de red local y la entrada NSBonjourServices en la versión firmada. No llegaron tiempos porque djay no estaba reproduciendo, como corresponde.
- Detalle conocido, igual que en las pantallas ya aprobadas: en el Form agrupado, VO más flechas lee la etiqueta de un interruptor como texto y después el interruptor. Con el tabulador se lee una sola vez.
- Pantallas ya aprobadas, sin cambios:
  - Comando + 1 a 6 dicen su nombre y sus primeros controles se leen igual que antes;
  - la barra lateral con flechas funciona lenta y rápida (seis flechas seguidas terminan en «Luces» y en «En vivo»);
  - Ajustes se abre con Comando + coma y se cierra con Comando + W;
  - Comando + Q cerró la app en 0,2 s.
- Sin informes de cierre en DiagnosticReports.
- Se devolvieron los ajustes de Leo: se borraron todos los de luces que dejó la prueba (la app los vuelve a tomar por omisión, apagados). La app quedó abierta en segundo plano.

## Regresión con VoiceOver de la versión con tiempo y posición (3 de diciembre de 2026, noche)

Con autorización de Leo («Sí, hazla ahora») para mandar teclas y tomar el foco, en la app instalada, con VoiceOver activo, djay Pro con cuatro discos cargados y SoundSwitch real en Perform con el apagón puesto (la luz no se encendió).

- Comando + 1 a 7 dicen el nombre de cada pantalla.
- Barra lateral con flechas: cada fila se anuncia una por una, y también con seis flechas rápidas seguidas hacia arriba y hacia abajo.
- Luces con el tabulador y con Mayúsculas + tabulador: los interruptores y los nombres de escena se leen con su nombre y estado, igual que en la aprobación de la etapa 5.
- Flujo encadenado real:
  - Espacio en «Enviar el ritmo y la mezcla a SoundSwitch» dijo «activada» y la app se conectó con el SoundSwitch real («Conectado con SoundSwitch @ Mac-Studio-de-Leonardo.local.»).
  - Comando + 1 a En vivo; djay reprodujo el Disco 1 unos segundos y la app le envió a SoundSwitch unos 15 KB por segundo; se pausó y la pantalla volvió a «En pausa».
  - En vivo y Mezcla con el tabulador: cada botón y el menú se leen con su nombre. El menú «Dónde se hace la mezcla» se abre con Espacio, las flechas leen cada opción y Escape lo cierra sin cambiar.
  - Ajustes se abrió con Comando + coma y se cerró con Comando + W.
  - De vuelta en Luces, Espacio apagó el envío («desactivada») y se cerró la conexión con SoundSwitch.
  - Comando + Q cerró la app en 0,4 s, después de usarla; VoiceOver pasó a la ventana de Claude.
- Sin informes de cierre en DiagnosticReports (ni de la app, ni de djay, ni de VoiceOver, ni de SoundSwitch).
- Estado devuelto: envío a luces apagado (lucesOS2L en 0), djay en pausa, el menú de Mezcla sin cambiar, la app abierta otra vez en segundo plano. SoundSwitch sigue con el apagón puesto: hay que quitarlo la próxima vez que se usen las luces.

## Cierre de la etapa 5: reintentos graduales con SoundSwitch (3 de diciembre de 2026, noche)

- Cambio: si la conexión con SoundSwitch se corta o falla, `ClienteOS2L` espera 2, 4, 8, 16 y luego 30 segundos entre intentos, en vez de 2 segundos siempre. El conteo vuelve a empezar solo si la conexión duró al menos 10 segundos, para no golpear a SoundSwitch si se cae una y otra vez (en las pruebas del 3 de diciembre se cerró solo al recibir conexiones seguidas). Si SoundSwitch vuelve a anunciarse por Bonjour, la app se conecta enseguida, sin esperar.
- Pruebas nuevas:
  - las esperas (2, 4, 8, 16, 30 y valores raros);
  - cuándo se reinicia el conteo;
  - una prueba con red de verdad: un servicio OS2L de prueba anunciado por Bonjour corta cada conexión, y el cliente hace cuatro intentos separados por 2, 4 y 8 segundos (margen de 0,6 s). La prueba espera a ver su propio anuncio antes de arrancar el cliente, porque si no elige el SoundSwitch real de la Mac.
- 125 pruebas correctas, sin advertencias. Las mismas 125 con Thread Sanitizer y con Address + Undefined Behavior Sanitizer: sin informes.
- Versión Release firmada con su equipo e instalada. Flujo real por accesibilidad, sin teclas ni foco: pantalla Luces, encender el envío («Conectado con SoundSwitch @ Mac-Studio-de-Leonardo.local.»), Disco 1 de djay unos segundos (unos 15 KB por segundo hacia SoundSwitch), pausa, apagar el envío, salir (0,4 s) y volver a abrir en segundo plano. Sin informes de cierre.
- No se repitió la regresión con VoiceOver por teclado: el cambio no toca la interfaz, y la anterior se aprobó hoy mismo.
- Estado devuelto: envío a luces apagado, djay en pausa, la app abierta en segundo plano.

## Etapa 6: lista del set (3 de diciembre de 2026, noche)

- Cambio: la app anota la canción que más se oye (el disco principal) cuando lleva 30 segundos seguidos, con la hora en que empezó a oírse. Un archivo de texto por set en Música, «Registros AP-DJ», con capítulos para YouTube («00:00 Artista - Título», el primero siempre en 00:00, al menos 10 segundos entre capítulos), desfase del video y el detalle con hora, disco, BPM y Camelot. Pantalla Set (Comando + 8) y atajo global «Terminar el set».
- Escritura en una cola aparte, atómica y en orden; al salir se escribe de forma síncrona antes de cerrar. Los nombres de archivo no se pisan (« (2)») y no se aceptan nombres con barra.
- Auditoría:
  - la misma canción ya no se anota dos veces cuando el disco principal va y viene en una mezcla larga, ni cuando la misma canción está en los dos discos;
  - si djay manda el nombre después de anotar la canción, se completa la misma en vez de duplicarla;
  - se corrigieron dos cierres posibles que ya existían: un número OSC enviado como texto «inf» o «nan» (por ejemplo la duración) hacía caer la app al calcular la identidad de la canción, y un largo de loop absurdo (1e-300 o 1e300) al pasarlo a entero. Ahora se descartan.
- 142 pruebas correctas, sin advertencias (17 nuevas del set). Las mismas 142 con Thread Sanitizer y con Address + Undefined Behavior Sanitizer: sin informes. Sin informes de cierre en DiagnosticReports.
- Versión Release firmada e instalada. Prueba real sin teclas ni foco, con djay simulado por OSC (`herramientas/simular-set.py`) en un puerto de prueba (`-puertoOSC 10077`, sin cambiar el ajuste guardado):
  - tres canciones anotadas en 00:00, 00:51 y 01:42; la que sonaba bajito en los audífonos no se coló;
  - desfase de 5 segundos por accesibilidad: el archivo se reescribió (00:56 y 01:47);
  - «Copiar para YouTube» dejó los tres capítulos en el portapapeles (con acentos);
  - «Terminar el set» cerró el archivo con la hora de fin;
  - otro set y salir de la app: se cerró bien y el archivo quedó completo;
  - un set que termina solo: la música paró a las 20:43:31 y a los 5 minutos la pantalla decía «Último set … de 20:42 a 20:43» y el archivo quedó cerrado con esa hora de fin.
- Regresión con VoiceOver por teclado, con autorización de Leo («Sí, hazla ahora»), en la app instalada, con djay simulado en el puerto de prueba:
  - Comando + 1 a 8 dicen el nombre de cada pantalla, incluida «Set».
  - Barra lateral: cada fila se anuncia con las flechas, y con siete flechas seguidas queda anunciada la última.
  - Pantalla Set con el tabulador: «Terminar el set», «Copiar para YouTube» y «Abrir la carpeta de registros» con su ayuda (la de Terminar dice el atajo global); el campo y el secuenciador del desfase; el interruptor «Anotar las canciones del set activada»; la lista «Canciones del set, fila 1 de 3» con la canción entera.
  - Desfase con flechas: «1 segundo», «2 segundos», «1 segundo», «sin desfase».
  - Lista con flechas: cada canción completa (número, capítulo, hora, disco, BPM y Camelot), también con tres flechas rápidas.
  - Flujo encadenado: Espacio en «Abrir la carpeta de registros» abrió el Finder en «Registros AP-DJ» con el archivo del set; vuelta a la app; Espacio en «Copiar para YouTube» dejó los tres capítulos con acentos; Espacio en «Terminar el set» cerró el archivo («de 21:57 a 22:00»); el tabulador siguió a «Copiar para YouTube»; Escape no rompió nada; Ajustes con Comando + coma mostró el atajo «Opción + Mayúsculas + Comando + G. Funciona» y se cerró con Comando + W; Comando + Q cerró la app en 0,3 s.
  - Observado: después de recorrer la lista con flechas, el primer Mayúsculas + tabulador se quedó dentro de la lista (VoiceOver dijo «celda») y hizo falta un segundo para salir. Sin haber usado las flechas, salió con uno solo. Es el comportamiento de las listas de macOS; no se perdió el foco.
  - Sin informes de cierre en DiagnosticReports (ni de la app, ni de VoiceOver, ni del Finder).
  - Estado devuelto: la app abierta en segundo plano en su puerto de siempre (10000), luces apagadas, portapapeles vacío como estaba, la ventana del Finder cerrada y los archivos de prueba en la papelera.
- Pendiente: un set con djay real.

## Pendiente de comprobar

- Que los títulos con acentos de djay real se lean bien (las dos canciones cargadas no tenían acentos).
- Desconectar los audífonos de monitor mientras suena un aviso.
- Escuchar las pronunciaciones de las secciones y ajustar las que no suenen bien.
- Etapa 3: que Leo acepte el permiso de red local, si macOS se lo pide.
- Etapa 4 con djay real: si djay manda el nombre del efecto (`type`) al elegir otro efecto en el panel.
- Etapa 4 con la Xone:96 real: medir sus mensajes y aprender sus faders.
- Etapa 5 con SoundSwitch real y el Control One:
  - que acepte el saludo y siga el ritmo con la entrada VirtualDJ;
  - cómo se le enseñan las notas MIDI (el pie de la pantalla dice clic derecho en la escena);
  - qué partes de SoundSwitch se pueden usar con VoiceOver.

## Luces: tiempo y posición para SoundSwitch (3 de diciembre de 2026)

- Cambio: PuenteOS2L manda `get_time elapsed absolute`, `get_beatpos`, `get_filepath` (ruta inventada) y `get_firstbeat`, porque SoundSwitch 2.11.2 no lee el mensaje `beat`.
- 122 pruebas correctas (4 nuevas: ruta, posiciones, adelanto y valores raros). Thread Sanitizer, y Address más Undefined Behavior Sanitizer, sin avisos. Release sin advertencias, instalada. Sin informes de cierre en DiagnosticReports.
- Prueba real: djay, app y SoundSwitch con la luz de Leo; la luz cambió de color con las secciones. La regresión con VoiceOver de esta versión está en la sección siguiente.

## Versión en inglés y prueba final antes del instalador (3 y 4 de diciembre de 2026, noche)

- Cambio: la app habla y se muestra en inglés en los sistemas que no están en español. El español es el idioma de desarrollo (claves del catálogo) y el inglés es el de respaldo (`DEVELOPMENT_LANGUAGE = en`): un sistema en francés o alemán ve la app en inglés; uno en español de cualquier país, o con el español antes que otros idiomas, la ve en español. Números con `es_CR` o `en_US` fijos según el idioma, horas siempre de 24 horas. Lo que no se traduce: nombres de puertos MIDI, mensajes OSC y OS2L, claves de ajustes, la carpeta «Registros AP-DJ», las etiquetas de djay que se leen por accesibilidad y los mensajes del registro.
- Pruebas automatizadas en español: todas correctas, sin advertencias; también con Thread Sanitizer y con Address + Undefined Behavior Sanitizer, sin informes. En inglés (`-testLanguage en -testRegion US`) fallan solo las comprobaciones de textos en español, como se espera; se revisaron todas las salidas en inglés.
- Prueba real con la versión Release instalada, Leo autorizó usar toda la Mac («Puedes usar toda mi Mac a partir de ahora. Yo no la voy a tocar.»):
  - djay simulado por OSC en el puerto de prueba 10077 (sin cambiar el ajuste guardado): conexión, fin de pista, tempo con comparación, sección y carga de canción, en los dos idiomas, con decimales de cada idioma («122,4» y «122.4»).
  - Lista del set en los dos idiomas: archivo «Set 3 de diciembre de 2026, 23.00.txt» y «Set December 3, 2026, 23.00.txt», con capítulos y detalle en cada idioma.
  - Regresión con VoiceOver en los dos idiomas: Comando + 1 a 8, la barra lateral con flechas, el tabulador por cada pantalla, las cuatro páginas de Ajustes, Escape, Comando + W y Comando + Q (la app se cerró las cuatro veces).
- Anomalías encontradas y corregidas:
  - El aviso de tempo a veces no salía, en los dos idiomas (no era la traducción): al arrancar, la app completa lo que djay no mandó leyendo su pantalla; si eso llegaba mientras se movía el pitch (por ejemplo, el artista), la canción parecía otra y se perdía el cambio. Ahora completar un dato de la misma canción no reinicia los vigilantes de tempo, fin de pista (no repite un aviso ya dicho) ni secciones. 3 pruebas nuevas; con el simulador original salió 6 de 6 veces.
  - La frase del aviso de fin de pista quedaba guardada en inglés si se pasaba el foco por el campo con la app en inglés (SwiftUI vuelve a escribir el valor al salir del campo), y después aparecía en inglés con el sistema en español. Ahora la frase original se guarda siempre en su forma neutra y se muestra en el idioma de cada sistema. 1 prueba nueva.
  - Los nombres de escena por omisión guardados en español («Escena 1») se veían así en inglés. Ahora se muestran en el idioma actual. 1 prueba nueva.
- Resultados con las correcciones (versión Release instalada):
  - 151 pruebas correctas, sin advertencias; las mismas 151 con Thread Sanitizer y con Address + Undefined Behavior Sanitizer, sin informes.
  - Regresión con VoiceOver repetida completa en inglés y luego en español: en inglés el campo muestra «[deck], [seconds] seconds left» y lo guardado queda «[disco], quedan [segundos] segundos»; en español vuelve la frase en español, sin el botón «Volver a la frase original»; escenas «Scene 1» y «Escena 1» según el idioma.
  - Luces con SoundSwitch real y el Control One, en los dos idiomas (OS2L y escenas MIDI encendidos solo con argumentos de arranque, sin guardarlos): «Connected to SoundSwitch» y «Conectado con SoundSwitch»; Espacio en «Trigger Scene 1» y «Disparar Escena 1» dijo la escena; el estrobo se encendió y se apagó con su aviso («Strobe on» y «Strobe off», «Estrobo encendido» y «Estrobo apagado»).
  - Comprobación con la luz física (4 de diciembre, 00:02 a 00:04, en español): en una primera vuelta la luz no se encendió porque SoundSwitch había quedado en su pantalla de inicio, sin modo ni escenario, y con «Black Out» activado (no era la app). Con Perform, el escenario Demonstration y sin apagón, Leo confirmó que la luz se encendió y cambió de color.
  - Pantalla Set con un set simulado de tres canciones, en los dos idiomas: Copiar para YouTube dejó los tres capítulos con acentos en el portapapeles; el desfase con flechas dijo «1 second», «2 seconds» y «1 segundo», «2 segundos»; la lista con flechas leyó cada canción completa; Terminar el set cerró el archivo con la hora de fin y el desfase de 1 segundo; Comando + Q cerró la app.
  - Sin informes de cierre en DiagnosticReports (ni de la app, ni de VoiceOver, ni de SoundSwitch o djay).
  - Observado durante la prueba, no es un fallo: en los botones emergentes, la flecha abajo abre su menú (comportamiento de macOS); la prueba lo cerró sin elegir nada y los ajustes no cambiaron.
- Estado devuelto: los ajustes de Leo restaurados desde el respaldo, la app abierta en segundo plano en su puerto de siempre (10000), luces apagadas en la app, portapapeles devuelto y los sets de prueba en la papelera.

## Versión 0.2: licencia en Acerca de y manual (7 de diciembre de 2026, de madrugada)

- Cambio: la ventana Acerca de tiene un encabezado «Licencia» con el texto de la GPL versión 2 o posterior, un enlace «Código fuente en GitHub» (github.com/leoseguracr/AccessiblePartnerDJ) y otro al texto de la licencia en el sitio de GNU, con su ayuda para VoiceOver y traducción al inglés (herramientas/i18n/extra.tsv). La ventana pasó de 560 a 640 puntos de alto. Versión 0.2, compilación 2. LEEME y README del instalador con la sección de licencia.
- Manual nuevo en docs/manual: manual.md (fuente, escrito a partir de los textos y ayudas de cada pantalla) y construir.py, que genera manual.html, el cuerpo para WordPress y un PDF etiquetado con idioma, título, autor y marcadores (salida/, fuera de git). axe: 0 violaciones; PDF de 18 páginas.
- Pruebas: 151 correctas, sin advertencias; las mismas con Address + Undefined Behavior Sanitizer y con Thread Sanitizer, sin informes. PruebasIdioma pasa con los textos nuevos. Sin informes de cierre en DiagnosticReports.
- Instalador: Accessible-Partner-DJ-0.2-sin-notarizar.dmg firmado con Developer ID (universal). La notarización no se pudo hacer: el llavero ya no tiene el perfil de notarytool «notario-leo» («No Keychain password item found»). Hay que volver a crearlo (lo hace Leo) y correr construir-pkg.sh.
- Pendiente antes de entregar: regresión con VoiceOver de la ventana Acerca de (abrirla desde el menú, recorrer el encabezado y los dos enlaces) junto con el recorrido de siempre. No se hizo de noche para no hacer hablar a VoiceOver mientras Leo dormía.
- Sin commit, a la espera de Leo.
