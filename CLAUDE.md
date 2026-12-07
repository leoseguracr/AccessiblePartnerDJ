# Accessible Partner DJ: reglas para Claude

App para macOS que acompaña al DJ: escucha el OSC de djay Pro 6 y lo convierte en avisos de voz y tonos, reloj MIDI para hardware externo y control de luces. Sucesora de Finish Song (que sigue en ~/Documents/Cloude/FinishSong). El plan por etapas está en `docs/plan-etapas.md`.

## Quién es el dueño

- Leo Segura, de Costa Rica: periodista, DJ y persona con discapacidad visual que usa VoiceOver en Mac e iPhone. Usuario avanzado, no programador: construye apps con IA. Tiene Apple Developer Program individual (equipo 63GGJ65TL4).

## Cómo responderle

- Siempre en español, sin excepción, también en resúmenes finales y mensajes de commit.
- Lo importante primero. Respuestas cortas, claras y directas. Sin tablas, sin emojis ni símbolos decorativos.
- Un tema y una pregunta por mensaje.
- Instrucciones paso a paso que no dependan de pistas visuales, nombrando teclas y menús como se dicen.

## Cómo trabajar

- Avanzar de forma proactiva. Pedir confirmación solo de nombres, datos de contacto y decisiones de diseño.
- Las etapas se cierran en orden; no mezclar ni adelantar etapas.
- Si falla una compilación, leer el error y corregirlo sin pedirle nada a Leo.
- Repositorio público en GitHub (licencia GPL v2 o posterior): leoseguracr/AccessiblePartnerDJ. Commit o push solo cuando Leo lo pida. La CI compila sin firmar en cada push.
- Pruebas que manden teclas o tomen el foco, solo con la Mac libre o con autorización explícita de Leo. Abrir la app con `open -g` para no quitarle el foco.
- Las compilaciones se firman con el equipo de Leo y el identificador fijo `com.leocomunicaciones.AccessiblePartnerDJ`, para que el permiso de Accesibilidad se acepte una sola vez. No usar `tccutil reset`.

## Calidad y estabilidad (obligatorio)

En cada etapa o cambio importante, antes de entregar:

- Compilar sin advertencias, con Swift 6 y las advertencias tratadas como errores.
- Revisar los callbacks de los marcos del sistema que corren en otros hilos (Network, AVFoundation, Core Audio, Core MIDI, notificaciones). Nada aislado en el actor principal se ejecuta desde esos hilos.
- Sin desenvolvimientos forzados, `try!` ni `as!`.
- Manejar errores y casos límite: puerto ocupado, djay cerrado, OSC que deja de llegar, dispositivo de audio o MIDI que desaparece, permisos negados.
- Thread, Address y Undefined Behavior Sanitizer recorriendo la app.
- Pruebas automatizadas (las pruebas no abren el receptor OSC ni hablan).
- Revisar `~/Library/Logs/DiagnosticReports`.
- Salir de la app siempre funciona, con un vigilante que garantiza el cierre.
- Informe en `docs/estabilidad.md`.

## Reglas de accesibilidad (obligatorias)

- Accesibilidad primero: APIs nativas de SwiftUI y AppKit, etiquetas, valores y pistas en español, encabezados para el rotor.
- VoiceOver siempre dice el elemento elegido con flechas o teclado, también con pulsaciones rápidas y durante animaciones. El foco accesible pasa de inmediato; lo visual se anima aparte.
- Ninguna característica nueva puede romper lo ya aprobado ni la accesibilidad. Nunca descartar en silencio lo que la persona agregó o eligió.
- Nunca un botón u otro control dentro de una fila accesible.
- No cambiar la estructura de la lista que tiene el foco mientras la persona está en ella. Los datos en vivo se actualizan con moderación (no 60 veces por segundo en la interfaz).
- Ningún mensaje importante queda solo en pantalla: se anuncia.
- Todo se puede hacer con teclado. Ninguna tecla suelta cierra la app.
- Los avisos de la app no tapan a VoiceOver y pueden ir por otra salida de audio.
- Antes de entregar cada cambio de interfaz: regresión con VoiceOver activo en la app real, recorriendo flujos encadenados reales (abrir, usar con djay sonando, volver y salir), no solo pantallas sueltas.
- Ícono por capas en formato Icon Composer.

## Idiomas

La app está en español e inglés: español en una Mac en español, inglés en cualquier otro idioma. Todo texto nuevo que vea o escuche la persona va en `String(localized:)` (o en un control de SwiftUI con literal) y con su traducción en `AccessiblePartnerDJ/Localizable.xcstrings`; el procedimiento está en `herramientas/i18n/LEEME.md`. Las pruebas corren en español (idioma del esquema) y `PruebasIdioma` falla si un texto queda sin inglés o con marcadores distintos.

## Datos de djay Pro 6 por OSC

- Ajustes de djay, luego Avanzado, luego "Activar OSC": dirección IP y puerto del receptor (UDP). djay solo envía; no recibe órdenes.
- Manual: https://help.algoriddim.com/user-manual/djay-pro-mac/settings/osc
- Comprobado el 2 de diciembre de 2026 en la Mac de Leo: llegan paquetes `#bundle` unas 50 veces por segundo; los valores numéricos son `float`; con los discos vacíos se envían meter, time, bar, beat, phase y barPhase de los cuatro discos.
- No se envían: porcentaje de pitch (se calcula con playback/bpm y song/bpm), sync, key lock, hot cues ni tiempo restante (se calcula con duration y time).
- Solo se envían de forma continua meter, time, bar, beat, phase y barPhase. Todo lo demás (song/title, duration, bpm, key, playback/playing, playback/bpm) se envía solo cuando cambia. Comprobado el 2 de diciembre de 2026: con la app abierta después de cargar canciones, no llega ni el título ni si el disco suena. Por eso la app deduce "sonando" de que avance time (`DetectorReproduccion`) y, con permiso de Accesibilidad, lee una vez los datos de la interfaz de djay (`CompletadorDjay`). Un disco en pausa al principio envía time 0, igual que uno vacío.
- Secciones (comprobado con djay real el 2 de diciembre de 2026): `playback/segment/type` y `playback/segment/upcomingType` llegan como texto en inglés, solo cuando cambian, justo en el tiempo 1 del compás en que empieza la sección (barPhase 0,0). No traen cuándo termina la sección. Valores vistos: Groove, Buildup, Drop, Breakdown, Break, Outro y Trim (la cola final; después de Trim, upcomingType llega vacío). Las secciones duran múltiplos de 8 compases, pero la cuadrícula no empieza en el compás 1 (en una canción cambiaban en 67, 75, 91, 107...; en otra, en 90, 106, 122): los avisos de frase se cuentan desde el último cambio de sección, no con compás % 8. Al saltar o mover la posición, también con el disco en pausa, llegan cambios de sección en ráfaga y a veces repetidos: solo se anuncian con el disco sonando y la posición avanzando sin saltos.
- Textos de accesibilidad de djay útiles para eso (en español): "Título, Disco N", "Artista, Disco N", "Duración, Disco N" (texto fijo, total), "Tonalidad, Disco N" (Camelot, Open Key o musical), botón "130.0, Disco N" (BPM actual), menú " 0.0%, Disco N" y deslizador "Tempo, Disco N" (pitch). Leerlos recorre solo los grupos de la ventana, sin menús ni biblioteca: djay responde lento mientras suena (unos 8 ms por consulta).

## Prueba con VoiceOver

Herramientas en `herramientas/regresion-voiceover` (compilar con `swiftc -O <archivo>.swift -o bin/<nombre>`): `paso.sh <segundos> <teclas>` pulsa teclas en la app y muestra lo que dijo VoiceOver y el foco; `djay` acciona controles de djay por accesibilidad (reproducir, deslizador de tempo) sin tomar el foco. Solo con la Mac libre o con autorización explícita de Leo. No usar comandos "move" del cursor de VoiceOver por AppleScript.
