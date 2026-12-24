# CLAUDE.md — Taller 4 (juego de carreras 3D, 3 capas + app móvil + Blender)

## Contexto
- Estudiante principiante, Windows 11. Hablar en español, palabras sencillas, explicar el porqué.
- Repo: https://github.com/valsam2023/Taller-4---Mario-Kart
- Entregables: (1) link del repo, (2) video del funcionamiento (lo graba ella), (3) validación con https://github.com/mjmirza/app-store-compliance.
- Nombre: **Nieve Veloz**. Tema del curso: carreras de trineos estilo karts, nieve y Navidad. Todo original (nada de Nintendo).
- Autonomía dada: fases 1 y 2 seguidas, commit+push al final de cada una, parar tras la fase 2. Detalles menores en docs/decisiones.md; preguntar solo si cuesta dinero, borra datos o cambia requisitos.

## Forma de trabajar
- Por fases. Al terminar: qué se hizo, cómo probarlo, y ESPERAR aprobación.
- No decir que algo funciona sin ejecutarlo. Reportar fallos.
- No borrar/sobrescribir nada existente sin preguntar. No aceptar licencias ni escribir contraseñas.
- Si hace falta admin, clic, licencia o reinicio: parar y decir qué hacer.
- Commit + push al terminar cada fase aprobada. Nunca subir secretos, .env ni IPs personales.
- Personajes, nombres y diseños originales (nada de Nintendo).
- NO instalar blenderwright (choca con el puerto del MCP de Blender).

## Arquitectura
- backend/ (Rust, axum, serde, sqlx+PostgreSQL, uuid, chrono, Docker Compose), 3 capas:
  - presentation/: POST /laps, POST /sync/batch, GET /leaderboard?track_id&updated_after (hora del servidor).
  - business/: RaceService + trait RaceRepository. PROHIBIDO importar axum/sqlx. lap_ms > 40000. Mismo UUID+mismos datos = resultado original; datos distintos = rechazo. Puntos 25,18,15,12,10,8,6,4,2,1 por mejor tiempo de cada piloto por circuito; puesto 11+ = 0.
  - persistence/: PgRaceRepository.
  - Pruebas: cargo test sin PostgreSQL (repo en memoria): 11 pilotos, tiempo inválido, UUID repetido, test que falla si business/ importa axum/sqlx.
- mobile/ (Flutter + sqflite, Android e iOS; se prueba en Android): Three.js en WebView, todo empaquetado (sin CDN, funciona en modo avión); WebView -> Flutter -> SQLite; selector piloto/circuito; botón "Iniciar / Registrar vuelta"; joystick + acelerar/frenar; checkpoints; cada circuito > 40 s; vuelta guardada con UUID y sync_status='pending'; leaderboard lee primero SQLite; "Sincronizar" marca synced/rejected (rechazadas no se reenvían; fallos temporales siguen pending); URL backend configurable (10.0.2.2 emulador); release: HTTP solo a 127.0.0.1; botón de vuelta 39000 ms solo en debug.
- assets-src/ (.blend) y mobile/assets/game/models/ (.glb): 1 vehículo base <5000 tris, 6 competidores, 5 circuitos.
- Docs: README.md, arquitectura.md (Mermaid), docs/guion-demo.md, docs/validacion-tiendas.md.

## Fases
1. Plan y árbol de carpetas
2. Backend, pruebas y Docker
3. Vehículo base en Blender (capturas frente/lado/atrás)
4. App con SQLite y sync, sin 3D
5. Un vehículo y un circuito jugables
6. Demás competidores y circuitos
7. Documentación, guion de demo, APK release probado
8. app-store-compliance sobre mobile/ (sin instalar su hook), corregir críticos, documentar

## Estado actual
- Paso 0 y fase 1 (plan): hechos. Fase 2 (backend): HECHA el 2026-12-24 (27 pruebas cargo test OK; Docker probado con scripts/probar-api.ps1 y probar-reinicio.ps1). Esperando aprobación para la fase 3.
- Fase 3 (trineo base): HECHA y aprobada. Trineo v2 mejorado (2504 tris, 5 materiales, grupos Trineo y Piloto): assets-src/trineo_base.blend y mobile/assets/game/models/trineo_base.glb; capturas en docs/capturas-fase3/. Fase 4 (app con SQLite y sync, sin 3D): HECHA el 2026-12-24 (49 pruebas `flutter test`; probada en emulador Pixel_9: 2 vueltas en modo avión, cerrar/abrir, sync dos veces sin duplicar, 39000 ms rechazada; capturas en docs/capturas-fase4/; guía en docs/probar-fase4.md). Esperando aprobación para la fase 5.
- Backend local: `cd backend; docker compose up --build -d` (API en http://localhost:8081 porque 8080 lo usa Oracle TNSLSNR; el .env real no se sube). Pruebas: `cargo test` y `.\scripts\probar-api.ps1`.
- App: `cd mobile; flutter test`; `flutter emulators --launch Pixel_9`; `flutter run -d emulator-5554` (URL por defecto http://10.0.2.2:8081/). ndkVersion = "30.0.16248370" ya puesto (decisión 17). Pendiente: HTTPS por proxy en la fase 7.
