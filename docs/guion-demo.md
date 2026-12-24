# Guion de la demo (≈ 6 minutos)

Todo se ejecutó tal cual está escrito (ver resultados en la sección «Verificado»). Se usa el puerto 8081 de esta computadora; si usas 8080, cámbialo.

## 0. Preparación (una vez)
```powershell
cd backend; docker compose up --build -d; cd ..
Invoke-RestMethod http://localhost:8081/health                # → ok
cd mobile; flutter build apk --release; cd ..                  # mobile\build\app\outputs\flutter-apk\app-release.apk
adb install -r mobile\build\app\outputs\flutter-apk\app-release.apk
adb reverse tcp:8081 tcp:8081      # el celular ve el servidor del PC como http://127.0.0.1:8081/ (único HTTP que permite el release)
```
En la app: **Ajustes → URL del servidor** → `http://127.0.0.1:8081/`.

## 1. El servidor y sus reglas (idempotencia reenviando el MISMO UUID)
```powershell
.\scripts\demo-api.ps1 -Api http://localhost:8081
```
Qué decir y qué se ve:
1. `201` vuelta nueva. 2. **Mismo UUID y mismos datos → `200` y `duplicate: true`** (no se duplica). 3. Mismo UUID con otros datos → `409 id_conflict`. 4. `39000 ms` → `422 invalid_lap_time`. 5. Un lote con una nueva, una repetida y una inválida → `accepted / duplicate / rejected`. 6. La tabla con puntos 25, 18…

## 2. La app sin internet
1. Activa **modo avión** (`adb shell cmd connectivity airplane-mode enable`).
2. Menú: elige **Don Pino** y **Bosque de Abetos** → **Iniciar / Registrar vuelta** (gira a horizontal, cuenta 3-2-1).
3. Conduce una vuelta: joystick + ACELERAR + FRENAR, 5 puntos de control en orden. Al cruzar la meta: «Guardada en tu celular (pendiente de sincronizar)».
4. Prueba salir con ✕ a mitad de otra carrera: **no se guarda nada**.
5. Pestaña **Vueltas**: la vuelta está *pendiente*. Cierra y abre la app: sigue ahí (SQLite).

## 3. Sincronizar
1. Quita el modo avión (`adb shell cmd connectivity airplane-mode disable`).
2. **Vueltas → Sincronizar**: pasa a *sincronizada*. Púlsalo otra vez: no cambia nada (no duplica).
3. Comprueba en el servidor:
```powershell
Invoke-RestMethod "http://localhost:8081/leaderboard?track_id=bosque_de_abetos" | ConvertTo-Json -Depth 4
```
4. Pestaña **Tabla**: aparece la clasificación con puntos.

## 4. Datos que sobreviven
```powershell
.\backend\scripts\probar-reinicio.ps1     # reinicia los contenedores y comprueba que las vueltas siguen
```

## Verificado
Ver `docs/validacion-tiendas.md` y la sección final de `CLAUDE.md` para fechas y resultados de la ejecución real.
