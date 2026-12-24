//! Los 3 endpoints (+ /health). Cada handler: leer -> llamar al servicio -> traducir.

use std::collections::HashMap;
use std::sync::Arc;

use axum::body::Bytes;
use axum::extract::{Query, State};
use axum::http::StatusCode;
use axum::response::IntoResponse;
use axum::Json;
use chrono::{DateTime, Utc};

use super::dto::{BatchIn, BatchItemOut, BatchOut, LapIn, LapOut, LeaderboardOut};
use super::error::ApiError;
use crate::business::{NewLap, RaceRepository, RaceService};

type Svc<R> = State<Arc<RaceService<R>>>;

/// Máximo de vueltas por lote (protege al servidor de peticiones gigantes).
const MAX_BATCH: usize = 200;

pub async fn health() -> &'static str {
    "ok"
}

/// Se recibe el cuerpo como bytes y se interpreta a mano para que TODOS los
/// errores (JSON roto, campos que faltan) salgan con el mismo formato.
fn parse_lap(bytes: &[u8]) -> Result<NewLap, ApiError> {
    let value: serde_json::Value = serde_json::from_slice(bytes)
        .map_err(|e| ApiError::bad_request("invalid_json", format!("JSON inválido: {e}")))?;
    parse_lap_value(value)
}

fn parse_lap_value(value: serde_json::Value) -> Result<NewLap, ApiError> {
    serde_json::from_value::<LapIn>(value)
        .map(NewLap::from)
        .map_err(|e| ApiError::bad_request("invalid_format", format!("vuelta mal formada: {e}")))
}

/// POST /laps: 201 si es nueva, 200 si ya existía igual, 409/422/400/503 si no.
pub async fn post_lap<R: RaceRepository + 'static>(
    State(svc): Svc<R>,
    body: Bytes,
) -> Result<impl IntoResponse, ApiError> {
    let new_lap = parse_lap(&body)?;
    let outcome = svc.submit_lap(new_lap).await?;
    let status = if outcome.duplicate { StatusCode::OK } else { StatusCode::CREATED };
    Ok((status, Json(LapOut::new(outcome.lap, outcome.duplicate))))
}

/// POST /sync/batch: 200 con un resultado por vuelta, en el mismo orden.
pub async fn post_batch<R: RaceRepository + 'static>(
    State(svc): Svc<R>,
    body: Bytes,
) -> Result<Json<BatchOut>, ApiError> {
    let batch: BatchIn = serde_json::from_slice(&body)
        .map_err(|e| ApiError::bad_request("invalid_json", format!("lote inválido: {e}")))?;
    if batch.laps.len() > MAX_BATCH {
        return Err(ApiError {
            status: StatusCode::UNPROCESSABLE_ENTITY,
            code: "batch_too_large",
            message: format!("máximo {MAX_BATCH} vueltas por lote"),
        });
    }

    // Se separan las vueltas bien formadas de las mal formadas, pero se
    // conserva la posición (`index`) de cada una para responder en orden.
    let mut results: Vec<Option<BatchItemOut>> = Vec::with_capacity(batch.laps.len());
    let mut valid: Vec<(usize, NewLap)> = Vec::new();
    for (index, raw) in batch.laps.into_iter().enumerate() {
        match parse_lap_value(raw) {
            Ok(lap) => {
                results.push(None);
                valid.push((index, lap));
            }
            Err(e) => results.push(Some(BatchItemOut {
                index,
                id: None,
                status: "rejected",
                code: Some(e.code),
                message: Some(e.message),
                server_updated_at: None,
            })),
        }
    }

    let (indexes, laps): (Vec<usize>, Vec<NewLap>) = valid.into_iter().unzip();
    let ids: Vec<_> = laps.iter().map(|l| l.id).collect();
    let outcomes = svc.submit_batch(laps).await;

    for ((index, id), outcome) in indexes.into_iter().zip(ids).zip(outcomes) {
        results[index] = Some(match outcome {
            Ok(o) => BatchItemOut {
                index,
                id: Some(id),
                status: if o.duplicate { "duplicate" } else { "accepted" },
                code: None,
                message: None,
                server_updated_at: Some(o.lap.server_updated_at),
            },
            Err(e) => BatchItemOut {
                index,
                id: Some(id),
                // "error" = temporal (el celular reintenta); "rejected" = definitivo.
                status: if e.is_temporary() { "error" } else { "rejected" },
                code: Some(e.code()),
                message: Some(e.message()),
                server_updated_at: None,
            },
        });
    }

    Ok(Json(BatchOut { results: results.into_iter().flatten().collect() }))
}

/// GET /leaderboard?track_id=...&updated_after=...
pub async fn get_leaderboard<R: RaceRepository + 'static>(
    State(svc): Svc<R>,
    Query(params): Query<HashMap<String, String>>,
) -> Result<Json<LeaderboardOut>, ApiError> {
    let track_id = params
        .get("track_id")
        .filter(|t| !t.is_empty())
        .ok_or_else(|| ApiError::bad_request("missing_track_id", "falta el parámetro track_id"))?;

    let updated_after = match params.get("updated_after") {
        None => None,
        Some(raw) => Some(
            DateTime::parse_from_rfc3339(raw)
                .map(|d| d.with_timezone(&Utc))
                .map_err(|_| {
                    ApiError::bad_request(
                        "invalid_timestamp",
                        "updated_after debe ser fecha ISO 8601, p. ej. 2026-12-24T18:00:00Z",
                    )
                })?,
        ),
    };

    let board = svc.leaderboard(track_id, updated_after).await?;
    Ok(Json(board.into()))
}
