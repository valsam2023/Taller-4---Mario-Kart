//! `PgRaceRepository`: implementa `RaceRepository` con PostgreSQL.

use sqlx::postgres::PgRow;
use sqlx::{PgPool, Row};

use crate::business::{InsertOutcome, Lap, NewLap, PilotBest, RaceRepository, RepositoryError};

pub struct PgRaceRepository {
    pool: PgPool,
}

impl PgRaceRepository {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }
}

fn db_err(e: sqlx::Error) -> RepositoryError {
    // Se registra el detalle en el log del servidor; al cliente solo le llega "fallo temporal".
    tracing::error!("error de base de datos: {e}");
    RepositoryError(e.to_string())
}

fn lap_from_row(row: &PgRow) -> Result<Lap, sqlx::Error> {
    Ok(Lap {
        id: row.try_get("id")?,
        pilot_id: row.try_get("pilot_id")?,
        track_id: row.try_get("track_id")?,
        lap_ms: i64::from(row.try_get::<i32, _>("lap_ms")?),
        recorded_at: row.try_get("recorded_at")?,
        server_updated_at: row.try_get("server_updated_at")?,
    })
}

impl RaceRepository for PgRaceRepository {
    async fn insert_lap_if_absent(&self, lap: &NewLap) -> Result<InsertOutcome, RepositoryError> {
        // El negocio ya verificó el rango; aquí solo se convierte al tipo de la columna.
        let lap_ms = i32::try_from(lap.lap_ms)
            .map_err(|_| RepositoryError("lap_ms fuera del rango de la columna".into()))?;

        // ON CONFLICT DO NOTHING hace el "insertar si no existe" en UN solo paso atómico:
        // dos envíos simultáneos del mismo id no pueden crear dos filas.
        let inserted = sqlx::query(
            "INSERT INTO laps (id, pilot_id, track_id, lap_ms, recorded_at)
             VALUES ($1, $2, $3, $4, $5)
             ON CONFLICT (id) DO NOTHING
             RETURNING id, pilot_id, track_id, lap_ms, recorded_at, server_updated_at",
        )
        .bind(lap.id)
        .bind(&lap.pilot_id)
        .bind(&lap.track_id)
        .bind(lap_ms)
        .bind(lap.recorded_at)
        .fetch_optional(&self.pool)
        .await
        .map_err(db_err)?;

        if let Some(row) = inserted {
            return Ok(InsertOutcome::Inserted(lap_from_row(&row).map_err(db_err)?));
        }

        let row = sqlx::query(
            "SELECT id, pilot_id, track_id, lap_ms, recorded_at, server_updated_at
             FROM laps WHERE id = $1",
        )
            .bind(lap.id)
            .fetch_one(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(InsertOutcome::Existing(lap_from_row(&row).map_err(db_err)?))
    }

    async fn pilot_bests(&self, track_id: &str) -> Result<Vec<PilotBest>, RepositoryError> {
        // Por piloto: la fila con menor lap_ms (si empatan, la más antigua) + conteo + última actualización.
        let rows = sqlx::query(
            "SELECT pilot_id, lap_ms AS best_lap_ms, server_updated_at AS best_at, n, last_update
             FROM (
               SELECT pilot_id, lap_ms, server_updated_at,
                      ROW_NUMBER() OVER (PARTITION BY pilot_id ORDER BY lap_ms, server_updated_at) AS rn,
                      COUNT(*)     OVER (PARTITION BY pilot_id) AS n,
                      MAX(server_updated_at) OVER (PARTITION BY pilot_id) AS last_update
               FROM laps WHERE track_id = $1
             ) t
             WHERE rn = 1",
        )
        .bind(track_id)
        .fetch_all(&self.pool)
        .await
        .map_err(db_err)?;

        rows.iter()
            .map(|r| {
                Ok(PilotBest {
                    pilot_id: r.try_get("pilot_id")?,
                    best_lap_ms: i64::from(r.try_get::<i32, _>("best_lap_ms")?),
                    best_at: r.try_get("best_at")?,
                    laps_count: r.try_get("n")?,
                    last_update: r.try_get("last_update")?,
                })
            })
            .collect::<Result<Vec<_>, sqlx::Error>>()
            .map_err(db_err)
    }
}
