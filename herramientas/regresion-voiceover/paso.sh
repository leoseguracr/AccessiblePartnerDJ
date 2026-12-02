#!/bin/zsh
# Un paso de la prueba con VoiceOver: comprueba que la app está al frente, pulsa las teclas
# y muestra lo que dijo VoiceOver y dónde quedó el foco del teclado.
# Uso: paso.sh <segundos de escucha> <tecla> [<tecla> ...]
#   tecla: código numérico (por ejemplo 125 = flecha abajo, 48 = tabulador) o cmd:<código>.
B=${0:A:h}/bin
seg=$1; shift
lsappinfo info -only name "$(lsappinfo front)" | grep -q '"Accessible Partner DJ"' || { echo "  LA APP NO ESTÁ AL FRENTE"; exit 1; }
$B/voz $seg &
escucha=$!
sleep 0.15
for t in "$@"; do
  if [[ $t == cmd:* ]]; then $B/teclascmd ${t#cmd:}; else $B/teclas $t 1 120; fi
done
wait $escucha
echo "  foco: $($B/foco)"
