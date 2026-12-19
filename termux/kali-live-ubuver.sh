#!/data/data/com.termux/files/usr/bin/bash
# Versión Termux de kali-live-ubuver. No requiere root.
set -euo pipefail
echo "kali-live-ubuver — versión Termux"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -f "$ROOT/README.md" ]; then head -20 "$ROOT/README.md"; fi
if [ $# -gt 0 ]; then
  echo "Ejecutando: $*"
  "$@"
else
  echo "Uso: ./kali-live-ubuver.sh <comando> [args...]"
  echo "Ejemplo: ./kali-live-ubuver.sh bash $ROOT/scripts/build.sh"
fi
