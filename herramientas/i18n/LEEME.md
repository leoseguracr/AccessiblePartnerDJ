# Traducción al inglés

El español es el idioma de desarrollo: las claves de `AccessiblePartnerDJ/Localizable.xcstrings` son los textos en español. El idioma de respaldo del paquete es el inglés (`DEVELOPMENT_LANGUAGE = en` en el destino de la app): una Mac en español ve la app en español y una en cualquier otro idioma, en inglés. Números, fechas, notas y la voz por omisión siguen el idioma de la app (`Motores/Idioma.swift`).

No se traducen: nombres de puertos y clientes MIDI, mensajes del protocolo OS2L, direcciones OSC, claves de UserDefaults, la carpeta «Registros AP-DJ», las etiquetas de djay que lee `CompletadorDjay` ni los mensajes del registro (Logger).

## Al agregar o cambiar textos

1. Envolver los textos nuevos en `String(localized:)` (los literales de `Text`, `Button`, `Toggle` y demás controles ya se traducen). `python3 herramientas/i18n/faltan.py` (desde la carpeta `AccessiblePartnerDJ`) lista los literales con texto que faltan.
2. Exportar: `xcodebuild -exportLocalizations -project AccessiblePartnerDJ.xcodeproj -localizationPath <carpeta> -exportLanguage en`.
3. `python3 herramientas/i18n/extraer.py "<carpeta>/en.xcloc/Localized Contents/en.xliff" lista.tsv` escribe `claves.json` y una lista numerada.
4. Poner la traducción de cada número en `en.txt` (`número|||traducción`; los espacios del borde los copia el script de la clave).
5. `python3 herramientas/i18n/construir_catalogo.py` arma `Localizable.xcstrings` (inglés y español) e `InfoPlist.xcstrings`, y comprueba que los marcadores de formato coincidan. La prueba `PruebasIdioma` lo vuelve a comprobar en el paquete compilado.
