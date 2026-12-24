# Arquitectura de Nieve Veloz

Tres partes que se hablan por una API pequeña: el **juego** (dentro de la app), la **app** (guarda todo en el celular) y el **servidor** (3 capas).

## 1. Vista general

```mermaid
flowchart LR
  subgraph Celular["Celular (Flutter)"]
    J["Juego 3D<br/>Three.js en WebView<br/>(todo empaquetado)"]
    F["App Flutter<br/>AppState + RaceSession"]
    S[("SQLite<br/>laps, leaderboard_cache, sync_state")]
    G["GameServer<br/>solo 127.0.0.1"]
    J -- "mensajes JSON (canal NV)" --> F
    G -- "sirve index.html, game.js, .glb" --> J
    F <--> S
  end
  subgraph Servidor["Servidor (Rust, Docker)"]
    P["presentation<br/>axum + JSON"] --> B["business<br/>RaceService + trait RaceRepository"]
    R["persistence<br/>PgRaceRepository / en memoria"] -. implementa .-> B
    R --> DB[("PostgreSQL")]
  end
  F -- "POST /sync/batch · GET /leaderboard (HTTPS)" --> P
```

## 2. Las 3 capas del servidor y por qué cada regla vive donde vive

```mermaid
flowchart TB
  P["presentation/ (capa 1)<br/>HTTP, JSON, códigos 200/201/400/409/422/503"]
  B["business/ (capa 2)<br/>reglas del juego"]
  R["persistence/ (capa 3)<br/>PostgreSQL con sqlx"]
  P --> B
  R --> B
```

| Regla | Capa | Por qué ahí |
|---|---|---|
| `lap_ms > 40000` | **business** (y un `CHECK` en la tabla como 2.ª defensa) | Es una regla del juego, no del formato ni de la base: se prueba sin servidor ni base. |
| Mismo UUID + mismos datos = resultado original; datos distintos = rechazo | **business** | Decide qué significa "repetida"; la base solo guarda. |
| Puntos 25-18-15-12-10-8-6-4-2-1 por el mejor tiempo de cada piloto; puesto 11+ = 0 | **business** (`ranking.rs`) | Es el reglamento; no depende de cómo se guarde. |
| Convertir JSON, traducir errores a códigos HTTP | **presentation** | Es el idioma del cable; si cambia (gRPC, otra ruta) el reglamento no se toca. |
| Guardar, leer, la hora del servidor (`clock_timestamp()`) | **persistence** | Detalle de PostgreSQL; el cursor de sincronización usa la hora del servidor, no la del celular. |

`business/` define el contrato (`RaceRepository`) y `persistence/` lo implementa (inversión de dependencias).
Una prueba automática **falla si `business/` importa `axum` o `sqlx`**, así que la separación no depende de la buena voluntad.

## 3. Sincronización sin internet (offline-first)

```mermaid
sequenceDiagram
  participant J as Juego (WebView)
  participant F as Flutter
  participant S as SQLite
  participant B as Backend
  J->>F: finish {run, lap_ms} (al cruzar la meta, checkpoints en orden)
  F->>S: INSERT vuelta (UUID, sync_status='pending') una sola vez por carrera
  Note over F,S: Funciona en modo avión: nada sale a la red
  F->>S: la tabla se lee SIEMPRE de SQLite primero
  Note over F: El usuario pulsa «Sincronizar»
  F->>B: POST /sync/batch (solo las pending)
  alt sin red / 503 / status error
    F->>S: siguen pending (se reintenta)
  else 200
    B-->>F: un resultado por vuelta
    F->>S: accepted o duplicate → synced · rejected → rejected (no se reenvía)
  end
  F->>B: GET /leaderboard?track_id&updated_after=hora del servidor
  F->>S: actualiza leaderboard_cache y sync_state
```

**Por qué UUID:** el celular crea el id; si la respuesta se pierde y reenvía, el servidor reconoce la misma vuelta y no la duplica.
**Por qué «rejected» no se reenvía:** el servidor ya dijo que esa vuelta es inválida; reenviarla no la arreglaría.

## 4. Estados de una vuelta en el celular

```mermaid
stateDiagram-v2
  [*] --> pending: cruza la meta (se guarda sola)
  pending --> synced: accepted / duplicate
  pending --> rejected: el servidor la rechaza (p. ej. ≤ 40000 ms)
  pending --> pending: sin red o fallo temporal
  synced --> [*]
  rejected --> [*]
```

Salir a mitad de carrera (✕ o botón atrás) **no crea ninguna fila**.

## 5. Datos

```mermaid
erDiagram
  LAPS_SERVIDOR {
    uuid id PK
    text pilot_id
    text track_id
    int lap_ms "CHECK > 40000"
    timestamptz recorded_at "hora del celular, informativa"
    timestamptz server_updated_at "hora del servidor, cursor de sync"
  }
  LAPS_CELULAR {
    text id PK "UUID"
    text pilot_id
    text track_id
    int lap_ms
    text sync_status "pending | synced | rejected"
    text reject_code
    text reject_reason
  }
  LEADERBOARD_CACHE {
    text track_id PK
    text pilot_id PK
    int rank
    int best_lap_ms
    int points
  }
  SYNC_STATE {
    text track_id PK
    text last_server_time
  }
  LAPS_CELULAR }o--|| LAPS_SERVIDOR : "mismo id al sincronizar"
```

## 6. El juego

- `physics.js` no conoce Three.js ni el DOM; paso fijo de 1/120 s, así que el tiempo de vuelta no depende de los fps. Se prueba con Node.
- Cada circuito = un `.json` (línea central, puertas, hielo, luz) que usan **a la vez** la física y Blender, para que no se desfasen.
- Los checkpoints se cruzan en orden y en el sentido correcto: sin atajos ni vueltas al revés.
- La WebView solo puede navegar a `127.0.0.1`; en release la app solo permite HTTP a `127.0.0.1` y exige HTTPS para el servidor.
