//! Repositorio en memoria: lo usan las pruebas para no necesitar PostgreSQL.
//! Imita a PostgreSQL: hora del servidor puesta por el almacén y con precisión de microsegundos.

use std::collections::HashMap;
use std::sync::Mutex;

use chrono::{DateTime, Duration, SubsecRound, Utc};
use uuid::Uuid;

use crate::business::{InsertOutcome, Lap, NewLap, PilotBest, RaceRepository, RepositoryError};

#[derive(Default)]
struct State {
    laps: HashMap<Uuid, Lap>,
    last_stamp: Option<DateTime<Utc>>,
}

#[derive(Default)]
pub struct InMemoryRaceRepository {
    state: Mutex<State>,
}

impl InMemoryRaceRepository {
    pub fn new() -> Self {
        Self::default()
    }
}

impl RaceRepository for InMemoryRaceRepository {
    async fn insert_lap_if_absent(&self, lap: &NewLap) -> Result<InsertOutcome, RepositoryError> {
        // El candado nunca se mantiene a través de un `.await` (aquí no hay ninguno).
        let mut st = self.state.lock().map_err(|_| RepositoryError("lock envenenado".into()))?;
        if let Some(old) = st.laps.get(&lap.id) {
            return Ok(InsertOutcome::Existing(old.clone()));
        }
        // Hora estrictamente creciente: dos vueltas nunca comparten instante,
        // así los desempates por "quién llegó primero" son deterministas.
        let mut stamp = Utc::now().trunc_subsecs(6);
        if let Some(prev) = st.last_stamp {
            if stamp <= prev {
                stamp = prev + Duration::microseconds(1);
            }
        }
        st.last_stamp = Some(stamp);
        let saved = Lap {
            id: lap.id,
            pilot_id: lap.pilot_id.clone(),
            track_id: lap.track_id.clone(),
            lap_ms: lap.lap_ms,
            recorded_at: lap.recorded_at,
            server_updated_at: stamp,
        };
        st.laps.insert(lap.id, saved.clone());
        Ok(InsertOutcome::Inserted(saved))
    }

    async fn pilot_bests(&self, track_id: &str) -> Result<Vec<PilotBest>, RepositoryError> {
        let st = self.state.lock().map_err(|_| RepositoryError("lock envenenado".into()))?;
        let mut by_pilot: HashMap<&str, PilotBest> = HashMap::new();
        for lap in st.laps.values().filter(|l| l.track_id == track_id) {
            by_pilot
                .entry(lap.pilot_id.as_str())
                .and_modify(|b| {
                    b.laps_count += 1;
                    b.last_update = b.last_update.max(lap.server_updated_at);
                    if (lap.lap_ms, lap.server_updated_at) < (b.best_lap_ms, b.best_at) {
                        b.best_lap_ms = lap.lap_ms;
                        b.best_at = lap.server_updated_at;
                    }
                })
                .or_insert_with(|| PilotBest {
                    pilot_id: lap.pilot_id.clone(),
                    best_lap_ms: lap.lap_ms,
                    best_at: lap.server_updated_at,
                    laps_count: 1,
                    last_update: lap.server_updated_at,
                });
        }
        Ok(by_pilot.into_values().collect())
    }
}
