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

## Pendiente de comprobar

- Que los títulos con acentos de djay real se lean bien (las dos canciones cargadas no tenían acentos).
- Desconectar los audífonos de monitor mientras suena un aviso.
