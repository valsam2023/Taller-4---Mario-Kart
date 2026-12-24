#!/usr/bin/env bash
# Abre la carrera N veces (por defecto 5) en un circuito y sale con el botón ATRÁS de Android, buscando el aviso
# "Nieve Veloz no responde" (ANR). Cada intento DEBE abrir la carrera en horizontal; si no, la prueba falla.
# Uso: bash abrir_carrera_n_veces.sh "<Nombre del circuito>" [N] [segundos_en_carrera]
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ADB="${ADB:-adb}"; export PYTHONIOENCODING=utf-8
TRACK="${1:-Bosque de Abetos}"; N="${2:-5}"; WAIT="${3:-15}"
T0=$("$ADB" shell "date '+%m-%d %H:%M:%S'" | tr -d '\r'); fails=0
for n in $(seq 1 "$N"); do
  "$ADB" shell am force-stop com.nieveveloz.nieve_veloz; "$ADB" shell am start -n com.nieveveloz.nieve_veloz/.MainActivity >/dev/null; sleep 6
  ok=0; for i in 1 2 3 4 5; do python "$HERE/ui.py" tap "$TRACK" 2>/dev/null | grep -q "tap en" && { ok=1; break; }; python "$HERE/ui.py" down; done
  for i in 1 2 3 4 5 6; do python "$HERE/ui.py" tap "Iniciar / Registrar" 2>/dev/null | grep -q "tap en" && break; "$ADB" shell input swipe 540 1800 540 700 300; sleep 1; done
  sleep "$WAIT"
  rot=$("$ADB" shell dumpsys window | grep -m1 -o 'mCurrentRotation=[A-Z_0-9]*' | cut -d= -f2)
  "$ADB" shell input keyevent KEYCODE_BACK; sleep 6
  rot2=$("$ADB" shell dumpsys window | grep -m1 -o 'mCurrentRotation=[A-Z_0-9]*' | cut -d= -f2)
  anr=$("$ADB" logcat -d -b all -v time | awk -v t0="$T0" '/ANR in com.nieveveloz|am_anr.*nieveveloz/ { if (substr($0,1,14) >= t0) c++ } END { print c+0 }')
  land=0; [ "$rot" = "ROTATION_90" -o "$rot" = "ROTATION_270" ] && land=1
  back=0; [ "$rot2" = "ROTATION_0" ] && back=1
  [ "$land" = 1 -a "$back" = 1 -a "$anr" = 0 ] && r=OK || { r=FALLO; fails=$((fails+1)); }
  echo "intento $n: $r  (carrera abierta en horizontal=$land, atrás vuelve al menú=$back, ANR nuevos=$anr)"
done
echo "RESULTADO: $((N-fails)) de $N intentos bien"
[ "$fails" = 0 ]
