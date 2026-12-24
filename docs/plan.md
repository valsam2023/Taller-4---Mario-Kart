# Nieve Veloz — Plan del proyecto

Juego 3D de carreras de trineos (estilo karts) con nieve y Navidad. Telemetría y tiempos de vuelta, backend en 3 capas y app móvil que funciona sin internet (offline-first). Todo original.

## 1. Árbol de carpetas

```
Taller-4---Mario-Kart/
├── CLAUDE.md                  # contexto y estado (para no perderlo con /clear)
├── README.md                  # fase 7
├── arquitectura.md            # fase 7 (diagramas Mermaid)
├── docs/
│   ├── plan.md                # este archivo
│   ├── decisiones.md          # decisiones menores y su porqué
│   ├── instalacion.md
│   ├── guion-demo.md          # fase 7
│   └── (VALIDACION.md va en la raíz)  # fase 8
├── backend/                   # Rust (fase 2)
│   ├── Cargo.toml  Dockerfile  docker-compose.yml  .env.example
│   ├── migrations/            # SQL de PostgreSQL
│   ├── src/
│   │   ├── main.rs            # arranque: lee config, conecta, ensambla capas
│   │   ├── lib.rs
│   │   ├── presentation/      # CAPA 1: HTTP (axum, JSON, códigos de estado)
│   │   ├── business/          # CAPA 2: reglas del juego (sin axum ni sqlx)
│   │   └── persistence/       # CAPA 3: PostgreSQL (sqlx) y repo en memoria
│   └── tests/                 # pruebas sin PostgreSQL
├── mobile/                    # Flutter + sqflite (fases 4-6)
│   ├── lib/                   # pantallas, base SQLite, sincronización
│   ├── assets/game/           # Three.js, juego HTML/JS y modelos .glb (sin CDN)
│   ├── android/  ios/
├── assets-src/                # archivos .blend (fases 3 y 6)
└── .claude/skills/            # skills de Blender (ignoradas por git)
```

### Responsabilidad de cada capa (backend)

| Capa | Hace | NO hace |
|---|---|---|
| **presentation** | Recibe HTTP, convierte JSON a datos, llama al servicio, traduce errores a códigos HTTP (200/201/400/409/422/503). | No decide reglas del juego, no toca la base. |
| **business** | Reglas: tiempo > 40000 ms, idempotencia por UUID, puntos 25-18-15-12-10-8-6-4-2-1, desempates, qué cambió desde `updated_after`. Define el trait `RaceRepository`. | No importa `axum` ni `sqlx` (lo vigila una prueba). No sabe qué es HTTP ni SQL. |
| **persistence** | Guarda y lee en PostgreSQL (`PgRaceRepository`) y en memoria (`InMemoryRaceRepository`, para pruebas). Pone la hora del servidor. | No valida reglas del juego. |

Las dependencias van en una sola dirección: `presentation → business ← persistence`. La capa de negocio es el centro y define el contrato (`RaceRepository`) que la persistencia implementa (inversión de dependencias). Por eso se puede probar todo sin PostgreSQL.

## 2. Contrato de la API

Todos los errores tienen la misma forma: `{"error": {"code": "...", "message": "..."}}`.
Los IDs `pilot_id` y `track_id` son texto `a-z 0-9 _` de 1 a 32 caracteres. `id` es un UUID generado por el celular.

### POST /laps — registra una vuelta (idempotente por `id`)

```json
// Petición
{ "id": "3f2b8c1e-5a4d-4e7a-9b21-0c6f1d2a8e11", "pilot_id": "luna", "track_id": "colina_nevada",
  "lap_ms": 52340, "recorded_at": "2026-12-24T18:30:00Z" }
// 201 Created (vuelta nueva)  /  200 OK (mismo id y mismos datos: se devuelve la original)
{ "id": "3f2b8c1e-...", "status": "accepted", "duplicate": false, "pilot_id": "luna",
  "track_id": "colina_nevada", "lap_ms": 52340, "server_updated_at": "2026-12-24T18:30:02.123456Z" }
```

| Código | `error.code` | Cuándo |
|---|---|---|
| 400 | `invalid_json` / `invalid_format` | JSON roto, falta un campo, UUID mal escrito |
| 409 | `id_conflict` | El `id` ya existe con datos distintos |
| 422 | `invalid_lap_time` | `lap_ms` ≤ 40000 (o absurdo, > 1 hora) |
| 422 | `invalid_field` | `pilot_id` o `track_id` con formato inválido |
| 503 | `temporary_failure` | La base no responde (el celular debe reintentar) |

### POST /sync/batch — vueltas pendientes; cada una se juzga sola

```json
// Petición (máx. 200 vueltas)
{ "laps": [ { "id": "…uuid1…", "pilot_id": "luna", "track_id": "colina_nevada", "lap_ms": 52340 },
            { "id": "…uuid2…", "pilot_id": "luna", "track_id": "colina_nevada", "lap_ms": 39000 } ] }
// 200 OK siempre que el lote sea JSON válido; el resultado va por vuelta
{ "results": [
  { "index": 0, "id": "…uuid1…", "status": "accepted",  "server_updated_at": "2026-12-24T18:31:00.5Z" },
  { "index": 1, "id": "…uuid2…", "status": "rejected", "code": "invalid_lap_time",
    "message": "lap_ms debe ser mayor que 40000" } ] }
```

`status` puede ser: `accepted` (nueva), `duplicate` (ya existía igual; cuenta como sincronizada), `rejected` (definitiva: el celular NO la reenvía) o `error` con `code: temporary_failure` (el celular la deja `pending`). Errores del lote completo: 400 `invalid_json`, 422 `batch_too_large`.

### GET /leaderboard?track_id=colina_nevada&updated_after=2026-12-24T18:00:00Z

`track_id` es obligatorio; `updated_after` es opcional (hora **del servidor**, la que devolvió `server_time` antes). Orden: mejor tiempo; empate → quien lo logró primero en el servidor; si aún empata, `pilot_id`.

```json
{ "track_id": "colina_nevada", "server_time": "2026-12-24T18:31:00.5Z",
  "entries": [
    { "rank": 1, "pilot_id": "luna",  "best_lap_ms": 52340, "points": 25, "laps_count": 3, "updated_at": "…" },
    { "rank": 2, "pilot_id": "pino",  "best_lap_ms": 54010, "points": 18, "laps_count": 1, "updated_at": "…" } ] }
```

Con `updated_after`, si **nada** cambió en ese circuito, `entries` viene vacío; si algo cambió, vienen todas las filas del circuito (porque un tiempo nuevo mueve los puestos y puntos de otros). Errores: 400 `missing_track_id`, 400 `invalid_timestamp`, 422 `invalid_field`.

## 3. Tablas

### PostgreSQL (`backend/migrations/0001_laps.sql`)

```sql
CREATE TABLE laps (
  id                UUID PRIMARY KEY,                -- lo crea el celular; garantiza idempotencia
  pilot_id          TEXT        NOT NULL,
  track_id          TEXT        NOT NULL,
  lap_ms            INTEGER     NOT NULL CHECK (lap_ms > 40000),   -- segunda defensa
  recorded_at       TIMESTAMPTZ,                     -- hora del celular (solo informativa)
  server_updated_at TIMESTAMPTZ NOT NULL DEFAULT now() -- hora del SERVIDOR (cursor de sync)
);
CREATE INDEX laps_track_best_idx   ON laps (track_id, pilot_id, lap_ms);
CREATE INDEX laps_track_updated_idx ON laps (track_id, server_updated_at);
```

### SQLite en el celular (`mobile/lib/data/`)

```sql
CREATE TABLE laps (
  id TEXT PRIMARY KEY,               -- UUID
  pilot_id TEXT NOT NULL, track_id TEXT NOT NULL, lap_ms INTEGER NOT NULL,
  recorded_at TEXT NOT NULL,
  sync_status TEXT NOT NULL DEFAULT 'pending' CHECK (sync_status IN ('pending','synced','rejected')),
  reject_code TEXT, reject_reason TEXT,   -- se muestra en pantalla si fue rechazada
  synced_at TEXT );
CREATE TABLE leaderboard_cache (        -- copia local de lo bajado del servidor
  track_id TEXT, pilot_id TEXT, rank INTEGER, best_lap_ms INTEGER, points INTEGER,
  laps_count INTEGER, updated_at TEXT, PRIMARY KEY (track_id, pilot_id));
CREATE TABLE sync_state (               -- cursor: última server_time recibida
  track_id TEXT PRIMARY KEY, last_server_time TEXT);
```

El leaderboard de pantalla sale de SQLite: caché del servidor + mejores tiempos locales aún `pending` (marcados como tales).

## 4. Sincronización offline

```mermaid
sequenceDiagram
  participant J as Juego (WebView)
  participant F as Flutter
  participant S as SQLite
  participant B as Backend
  J->>F: lap_ms al cruzar la meta (checkpoints OK)
  F->>S: INSERT vuelta (UUID, sync_status='pending')
  Note over F,S: Funciona en modo avión: nada sale a la red
  F->>S: leer leaderboard (siempre local primero)
  Note over F: El usuario pulsa «Sincronizar» (hay red)
  F->>S: SELECT vueltas pending
  F->>B: POST /sync/batch
  alt red caída / 503 / status error
    B--xF: fallo temporal
    F->>S: se quedan 'pending' (se reintenta luego)
  else respuesta 200
    B-->>F: results por vuelta
    F->>S: accepted/duplicate → 'synced'
    F->>S: rejected → 'rejected' + motivo (no se reenvía)
  end
  F->>B: GET /leaderboard?track_id&updated_after=last_server_time
  B-->>F: entries + server_time
  F->>S: actualizar leaderboard_cache y sync_state
```

## 5. Seis pilotos (originales)

| id | Nombre | Personalidad | Colores del trineo (carrocería / detalles) |
|---|---|---|---|
| `luna` | Luna Escarcha | Audaz y silenciosa; adora las curvas cerradas | Azul hielo `#7FD4F5` / blanco `#FFFFFF` |
| `pino` | Don Pino | Tranquilo y constante; nunca pierde la calma | Verde abeto `#1F6B3A` / dorado `#E8B923` |
| `chispa` | Chispa Roja | Impulsiva y alegre; acelera siempre a fondo | Rojo `#D8283A` / blanco `#FFFFFF` |
| `bruma` | Bruma | Misteriosa; aparece de la nada en las rectas | Violeta `#6B4FBB` / plata `#C9D1D9` |
| `turron` | Turrón | Goloso y bromista; choca, se ríe y sigue | Chocolate `#6F4A2F` / crema `#F3E3C3` |
| `estrella` | Estrella Polar | Líder nata; presume de ir primera | Amarillo `#F7C531` / azul marino `#16264A` |

## 6. Cinco circuitos de nieve (originales)

Todos son pistas cerradas con meta, bordes y 4-6 checkpoints; la vuelta de referencia dura **más de 40 s** (se ajusta la longitud en la fase 5/6 y se mide).

| id | Nombre | Ambiente | Dificultad | Obstáculos |
|---|---|---|---|---|
| `colina_nevada` | Colina Nevada | Colinas suaves, día claro, abetos nevados | Fácil | Curvas amplias, montículos de nieve en los bordes |
| `bosque_de_abetos` | Bosque de Abetos | Bosque con guirnaldas de luces cálidas, atardecer | Fácil-Media | Troncos caídos en las orillas, estrechamiento entre abetos |
| `lago_helado` | Lago Helado | Lago congelado, cielo violeta, poco agarre | Media | Parches de hielo (más deslizamiento), grietas decorativas, rocas |
| `pueblo_navidad` | Pueblo de Navidad | Aldea nocturna con casitas, luces y regalos gigantes | Difícil | Curvas en S entre casas, regalos como barreras, cruce de pista |
| `cumbre_aurora` | Cumbre de la Aurora | Cima de montaña con aurora boreal en el cielo | Difícil | Horquillas, pendientes, tramos de hielo, rocas y bordes cerrados |

## 7. Cómo se prueba cada fase

| Fase | Prueba |
|---|---|
| 1 | Revisión de este documento (contratos, tablas, diagramas). |
| 2 | `cargo test` (sin PostgreSQL) + `docker compose up` y pruebas reales con `Invoke-RestMethod`, incluido reenviar el mismo lote y reiniciar contenedores para ver que los datos sobreviven. |
| 3 | Capturas del trineo (frente, lado, atrás) desde Blender; conteo de triángulos < 5000; archivo .glb abre bien. |
| 4 | Tests de Flutter para SQLite y sincronización (con servidor falso) + prueba en emulador: guardar vuelta, modo avión, sincronizar contra el backend de Docker, ver estados pendiente/sincronizada/rechazada. |
| 5 | Jugar un circuito en el emulador: controles, checkpoints, colisiones, vuelta > 40 s, modo avión, fluidez (FPS). |
| 6 | Cada circuito y competidor se carga y se completa una vuelta; revisar presupuesto de triángulos y tamaño de la app. |
| 7 | Seguir `docs/guion-demo.md` de principio a fin con un APK release instalado. |
| 8 | Ejecutar app-store-compliance sobre `mobile/`, corregir críticos, documentar. |
