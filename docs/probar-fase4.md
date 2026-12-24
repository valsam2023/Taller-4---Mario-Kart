# Cómo probar la fase 4 (app con SQLite y sincronización)

Todo en PowerShell, desde la carpeta del proyecto.

## 1. Pruebas automáticas (no necesitan emulador ni Docker)
```powershell
cd mobile
flutter pub get
flutter analyze
flutter test
```
Resultado esperado: `No issues found` y `All tests passed` (49 pruebas).

## 2. Backend
```powershell
cd backend
docker compose up --build -d
curl.exe http://localhost:8081/health
```

## 3. Emulador y app
```powershell
flutter emulators --launch Pixel_9
cd mobile
flutter run -d emulator-5554
```
La app usa `http://10.0.2.2:8081/` (10.0.2.2 = tu computadora). Se cambia en **Ajustes**.

## 4. Recorrido (lo que se probó, con capturas en `docs/capturas-fase4/`)
1. Activa **modo avión** (arrastra desde arriba y toca el avión).
2. **Carrera** → «Iniciar / Registrar vuelta», espera más de 40 s, «Registrar vuelta». Repite (o usa «Vuelta de prueba válida»).
3. **Vueltas**: ambas salen *Pendiente*. Pulsa **Sincronizar**: avisa que no hay conexión y siguen pendientes.
4. Cierra la app del todo y ábrela: las vueltas siguen ahí.
5. Quita el modo avión → **Sincronizar**: pasan a *Sincronizada*. Vuelve a pulsar: «No había vueltas pendientes», sin duplicados.
6. **Carrera** → «Probar vuelta de 39000 ms» → **Sincronizar**: sale *Rechazada* con el motivo.
7. **Tabla** muestra siempre lo guardado en el celular; lo pendiente aparece como «provisional».

## 5. Comprobar en el servidor
```powershell
curl.exe "http://localhost:8081/leaderboard?track_id=colina_nevada"
cd backend
docker compose exec -T db sh -c 'psql -U $POSTGRES_USER -d $POSTGRES_DB -c "SELECT pilot_id, lap_ms FROM laps WHERE track_id=''colina_nevada'';"'
```
