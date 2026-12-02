#!/bin/zsh
# Compila Accessible Partner DJ en Release con el equipo de Leo, la instala en
# /Applications y la abre en segundo plano (sin quitar el foco).
set -euo pipefail
cd "$(dirname "$0")"

APP_NOMBRE="Accessible Partner DJ.app"
DESTINO="/Applications/$APP_NOMBRE"
mkdir -p build

xcodebuild build \
  -project AccessiblePartnerDJ.xcodeproj \
  -scheme AccessiblePartnerDJ \
  -configuration Release \
  -destination "platform=macOS" \
  -derivedDataPath build/release \
  > build/release.log 2>&1 || { grep -E "error:" build/release.log | head -20; echo "La compilación falló. Registro en build/release.log"; exit 1; }

if grep -E "^/.*\.swift:[0-9]+:[0-9]+: warning:" build/release.log; then
  echo "Hay advertencias de compilación"; exit 1
fi

# Cerrar la versión abierta, si la hay, antes de reemplazarla.
osascript -e 'tell application id "com.leocomunicaciones.AccessiblePartnerDJ" to quit' >/dev/null 2>&1 || true
sleep 2

rm -rf "$DESTINO"
cp -R "build/release/Build/Products/Release/$APP_NOMBRE" "$DESTINO"
codesign --verify --deep --strict "$DESTINO"
open -g "$DESTINO"
echo "Instalada en $DESTINO"
