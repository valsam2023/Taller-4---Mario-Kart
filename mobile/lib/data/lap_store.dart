// Acceso a las tablas. Aquí no hay red ni reglas de puntos: solo guardar y leer.

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/lap.dart';

class LapStore {
  LapStore(this._db, {DateTime Function()? clock, String Function()? newId})
      : _clock = clock ?? DateTime.now,
        _newId = newId ?? (() => const Uuid().v4());

  final Database _db;
  final DateTime Function() _clock;
  final String Function() _newId;

  /// Guarda la vuelta AL INSTANTE como 'pending'. No se valida el tiempo aquí a propósito:
  /// la regla "más de 40000 ms" vive en el servidor (capa de negocio), y una vuelta
  /// inválida debe poder guardarse para ver cómo el servidor la rechaza.
  Future<Lap> insertPending({required String pilotId, required String trackId, required int lapMs}) async {
    if (lapMs <= 0) throw ArgumentError.value(lapMs, 'lapMs', 'debe ser positivo');
    final lap = Lap(
      id: _newId(),
      pilotId: pilotId,
      trackId: trackId,
      lapMs: lapMs,
      recordedAt: _clock().toUtc().toIso8601String(),
    );
    await _db.insert('laps', lap.toMap(), conflictAlgorithm: ConflictAlgorithm.abort);
    return lap;
  }

  Future<List<Lap>> allLaps({String? trackId}) async {
    final rows = await _db.query('laps',
        where: trackId == null ? null : 'track_id = ?',
        whereArgs: trackId == null ? null : [trackId],
        orderBy: 'recorded_at DESC, id');
    return rows.map(Lap.fromMap).toList();
  }

  /// Solo las 'pending': las 'rejected' nunca se reenvían.
  Future<List<Lap>> pendingLaps() async {
    final rows = await _db.query('laps', where: "sync_status = 'pending'", orderBy: 'recorded_at, id');
    return rows.map(Lap.fromMap).toList();
  }

  Future<void> markSynced(String id, DateTime now) => _db.update(
        'laps',
        {'sync_status': 'synced', 'synced_at': now.toUtc().toIso8601String(), 'reject_code': null, 'reject_reason': null},
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<void> markRejected(String id, {String? code, String? reason}) => _db.update(
        'laps',
        {'sync_status': 'rejected', 'reject_code': code, 'reject_reason': reason},
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<Map<SyncStatus, int>> countByStatus() async {
    final rows = await _db.rawQuery('SELECT sync_status, COUNT(*) AS n FROM laps GROUP BY sync_status');
    final out = {for (final s in SyncStatus.values) s: 0};
    for (final r in rows) {
      out[SyncStatus.parse(r['sync_status'] as String)] = r['n'] as int;
    }
    return out;
  }

  // ---------- caché de la tabla de posiciones ----------

  Future<List<CachedEntry>> cachedLeaderboard(String trackId) async {
    final rows = await _db.query('leaderboard_cache', where: 'track_id = ?', whereArgs: [trackId], orderBy: 'rank');
    return rows
        .map((r) => CachedEntry(
              pilotId: r['pilot_id'] as String,
              rank: r['rank'] as int,
              bestLapMs: r['best_lap_ms'] as int,
              points: r['points'] as int,
              lapsCount: r['laps_count'] as int,
              updatedAt: r['updated_at'] as String,
            ))
        .toList();
  }

  /// Reemplaza la tabla del circuito (el servidor manda la tabla COMPLETA cuando algo cambió,
  /// porque un tiempo nuevo mueve puestos y puntos de otros pilotos) y guarda el cursor.
  Future<void> saveLeaderboard(String trackId, List<CachedEntry> entries, String? serverTime) async {
    await _db.transaction((txn) async {
      if (entries.isNotEmpty) {
        await txn.delete('leaderboard_cache', where: 'track_id = ?', whereArgs: [trackId]);
        for (final e in entries) {
          await txn.insert('leaderboard_cache', {
            'track_id': trackId,
            'pilot_id': e.pilotId,
            'rank': e.rank,
            'best_lap_ms': e.bestLapMs,
            'points': e.points,
            'laps_count': e.lapsCount,
            'updated_at': e.updatedAt,
          });
        }
      }
      if (serverTime != null) {
        await txn.insert('sync_state', {'track_id': trackId, 'last_server_time': serverTime},
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<String?> lastServerTime(String trackId) async {
    final rows = await _db.query('sync_state', where: 'track_id = ?', whereArgs: [trackId]);
    return rows.isEmpty ? null : rows.first['last_server_time'] as String?;
  }
}
