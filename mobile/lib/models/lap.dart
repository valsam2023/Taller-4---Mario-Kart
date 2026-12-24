// Modelos de datos que viajan entre la base SQLite, la sincronización y la pantalla.

/// Estado de una vuelta respecto al servidor.
enum SyncStatus {
  pending, // guardada en el celular, el servidor aún no la conoce (o falló algo temporal)
  synced, // el servidor la aceptó (nueva o duplicada)
  rejected; // el servidor la rechazó de forma definitiva: no se reenvía

  static SyncStatus parse(String s) =>
      SyncStatus.values.firstWhere((e) => e.name == s, orElse: () => SyncStatus.pending);
}

class Lap {
  const Lap({
    required this.id,
    required this.pilotId,
    required this.trackId,
    required this.lapMs,
    required this.recordedAt,
    this.syncStatus = SyncStatus.pending,
    this.rejectCode,
    this.rejectReason,
    this.syncedAt,
  });

  final String id; // UUID: llave de idempotencia en el servidor
  final String pilotId;
  final String trackId;
  final int lapMs;
  final String recordedAt; // ISO 8601 UTC, hora del celular (solo informativa)
  final SyncStatus syncStatus;
  final String? rejectCode;
  final String? rejectReason;
  final String? syncedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'pilot_id': pilotId,
        'track_id': trackId,
        'lap_ms': lapMs,
        'recorded_at': recordedAt,
        'sync_status': syncStatus.name,
        'reject_code': rejectCode,
        'reject_reason': rejectReason,
        'synced_at': syncedAt,
      };

  factory Lap.fromMap(Map<String, Object?> m) => Lap(
        id: m['id'] as String,
        pilotId: m['pilot_id'] as String,
        trackId: m['track_id'] as String,
        lapMs: m['lap_ms'] as int,
        recordedAt: m['recorded_at'] as String,
        syncStatus: SyncStatus.parse(m['sync_status'] as String),
        rejectCode: m['reject_code'] as String?,
        rejectReason: m['reject_reason'] as String?,
        syncedAt: m['synced_at'] as String?,
      );

  /// Cuerpo JSON que espera POST /sync/batch (ver docs/plan.md).
  Map<String, Object?> toApiJson() => {
        'id': id,
        'pilot_id': pilotId,
        'track_id': trackId,
        'lap_ms': lapMs,
        'recorded_at': recordedAt,
      };
}

/// Una fila de la tabla de posiciones tal como la entrega el servidor (copia local).
class CachedEntry {
  const CachedEntry({
    required this.pilotId,
    required this.rank,
    required this.bestLapMs,
    required this.points,
    required this.lapsCount,
    required this.updatedAt,
  });

  final String pilotId;
  final int rank;
  final int bestLapMs;
  final int points;
  final int lapsCount;
  final String updatedAt;
}

/// Fila que se muestra en pantalla (caché del servidor + vueltas locales).
class BoardRow {
  const BoardRow({
    required this.rank,
    required this.pilotId,
    required this.bestLapMs,
    required this.points,
    required this.provisional,
  });

  final int rank;
  final String pilotId;
  final int bestLapMs;
  final int points;

  /// `true` si el mejor tiempo viene de una vuelta que el servidor aún no confirmó.
  final bool provisional;
}

/// 52340 -> "0:52.340"
String formatLapMs(int ms) {
  final minutes = ms ~/ 60000;
  final seconds = (ms % 60000) ~/ 1000;
  final millis = ms % 1000;
  return '$minutes:${seconds.toString().padLeft(2, '0')}.${millis.toString().padLeft(3, '0')}';
}
