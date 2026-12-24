//! Datos que circulan por la capa de negocio (sin nada de HTTP ni SQL).

use chrono::{DateTime, Utc};
use uuid::Uuid;

/// Vuelta que llega del celular, todavía sin validar.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NewLap {
    /// UUID creado por el celular: es la llave de idempotencia.
    pub id: Uuid,
    pub pilot_id: String,
    pub track_id: String,
    /// `i64` a propósito: así un -5 o un número enorme llegan hasta aquí y
    /// el servicio los rechaza con un mensaje claro, en vez de fallar antes.
    pub lap_ms: i64,
    /// Hora del celular. Solo informativa: nunca se usa para ordenar ni sincronizar.
    pub recorded_at: Option<DateTime<Utc>>,
}

/// Vuelta ya guardada.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Lap {
    pub id: Uuid,
    pub pilot_id: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: Option<DateTime<Utc>>,
    /// Hora del SERVIDOR en que se guardó. Es el cursor de `updated_after`.
    pub server_updated_at: DateTime<Utc>,
}

/// Resultado de registrar una vuelta que fue aceptada.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LapOutcome {
    pub lap: Lap,
    /// `true` si ya existía (mismo id y mismos datos): se devuelve la original.
    pub duplicate: bool,
}

/// Resumen por piloto en un circuito, tal como lo entrega el repositorio.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PilotBest {
    pub pilot_id: String,
    pub best_lap_ms: i64,
    /// Cuándo (hora del servidor) se guardó ese mejor tiempo: sirve de desempate.
    pub best_at: DateTime<Utc>,
    pub laps_count: i64,
    /// Última vez que este piloto guardó una vuelta en el circuito.
    pub last_update: DateTime<Utc>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LeaderboardEntry {
    pub rank: u32,
    pub pilot_id: String,
    pub best_lap_ms: i64,
    pub points: u32,
    pub laps_count: i64,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Leaderboard {
    pub track_id: String,
    /// Cursor para la próxima sincronización (hora del servidor). `None` si no hay datos ni cursor previo.
    pub server_time: Option<DateTime<Utc>>,
    pub entries: Vec<LeaderboardEntry>,
}
