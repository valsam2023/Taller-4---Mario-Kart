//! El CONTRATO entre negocio y persistencia.
//!
//! El trait vive en `business` (no en `persistence`) a propósito: el negocio
//! dice "esto necesito" y la persistencia se adapta. Así la dependencia apunta
//! hacia el centro y se puede cambiar PostgreSQL por memoria sin tocar reglas.

use std::future::Future;

use super::model::{Lap, NewLap, PilotBest};

/// Fallo técnico del almacenamiento (base caída, etc.). No es culpa del usuario.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RepositoryError(pub String);

impl std::fmt::Display for RepositoryError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.0)
    }
}

impl std::error::Error for RepositoryError {}

pub enum InsertOutcome {
    /// La vuelta no existía y se guardó.
    Inserted(Lap),
    /// Ya existía una vuelta con ese id (no se modificó). El negocio decide si coincide.
    Existing(Lap),
}

/// Funciones `async` nativas con `+ Send` para poder usarlas dentro del servidor HTTP.
pub trait RaceRepository: Send + Sync {
    /// Guarda la vuelta SOLO si el id no existe, de forma atómica (dos peticiones
    /// simultáneas con el mismo id no pueden crear dos filas).
    /// La hora del servidor (`server_updated_at`) la pone el almacenamiento.
    fn insert_lap_if_absent(
        &self,
        lap: &NewLap,
    ) -> impl Future<Output = Result<InsertOutcome, RepositoryError>> + Send;

    /// Un resumen por piloto (mejor vuelta, cantidad, última actualización) en un circuito.
    fn pilot_bests(
        &self,
        track_id: &str,
    ) -> impl Future<Output = Result<Vec<PilotBest>, RepositoryError>> + Send;
}
