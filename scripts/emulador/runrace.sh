#!/usr/bin/env bash
# Instala el APK (salvo con "noinstall"), abre la app y pulsa "Iniciar / Registrar vuelta".
# Uso:  APK=mobile/build/app/outputs/flutter-apk/app-debug.apk bash runrace.sh [noinstall]
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADB="${ADB:-adb}"
APK="${APK:-$HERE/../../mobile/build/app/outputs/flutter-apk/app-debug.apk}"
export PYTHONIOENCODING=utf-8
if [ "$1" != "noinstall" ]; then "$ADB" install -r "$APK" | tail -1; fi
"$ADB" shell am force-stop com.nieveveloz.nieve_veloz
"$ADB" shell am start -n com.nieveveloz.nieve_veloz/.MainActivity >/dev/null
sleep 6
for i in 1 2 3 4 5 6; do
  python "$HERE/ui.py" tap "Iniciar / Registrar" 2>/dev/null | grep -q "tap en" && break
  "$ADB" shell input swipe 540 1800 540 700 300; sleep 1
done
sleep 6
