#!/usr/bin/env bash
# Prueba de regresión de animaciones y mecánicas (Animator del MMIM). Todos los casos en paralelo,
# headless y sin render (--headless --fixed-fps 60: misma lógica, fotograma a fotograma, sin esperar).
#
#   tools/regresion.sh            compara con port_tests/baseline/ (código 1 si algo falla)
#   tools/regresion.sh --base     regenera la línea base con el estado actual
#   tools/regresion.sh fire leaf  solo esos casos
#
# Variables: GODOT (binario), FIXTURE (ROM), MOD_ASSETS, WII_DIR, OUT (carpeta de logs).
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/home/claude/guardado/godot/Godot_v4.7.2-stable_linux.x86_64}"
export FIXTURE="${FIXTURE:-/mnt/user-data/uploads/0434_-_New_Super_Mario_Bros___USA_.nds}"
export MOD_ASSETS="${MOD_ASSETS:-$( [ -d /home/claude/res/mod_assets ] && echo /home/claude/res/mod_assets || echo /mnt/user-data/uploads/generar_mod_assets/mod_assets)}"
export WII_DIR="${WII_DIR:-/mnt/user-data/uploads/New Super Mario Bros. Wii (USA) (En,Fr,Es) (Rev 2)/Archivos nsmbwii/DATA/files}"
export ANIMLOG=1
OUT="${OUT:-/tmp/regresion}"
BASE=""
CASOS=()
for a in "$@"; do
  if [ "$a" = "--base" ]; then BASE="--base"; else CASOS+=("$a"); fi
done
[ ${#CASOS[@]} -eq 0 ] && CASOS=(small big fire ice leaf shell hammer propeller mini climb carry swim star knock)
mkdir -p "$OUT"
# Caché de clases de Godot (solo la primera vez en un clon nuevo).
[ -f .godot/global_script_class_cache.cfg ] || timeout 300 "$GODOT" --headless --editor --quit --path . >/dev/null 2>&1
t0=$(date +%s)
for c in "${CASOS[@]}"; do
  CASO="$c" timeout 120 "$GODOT" --headless --path . --fixed-fps 60 res://port_tests/regresion.tscn > "$OUT/$c.log" 2>&1 &
done
wait
echo "== ${#CASOS[@]} casos en $(( $(date +%s) - t0 )) s (logs en $OUT)"
python3 tools/validar_registro.py || true
python3 tools/catalogo/catalogo.py "$MOD_ASSETS" data/catalogo.json --check > "$OUT/catalogo.log" 2>&1 && echo "catálogo OK" || { echo "CATÁLOGO CON PROBLEMAS:"; grep "^ -" "$OUT/catalogo.log"; }
python3 tools/regresion_cmp.py "$OUT" port_tests/baseline $BASE "${CASOS[@]}"
