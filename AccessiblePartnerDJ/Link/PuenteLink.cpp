// Compila Ableton Link 4.1.1 (extensión en C abl_link) dentro de la app.
// El código de Link está en Externos/link y se incluye como cabecera de sistema
// (SYSTEM_HEADER_SEARCH_PATHS), para que sus advertencias no rompan la compilación.
// Licencia: GPL v2 (ver Externos/link/LICENSE.md).
#define LINK_PLATFORM_MACOSX 1
#include <abl_link.cpp>
