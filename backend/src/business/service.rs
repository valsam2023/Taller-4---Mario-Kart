//! `RaceService`: casos de uso del juego.

use chrono::{DateTime, Utc};

use super::model::{LapOutcome, Leaderboard, NewLap};
use super::ranking::rank_pilots;
use super::repository::{InsertOutcome, RaceRepository, RepositoryError};

/// Una vuelta debe durar MÁS de esto (40000 no vale, 40001 sí).
pub const MIN_LAP_MS_EXCLUSIVE: i64 = 40_000;
/// Tope de cordura (1 hora). Evita números absurdos.
pub const MAX_LAP_MS: i64 = 3_600_000;

/// Por qué se rechazó algo. `code()` da un texto estable que la capa HTTP
/// y la app móvil usan; el negocio no sabe nada de números de estado HTTP.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum RaceError {
    InvalidLapTime(String),
    InvalidField(String),
    /// El mismo UUID ya existe pero con datos distintos.
    IdConflict,
    /// Falla técnica temporal: conviene reintentar.
    Temporary(String),
}

impl RaceError {
    pub fn code(&self) -> &'static str {
        match self {
            RaceError::InvalidLapTime(_) => "invalid_lap_time",
            RaceError::InvalidField(_) => "invalid_field",
            RaceError::IdConflict => "id_conflict",
            RaceError::Temporary(_) => "temporary_failure",
        }
    }

    pub fn message(&self) -> String {
        match self {
            RaceError::InvalidLapTime(m) | RaceError::InvalidField(m) => m.clone(),
            RaceError::IdConflict => {
                "ese id ya existe con datos distintos; una vuelta no se puede modificar".into()
            }
            RaceError::Temporary(_) => "fallo temporal del servidor, reintenta más tarde".into(),
        }
    }

    /// `true` si reenviar la misma vuelta más tarde podría funcionar.
    pub fn is_temporary(&self) -> bool {
        matches!(self, RaceError::Temporary(_))
    }
}

impl From<RepositoryError> for RaceError {
    fn from(e: RepositoryError) -> Self {
        RaceError::Temporary(e.0)
    }
}

/// Genérico sobre el repositorio: en producción es PostgreSQL, en pruebas memoria.
pub struct RaceService<R: RaceRepository> {
    repo: R,
}

impl<R: RaceRepository> RaceService<R> {
    pub fn new(repo: R) -> Self {
        Self { repo }
    }

    /// Registra una vuelta. Idempotente: reenviarla igual devuelve la original.
    pub async fn submit_lap(&self, lap: NewLap) -> Result<LapOutcome, RaceError> {
        validate(&lap)?;
        match self.repo.insert_lap_if_absent(&lap).await? {
            InsertOutcome::Inserted(saved) => Ok(LapOutcome { lap: saved, duplicate: false }),
            InsertOutcome::Existing(old) => {
                // Mismos datos de juego = reintento legítimo (p. ej. se cortó la
                // red tras guardar). Datos distintos = intento de cambiar una vuelta.
                if old.pilot_id == lap.pilot_id
                    && old.track_id == lap.track_id
                    && old.lap_ms == lap.lap_ms
                {
                    Ok(LapOutcome { lap: old, duplicate: true })
                } else {
                    Err(RaceError::IdConflict)
                }
            }
        }
    }

    /// Procesa un lote vuelta por vuelta: una inválida no afecta a las demás.
    /// Devuelve un resultado por cada vuelta, en el mismo orden.
    pub async fn submit_batch(&self, laps: Vec<NewLap>) -> Vec<Result<LapOutcome, RaceError>> {
        let mut results = Vec::with_capacity(laps.len());
        for lap in laps {
            results.push(self.submit_lap(lap).await);
        }
        results
    }

    /// Tabla del circuito. Los puestos y puntos se calculan SIEMPRE con todos los
    /// pilotos; `updated_after` solo decide si hay algo nuevo que devolver.
    pub async fn leaderboard(
        &self,
        track_id: &str,
        updated_after: Option<DateTime<Utc>>,
    ) -> Result<Leaderboard, RaceError> {
        validate_slug("track_id", track_id)?;
        let bests = self.repo.pilot_bests(track_id).await?;
        let newest = bests.iter().map(|b| b.last_update).max();
        let entries = rank_pilots(bests);

        // Un tiempo nuevo mueve los puestos y puntos de otros pilotos, así que si
        // algo cambió se manda la tabla completa; si nada cambió, vacía.
        let changed = match (updated_after, newest) {
            (None, _) => true,
            (Some(after), Some(newest)) => newest > after,
            (Some(_), None) => false,
        };

        Ok(Leaderboard {
            track_id: track_id.to_string(),
            server_time: newest.or(updated_after),
            entries: if changed { entries } else { Vec::new() },
        })
    }
}

fn validate(lap: &NewLap) -> Result<(), RaceError> {
    validate_slug("pilot_id", &lap.pilot_id)?;
    validate_slug("track_id", &lap.track_id)?;
    if lap.lap_ms <= MIN_LAP_MS_EXCLUSIVE {
        return Err(RaceError::InvalidLapTime(format!(
            "lap_ms debe ser mayor que {MIN_LAP_MS_EXCLUSIVE} (recibido {})",
            lap.lap_ms
        )));
    }
    if lap.lap_ms > MAX_LAP_MS {
        return Err(RaceError::InvalidLapTime(format!(
            "lap_ms no puede superar {MAX_LAP_MS} (recibido {})",
            lap.lap_ms
        )));
    }
    Ok(())
}

/// Identificadores: 1 a 32 caracteres entre a-z, 0-9 y guion bajo.
fn validate_slug(field: &str, value: &str) -> Result<(), RaceError> {
    let ok = !value.is_empty()
        && value.len() <= 32
        && value.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_');
    if ok {
        Ok(())
    } else {
        Err(RaceError::InvalidField(format!(
            "{field} debe tener 1-32 caracteres entre a-z, 0-9 y _"
        )))
    }
}
