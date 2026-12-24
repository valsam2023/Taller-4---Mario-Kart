//! CAPA DE NEGOCIO: las reglas del juego.
//!
//! Por qué vive aquí cada regla:
//! - "lap_ms > 40000", la idempotencia por UUID y los puntos son reglas del
//!   JUEGO, no del protocolo HTTP ni de la base. Si mañana el servicio se
//!   expone por gRPC o se cambia PostgreSQL por otra base, las reglas no se
//!   tocan.
//! - Esta capa NO puede importar `axum` ni `sqlx` (lo vigila la prueba
//!   `tests/architecture.rs`). Solo conoce el trait `RaceRepository`, que la
//!   capa de persistencia implementa.

mod model;
mod ranking;
mod repository;
mod service;

pub use model::{Lap, LapOutcome, Leaderboard, LeaderboardEntry, NewLap, PilotBest};
pub use ranking::points_for_rank;
pub use repository::{InsertOutcome, RaceRepository, RepositoryError};
pub use service::{RaceError, RaceService, MAX_LAP_MS, MIN_LAP_MS_EXCLUSIVE};
