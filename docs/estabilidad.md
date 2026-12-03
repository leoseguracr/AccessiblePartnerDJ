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

## Pendiente de comprobar

- Que los títulos con acentos de djay real se lean bien (las dos canciones cargadas no tenían acentos).
- Desconectar los audífonos de monitor mientras suena un aviso.
- Escuchar las pronunciaciones de las secciones y ajustar las que no suenen bien.
- Etapa 3: que Leo acepte el permiso de red local, si macOS se lo pide.
