# Pruebas con toques reales en el emulador (herramientas de la fase 5)

`adb shell input` solo hace **un** dedo. El juego necesita tres a la vez (joystick + acelerar + frenar), así que
estas herramientas mandan toques multitáctiles reales por la API gRPC local del emulador (127.0.0.1, solo tu PC).

| Archivo | Para qué |
|---|---|
| `emutouch.py` | Mandar toques con varios dedos (lee el puerto y la clave del emulador de su archivo `pid_*.ini`). |
| `drive.py`   | Piloto automático: lee la telemetría del juego (APK debug con `NV_TEL=true`) y conduce una vuelta con toques reales. |
| `ui.py`      | Pulsar botones por su texto y sacar capturas (uiautomator). |
| `runrace.sh` | Instalar, abrir la app y pulsar «Iniciar / Registrar vuelta». |

Preparación (una vez), en PowerShell, dentro de `scripts/emulador`:

```powershell
python -m venv venv
.\venv\Scripts\pip install grpcio grpcio-tools protobuf
mkdir gen
.\venv\Scripts\python.exe -m grpc_tools.protoc -I "$env:ANDROID_HOME\emulator\lib" --python_out=gen --grpc_python_out=gen `
  emulator_controller.proto emulated_bluetooth.proto emulated_bluetooth_device.proto snapshot_service.proto ui_controller_service.proto
```

Vuelta completa de prueba: `flutter build apk --debug --dart-define=NV_TEL=true`, instalar, y
`.\venv\Scripts\python.exe drive.py 20 3` (20 = esquina del joystick, 3 = rotación del emulador).
