//! Reglas del juego, probadas con el repositorio en memoria (sin PostgreSQL).

use chrono::{Duration, Utc};
use nieve_veloz_backend::business::{points_for_rank, NewLap, RaceError, RaceService};
use nieve_veloz_backend::persistence::InMemoryRaceRepository;
use uuid::Uuid;

fn service() -> RaceService<InMemoryRaceRepository> {
    RaceService::new(InMemoryRaceRepository::new())
}

fn lap(pilot: &str, track: &str, ms: i64) -> NewLap {
    NewLap { id: Uuid::new_v4(), pilot_id: pilot.into(), track_id: track.into(), lap_ms: ms, recorded_at: None }
}

// ---------- tiempo mínimo ----------

#[tokio::test]
async fn lap_of_exactly_40000_ms_is_rejected() {
    let r = service().submit_lap(lap("luna", "colina_nevada", 40_000)).await;
    assert!(matches!(r, Err(RaceError::InvalidLapTime(_))), "{r:?}");
}

#[tokio::test]
async fn lap_of_40001_ms_is_accepted() {
    let out = service().submit_lap(lap("luna", "colina_nevada", 40_001)).await.unwrap();
    assert!(!out.duplicate);
    assert_eq!(out.lap.lap_ms, 40_001);
}

#[tokio::test]
async fn the_39000_ms_debug_lap_is_rejected() {
    let r = service().submit_lap(lap("luna", "colina_nevada", 39_000)).await;
    assert_eq!(r.unwrap_err().code(), "invalid_lap_time");
}

#[tokio::test]
async fn negative_and_absurd_times_are_rejected() {
    let s = service();
    for ms in [-1, 0, 3_600_001, i64::MAX] {
        let r = s.submit_lap(lap("luna", "colina_nevada", ms)).await;
        assert!(matches!(r, Err(RaceError::InvalidLapTime(_))), "{ms}: {r:?}");
    }
}

#[tokio::test]
async fn bad_pilot_or_track_ids_are_rejected() {
    let s = service();
    for (p, t) in [("", "x"), ("Luna", "x"), ("luna", "mi pista"), ("luna", &"a".repeat(33)), ("l-una", "x")] {
        let r = s.submit_lap(lap(p, t, 50_000)).await;
        assert!(matches!(r, Err(RaceError::InvalidField(_))), "{p}/{t}: {r:?}");
    }
}

// ---------- idempotencia ----------

#[tokio::test]
async fn same_uuid_same_data_returns_the_original() {
    let s = service();
    let first = lap("luna", "colina_nevada", 50_000);
    let a = s.submit_lap(first.clone()).await.unwrap();
    // Un reintento puede traer otra hora de celular: no cuenta como "datos distintos".
    let mut retry = first.clone();
    retry.recorded_at = Some(Utc::now() + Duration::hours(3));
    let b = s.submit_lap(retry).await.unwrap();
    assert!(!a.duplicate);
    assert!(b.duplicate);
    assert_eq!(a.lap, b.lap, "se devuelve la vuelta original, sin cambios");
    // y no se contó dos veces
    let board = s.leaderboard("colina_nevada", None).await.unwrap();
    assert_eq!(board.entries[0].laps_count, 1);
}

#[tokio::test]
async fn same_uuid_different_data_is_rejected_and_original_kept() {
    let s = service();
    let first = lap("luna", "colina_nevada", 50_000);
    s.submit_lap(first.clone()).await.unwrap();
    for changed in [
        NewLap { lap_ms: 45_000, ..first.clone() },
        NewLap { pilot_id: "pino".into(), ..first.clone() },
        NewLap { track_id: "lago_helado".into(), ..first.clone() },
    ] {
        let r = s.submit_lap(changed).await;
        assert_eq!(r, Err(RaceError::IdConflict));
    }
    let board = s.leaderboard("colina_nevada", None).await.unwrap();
    assert_eq!(board.entries[0].best_lap_ms, 50_000, "la original no cambió");
}

// ---------- lotes ----------

#[tokio::test]
async fn batch_with_valid_and_invalid_laps_judges_each_one() {
    let s = service();
    let good1 = lap("luna", "colina_nevada", 51_000);
    let bad = lap("luna", "colina_nevada", 39_000);
    let good2 = lap("pino", "colina_nevada", 52_000);
    let results = s.submit_batch(vec![good1.clone(), bad, good2, good1]).await;
    assert_eq!(results.len(), 4);
    assert!(!results[0].as_ref().unwrap().duplicate);
    assert_eq!(results[1].as_ref().unwrap_err().code(), "invalid_lap_time");
    assert!(!results[2].as_ref().unwrap().duplicate, "la inválida no afectó a la siguiente");
    assert!(results[3].as_ref().unwrap().duplicate, "repetida dentro del mismo lote");
    let board = s.leaderboard("colina_nevada", None).await.unwrap();
    assert_eq!(board.entries.len(), 2);
}

#[tokio::test]
async fn resending_the_same_batch_changes_nothing() {
    let s = service();
    let batch = vec![lap("luna", "colina_nevada", 51_000), lap("pino", "colina_nevada", 52_000)];
    s.submit_batch(batch.clone()).await;
    let before = s.leaderboard("colina_nevada", None).await.unwrap();
    let again = s.submit_batch(batch).await;
    assert!(again.iter().all(|r| r.as_ref().unwrap().duplicate));
    assert_eq!(before, s.leaderboard("colina_nevada", None).await.unwrap());
}

// ---------- puntos y orden ----------

#[test]
fn points_table_is_25_18_15_12_10_8_6_4_2_1_then_zero() {
    let got: Vec<u32> = (1..=12).map(points_for_rank).collect();
    assert_eq!(got, vec![25, 18, 15, 12, 10, 8, 6, 4, 2, 1, 0, 0]);
    assert_eq!(points_for_rank(0), 0);
    assert_eq!(points_for_rank(u32::MAX), 0);
}

#[tokio::test]
async fn eleven_pilots_get_points_by_best_time_and_the_11th_gets_zero() {
    let s = service();
    // Se registran desordenados: el orden de llegada no es el orden de la tabla.
    for i in [5, 0, 10, 3, 8, 1, 9, 2, 7, 4, 6] {
        s.submit_lap(lap(&format!("piloto_{i:02}"), "lago_helado", 50_000 + i * 1_000)).await.unwrap();
    }
    let board = s.leaderboard("lago_helado", None).await.unwrap();
    assert_eq!(board.entries.len(), 11);
    let points: Vec<u32> = board.entries.iter().map(|e| e.points).collect();
    assert_eq!(points, vec![25, 18, 15, 12, 10, 8, 6, 4, 2, 1, 0]);
    let ranks: Vec<u32> = board.entries.iter().map(|e| e.rank).collect();
    assert_eq!(ranks, (1..=11).collect::<Vec<_>>());
    assert_eq!(board.entries[0].pilot_id, "piloto_00");
    assert_eq!(board.entries[10].pilot_id, "piloto_10");
}

#[tokio::test]
async fn only_each_pilots_best_lap_counts() {
    let s = service();
    s.submit_lap(lap("luna", "colina_nevada", 60_000)).await.unwrap();
    s.submit_lap(lap("luna", "colina_nevada", 55_000)).await.unwrap();
    s.submit_lap(lap("luna", "colina_nevada", 58_000)).await.unwrap();
    s.submit_lap(lap("pino", "colina_nevada", 56_000)).await.unwrap();
    let b = s.leaderboard("colina_nevada", None).await.unwrap();
    assert_eq!(b.entries.len(), 2, "un renglón por piloto");
    assert_eq!((b.entries[0].pilot_id.as_str(), b.entries[0].best_lap_ms, b.entries[0].laps_count), ("luna", 55_000, 3));
    assert_eq!((b.entries[1].pilot_id.as_str(), b.entries[1].points), ("pino", 18));
}

#[tokio::test]
async fn ties_go_to_whoever_got_the_time_first() {
    let s = service();
    s.submit_lap(lap("zeta", "colina_nevada", 50_000)).await.unwrap(); // primero en el servidor
    s.submit_lap(lap("alfa", "colina_nevada", 50_000)).await.unwrap(); // llega después, mismo tiempo
    let b = s.leaderboard("colina_nevada", None).await.unwrap();
    assert_eq!(b.entries[0].pilot_id, "zeta", "gana el que lo logró primero, no el de nombre menor");
    assert_eq!((b.entries[0].points, b.entries[1].points), (25, 18), "no hay puestos compartidos");
}

#[tokio::test]
async fn each_track_has_its_own_table() {
    let s = service();
    s.submit_lap(lap("luna", "colina_nevada", 50_000)).await.unwrap();
    s.submit_lap(lap("luna", "lago_helado", 70_000)).await.unwrap();
    assert_eq!(s.leaderboard("colina_nevada", None).await.unwrap().entries.len(), 1);
    assert!(s.leaderboard("cumbre_aurora", None).await.unwrap().entries.is_empty());
}

// ---------- updated_after (hora del servidor) ----------

#[tokio::test]
async fn updated_after_uses_server_time_and_returns_full_table_only_when_changed() {
    let s = service();
    s.submit_lap(lap("luna", "colina_nevada", 50_000)).await.unwrap();
    let first = s.leaderboard("colina_nevada", None).await.unwrap();
    let cursor = first.server_time.expect("hay datos, hay cursor");

    // Nada nuevo desde el cursor -> vacío, y el cursor no retrocede.
    let none = s.leaderboard("colina_nevada", Some(cursor)).await.unwrap();
    assert!(none.entries.is_empty());
    assert_eq!(none.server_time, Some(cursor));

    // Llega un tiempo mejor de otro piloto -> cambian puestos y puntos de Luna también.
    s.submit_lap(lap("pino", "colina_nevada", 45_000)).await.unwrap();
    let changed = s.leaderboard("colina_nevada", Some(cursor)).await.unwrap();
    assert_eq!(changed.entries.len(), 2, "se manda la tabla completa");
    assert_eq!(changed.entries[0].pilot_id, "pino");
    assert_eq!(changed.entries[1].points, 18, "Luna bajó al 2.º: puntos actualizados");
    assert!(changed.server_time.unwrap() > cursor);
}

#[tokio::test]
async fn an_old_phone_clock_cannot_hide_new_server_data() {
    let s = service();
    let mut old = lap("luna", "colina_nevada", 50_000);
    old.recorded_at = Some(Utc::now() - Duration::days(365)); // celular con fecha vieja
    s.submit_lap(old).await.unwrap();
    let cursor = Utc::now() - Duration::seconds(5);
    let b = s.leaderboard("colina_nevada", Some(cursor)).await.unwrap();
    assert_eq!(b.entries.len(), 1, "cuenta la hora del servidor, no la del celular");
}
