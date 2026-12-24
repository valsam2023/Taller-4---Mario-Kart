//! Puntos y orden de la tabla. Funciones puras: sin base, sin reloj, fáciles de probar.

use super::model::{LeaderboardEntry, PilotBest};

/// Puntos por puesto: 25, 18, 15, 12, 10, 8, 6, 4, 2, 1; del 11 en adelante, 0.
/// El puesto 0 no existe (los puestos empiezan en 1), así que también da 0.
pub fn points_for_rank(rank: u32) -> u32 {
    const TABLE: [u32; 10] = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];
    match rank {
        1..=10 => TABLE[(rank - 1) as usize],
        _ => 0,
    }
}

/// Ordena por mejor tiempo (menor gana). Empate: quien lo logró primero en el
/// servidor; si aún empata, por `pilot_id` para que el resultado sea siempre el mismo.
pub fn rank_pilots(mut bests: Vec<PilotBest>) -> Vec<LeaderboardEntry> {
    bests.sort_by(|a, b| {
        a.best_lap_ms
            .cmp(&b.best_lap_ms)
            .then(a.best_at.cmp(&b.best_at))
            .then_with(|| a.pilot_id.cmp(&b.pilot_id))
    });
    bests
        .into_iter()
        .enumerate()
        .map(|(i, b)| {
            let rank = (i + 1) as u32;
            LeaderboardEntry {
                rank,
                pilot_id: b.pilot_id,
                best_lap_ms: b.best_lap_ms,
                points: points_for_rank(rank),
                laps_count: b.laps_count,
                updated_at: b.last_update,
            }
        })
        .collect()
}
