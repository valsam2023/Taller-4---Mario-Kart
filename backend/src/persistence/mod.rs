//! CAPA DE PERSISTENCIA: guardar y leer datos.
//!
//! Por qué vive aquí todo lo de SQL: si cambia la base, solo se toca esta
//! carpeta. Aquí NO hay reglas del juego (no se valida el tiempo mínimo ni se
//! calculan puntos); solo se guarda lo que negocio ya aprobó.

mod memory;
mod postgres;

pub use memory::InMemoryRaceRepository;
pub use postgres::PgRaceRepository;
