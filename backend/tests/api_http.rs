//! Prueba los 3 endpoints por HTTP "en memoria" (sin red y sin PostgreSQL).

use std::sync::Arc;

use axum::body::Body;
use axum::http::{header, Method, Request, StatusCode};
use axum::Router;
use http_body_util::BodyExt;
use nieve_veloz_backend::business::RaceService;
use nieve_veloz_backend::persistence::InMemoryRaceRepository;
use nieve_veloz_backend::presentation;
use serde_json::{json, Value};
use tower::ServiceExt;

fn app() -> Router {
    presentation::router(Arc::new(RaceService::new(InMemoryRaceRepository::new())))
}

async fn call(app: &Router, method: Method, uri: &str, body: Option<&str>) -> (StatusCode, Value) {
    let mut req = Request::builder().method(method).uri(uri);
    let body = match body {
        Some(b) => {
            req = req.header(header::CONTENT_TYPE, "application/json");
            Body::from(b.to_string())
        }
        None => Body::empty(),
    };
    let resp = app.clone().oneshot(req.body(body).unwrap()).await.unwrap();
    let status = resp.status();
    let bytes = resp.into_body().collect().await.unwrap().to_bytes();
    (status, serde_json::from_slice(&bytes).unwrap_or(Value::Null))
}

const ID1: &str = "3f2b8c1e-5a4d-4e7a-9b21-0c6f1d2a8e11";
const ID2: &str = "9a1c7d02-6b3e-4f58-8a90-1d2e3f4a5b6c";

fn lap_json(id: &str, ms: i64) -> String {
    json!({"id": id, "pilot_id": "luna", "track_id": "colina_nevada", "lap_ms": ms}).to_string()
}

#[tokio::test]
async fn post_laps_201_then_200_then_409() {
    let app = app();
    let (s, b) = call(&app, Method::POST, "/laps", Some(&lap_json(ID1, 52_340))).await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(b["status"], "accepted");
    assert_eq!(b["duplicate"], false);

    let (s, b) = call(&app, Method::POST, "/laps", Some(&lap_json(ID1, 52_340))).await;
    assert_eq!(s, StatusCode::OK, "mismo id y datos: se devuelve la original");
    assert_eq!(b["duplicate"], true);

    let (s, b) = call(&app, Method::POST, "/laps", Some(&lap_json(ID1, 50_000))).await;
    assert_eq!(s, StatusCode::CONFLICT);
    assert_eq!(b["error"]["code"], "id_conflict");
}

#[tokio::test]
async fn post_laps_rejects_bad_time_and_bad_input_with_a_clear_code() {
    let app = app();
    let (s, b) = call(&app, Method::POST, "/laps", Some(&lap_json(ID1, 39_000))).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::UNPROCESSABLE_ENTITY, Some("invalid_lap_time")));
    let (s, b) = call(&app, Method::POST, "/laps", Some(&lap_json(ID1, 40_000))).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::UNPROCESSABLE_ENTITY, Some("invalid_lap_time")));

    let (s, b) = call(&app, Method::POST, "/laps", Some("{no es json")).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::BAD_REQUEST, Some("invalid_json")));
    let (s, b) = call(&app, Method::POST, "/laps", Some(r#"{"id":"no-uuid","pilot_id":"a","track_id":"b","lap_ms":50000}"#)).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::BAD_REQUEST, Some("invalid_format")));
    let bad_pilot = json!({"id": ID2, "pilot_id": "Luna!", "track_id": "x", "lap_ms": 50000}).to_string();
    let (s, b) = call(&app, Method::POST, "/laps", Some(&bad_pilot)).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::UNPROCESSABLE_ENTITY, Some("invalid_field")));
}

#[tokio::test]
async fn batch_gives_one_result_per_lap_and_bad_ones_do_not_affect_others() {
    let app = app();
    let batch = json!({"laps": [
        {"id": ID1, "pilot_id": "luna", "track_id": "colina_nevada", "lap_ms": 52340},
        {"id": ID2, "pilot_id": "luna", "track_id": "colina_nevada", "lap_ms": 39000},
        {"id": "roto"},
        {"id": "5d6e7f80-1a2b-4c3d-8e4f-5a6b7c8d9e0f", "pilot_id": "pino", "track_id": "colina_nevada", "lap_ms": 54010}
    ]})
    .to_string();
    let (s, b) = call(&app, Method::POST, "/sync/batch", Some(&batch)).await;
    assert_eq!(s, StatusCode::OK);
    let r = b["results"].as_array().unwrap();
    assert_eq!(r.len(), 4);
    assert_eq!((r[0]["index"].as_u64(), r[0]["status"].as_str()), (Some(0), Some("accepted")));
    assert_eq!((r[1]["status"].as_str(), r[1]["code"].as_str()), (Some("rejected"), Some("invalid_lap_time")));
    assert_eq!((r[2]["status"].as_str(), r[2]["code"].as_str()), (Some("rejected"), Some("invalid_format")));
    assert_eq!(r[3]["status"], "accepted");

    // Reenviar el MISMO lote: las buenas pasan a "duplicate" (sincronizadas), las malas siguen rechazadas.
    let (_, b2) = call(&app, Method::POST, "/sync/batch", Some(&batch)).await;
    let r2 = b2["results"].as_array().unwrap();
    assert_eq!(r2[0]["status"], "duplicate");
    assert_eq!(r2[1]["status"], "rejected");
    assert_eq!(r2[3]["status"], "duplicate");
    assert_eq!(r2[0]["server_updated_at"], r[0]["server_updated_at"], "se devuelve la hora original");

    let (_, board) = call(&app, Method::GET, "/leaderboard?track_id=colina_nevada", None).await;
    assert_eq!(board["entries"].as_array().unwrap().len(), 2);
}

#[tokio::test]
async fn batch_errors_for_the_whole_request() {
    let app = app();
    let (s, b) = call(&app, Method::POST, "/sync/batch", Some("no json")).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::BAD_REQUEST, Some("invalid_json")));
    let (s, b) = call(&app, Method::POST, "/sync/batch", Some(r#"{"cosas": []}"#)).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::BAD_REQUEST, Some("invalid_json")));
    let many = json!({"laps": vec![json!({}); 201]}).to_string();
    let (s, b) = call(&app, Method::POST, "/sync/batch", Some(&many)).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::UNPROCESSABLE_ENTITY, Some("batch_too_large")));
    let (s, b) = call(&app, Method::POST, "/sync/batch", Some(r#"{"laps": []}"#)).await;
    assert_eq!((s, b["results"].as_array().map(Vec::len)), (StatusCode::OK, Some(0)));
}

#[tokio::test]
async fn leaderboard_order_points_and_updated_after() {
    let app = app();
    call(&app, Method::POST, "/laps", Some(&lap_json(ID1, 52_340))).await;
    let pino = json!({"id": ID2, "pilot_id": "pino", "track_id": "colina_nevada", "lap_ms": 50_000}).to_string();
    call(&app, Method::POST, "/laps", Some(&pino)).await;

    let (s, b) = call(&app, Method::GET, "/leaderboard?track_id=colina_nevada", None).await;
    assert_eq!(s, StatusCode::OK);
    let e = b["entries"].as_array().unwrap();
    assert_eq!((e[0]["pilot_id"].as_str(), e[0]["points"].as_u64(), e[0]["rank"].as_u64()), (Some("pino"), Some(25), Some(1)));
    assert_eq!((e[1]["pilot_id"].as_str(), e[1]["points"].as_u64()), (Some("luna"), Some(18)));

    let cursor = b["server_time"].as_str().unwrap().to_string();
    let uri = format!("/leaderboard?track_id=colina_nevada&updated_after={cursor}");
    let (_, none) = call(&app, Method::GET, &uri, None).await;
    assert!(none["entries"].as_array().unwrap().is_empty(), "nada cambió desde el cursor");
    assert_eq!(none["server_time"], cursor);
}

#[tokio::test]
async fn leaderboard_input_errors() {
    let app = app();
    let (s, b) = call(&app, Method::GET, "/leaderboard", None).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::BAD_REQUEST, Some("missing_track_id")));
    let (s, b) = call(&app, Method::GET, "/leaderboard?track_id=x&updated_after=ayer", None).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::BAD_REQUEST, Some("invalid_timestamp")));
    let (s, b) = call(&app, Method::GET, "/leaderboard?track_id=Mala%20Pista", None).await;
    assert_eq!((s, b["error"]["code"].as_str()), (StatusCode::UNPROCESSABLE_ENTITY, Some("invalid_field")));
    let (s, b) = call(&app, Method::GET, "/leaderboard?track_id=pista_vacia", None).await;
    assert_eq!((s, b["entries"].as_array().map(Vec::len)), (StatusCode::OK, Some(0)));
}
