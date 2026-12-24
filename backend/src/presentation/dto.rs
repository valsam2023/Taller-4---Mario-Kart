//! DTO = formas del JSON que entra y sale. Son del protocolo, por eso están aquí.

use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::business::{Lap, Leaderboard, LeaderboardEntry, NewLap};

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct LapIn {
    pub id: Uuid,
    pub pilot_id: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: Option<DateTime<Utc>>,
}

impl From<LapIn> for NewLap {
    fn from(l: LapIn) -> Self {
        NewLap {
            id: l.id,
            pilot_id: l.pilot_id,
            track_id: l.track_id,
            lap_ms: l.lap_ms,
            recorded_at: l.recorded_at,
        }
    }
}

#[derive(Debug, Deserialize)]
pub struct BatchIn {
    // Cada vuelta llega como JSON "crudo" y se interpreta una por una: si UNA
    // está mal formada, las demás igual se procesan.
    pub laps: Vec<serde_json::Value>,
}

#[derive(Debug, Serialize)]
pub struct LapOut {
    pub id: Uuid,
    pub status: &'static str,
    pub duplicate: bool,
    pub pilot_id: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub server_updated_at: DateTime<Utc>,
}

impl LapOut {
    pub fn new(lap: Lap, duplicate: bool) -> Self {
        Self {
            id: lap.id,
            status: "accepted",
            duplicate,
            pilot_id: lap.pilot_id,
            track_id: lap.track_id,
            lap_ms: lap.lap_ms,
            server_updated_at: lap.server_updated_at,
        }
    }
}

/// Resultado de una vuelta dentro de un lote.
#[derive(Debug, Serialize)]
pub struct BatchItemOut {
    pub index: usize,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub id: Option<Uuid>,
    /// accepted | duplicate | rejected | error
    pub status: &'static str,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub code: Option<&'static str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub message: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub server_updated_at: Option<DateTime<Utc>>,
}

#[derive(Debug, Serialize)]
pub struct BatchOut {
    pub results: Vec<BatchItemOut>,
}

#[derive(Debug, Serialize)]
pub struct EntryOut {
    pub rank: u32,
    pub pilot_id: String,
    pub best_lap_ms: i64,
    pub points: u32,
    pub laps_count: i64,
    pub updated_at: DateTime<Utc>,
}

impl From<LeaderboardEntry> for EntryOut {
    fn from(e: LeaderboardEntry) -> Self {
        Self {
            rank: e.rank,
            pilot_id: e.pilot_id,
            best_lap_ms: e.best_lap_ms,
            points: e.points,
            laps_count: e.laps_count,
            updated_at: e.updated_at,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct LeaderboardOut {
    pub track_id: String,
    pub server_time: Option<DateTime<Utc>>,
    pub entries: Vec<EntryOut>,
}

impl From<Leaderboard> for LeaderboardOut {
    fn from(l: Leaderboard) -> Self {
        Self {
            track_id: l.track_id,
            server_time: l.server_time,
            entries: l.entries.into_iter().map(Into::into).collect(),
        }
    }
}
