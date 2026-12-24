//! Errores HTTP con un único formato: {"error": {"code": "...", "message": "..."}}.

use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::Json;
use serde_json::json;

use crate::business::RaceError;

#[derive(Debug)]
pub struct ApiError {
    pub status: StatusCode,
    pub code: &'static str,
    pub message: String,
}

impl ApiError {
    pub fn bad_request(code: &'static str, message: impl Into<String>) -> Self {
        Self { status: StatusCode::BAD_REQUEST, code, message: message.into() }
    }
}

/// Traduce un error del negocio a un código HTTP. Esta tabla es lo único que
/// "sabe" de HTTP; el negocio solo entrega un `code()` de texto.
pub fn status_for(err: &RaceError) -> StatusCode {
    match err {
        RaceError::InvalidLapTime(_) | RaceError::InvalidField(_) => StatusCode::UNPROCESSABLE_ENTITY,
        RaceError::IdConflict => StatusCode::CONFLICT,
        RaceError::Temporary(_) => StatusCode::SERVICE_UNAVAILABLE,
    }
}

impl From<RaceError> for ApiError {
    fn from(e: RaceError) -> Self {
        Self { status: status_for(&e), code: e.code(), message: e.message() }
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let body = json!({ "error": { "code": self.code, "message": self.message } });
        (self.status, Json(body)).into_response()
    }
}
