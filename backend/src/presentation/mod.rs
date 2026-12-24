//! CAPA DE PRESENTACIÓN: HTTP y JSON.
//!
//! Por qué vive aquí cada cosa:
//! - Convertir JSON <-> datos, elegir códigos HTTP (201, 409, 422...) y dar
//!   forma a los errores es trabajo del PROTOCOLO, no del juego.
//! - Aquí NO se decide si una vuelta es válida ni cómo se puntúa: se llama a
//!   `RaceService` y solo se traduce su respuesta.
//! - Tampoco se toca la base (no se importa `sqlx`): solo se conoce `RaceService`.

mod dto;
mod error;
mod handlers;

use std::sync::Arc;

use axum::routing::{get, post};
use axum::Router;

use crate::business::{RaceRepository, RaceService};

/// Arma las rutas. Genérico sobre el repositorio: en producción recibe
/// PostgreSQL y en las pruebas HTTP recibe el repositorio en memoria.
pub fn router<R: RaceRepository + 'static>(service: Arc<RaceService<R>>) -> Router {
    Router::new()
        .route("/health", get(handlers::health))
        .route("/laps", post(handlers::post_lap::<R>))
        .route("/sync/batch", post(handlers::post_batch::<R>))
        .route("/leaderboard", get(handlers::get_leaderboard::<R>))
        .with_state(service)
}
