#!/usr/bin/env bash
# Juega UNA vuelta completa de un circuito con toques reales (APK debug con NV_TEL=true ya instalado).
# Uso: bash vuelta_circuito.sh <id_circuito> "<Nombre del circuito>" "<Nombre del piloto>" [carpeta_capturas]
# Ej.:  bash vuelta_circuito.sh lago_helado "Lago Helado" "Chispa Roja" docs/capturas-fase6
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADB="${ADB:-adb}"; PY="${PY:-$HERE/venv/Scripts/python.exe}"
ID="$1"; TRACK="$2"; PILOT="$3"; SHOTS="${4:-}"
export PYTHONIOENCODING=utf-8 TRACK_ID="$ID"
"$ADB" logcat -c
"$ADB" shell am force-stop com.nieveveloz.nieve_veloz; "$ADB" shell am start -n com.nieveveloz.nieve_veloz/.MainActivity >/dev/null; sleep 6
python "$HERE/ui.py" tap "$PILOT" >/dev/null
OK=0
for i in 1 2 3 4 5; do
  if python "$HERE/ui.py" tap "$TRACK" 2>/dev/null | grep -q "tap en"; then OK=1; break; fi
  python "$HERE/ui.py" down
done
[ "$OK" = 1 ] || { echo "NO se pudo elegir el circuito $TRACK"; exit 3; }
for i in 1 2 3 4 5 6; do
  python "$HERE/ui.py" tap "Iniciar / Registrar" 2>/dev/null | grep -q "tap en" && break
  "$ADB" shell input swipe 540 1800 540 700 300; sleep 1
done
sleep 7
[ -n "$SHOTS" ] && "$ADB" exec-out screencap -p > "$SHOTS/${ID}_salida.png"
( sleep 28; [ -n "$SHOTS" ] && "$ADB" exec-out screencap -p > "$SHOTS/${ID}_conduciendo.png" ) &
"$PY" "$HERE/drive.py" 20 3 2>&1 | grep -E "META|layout" | cut -c1-90
wait
sleep 1; [ -n "$SHOTS" ] && "$ADB" exec-out screencap -p > "$SHOTS/${ID}_meta.png"
"$ADB" logcat -d -s flutter:I | grep -E "NV_FPS_FINISH|guard|saved" | tail -2 | cut -c1-120
