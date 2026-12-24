// Utilidades compartidas por las pruebas: base SQLite en memoria y un servidor falso
// que IMITA las reglas del backend real (tiempo > 40000, idempotencia por UUID).

import 'package:nieve_veloz/data/app_database.dart';
import 'package:nieve_veloz/data/lap_store.dart';
import 'package:nieve_veloz/models/lap.dart';
import 'package:nieve_veloz/sync/lap_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void initSqlite() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
}

Future<(Database, LapStore)> memoryStore({DateTime Function()? clock}) async {
  final db = await AppDatabase.open(path: inMemoryDatabasePath, singleInstance: false);
  var n = 0;
  return (db, LapStore(db, clock: clock, newId: () => '00000000-0000-4000-8000-${(n++).toString().padLeft(12, '0')}'));
}

/// Servidor falso con las mismas reglas que el backend de Rust.
class FakeServer implements LapApi {
  final Map<String, Lap> saved = {}; // lo que "guardó" el servidor, por UUID
  int batchCalls = 0;
  final List<List<String>> batchesReceived = [];
  final List<String?> cursorsReceived = [];
  bool offline = false; // simula modo avión
  bool tempError = false; // simula "error temporal" por vuelta
  int serverClock = 1;
  List<CachedEntry> board = [];

  @override
  Future<void> health() async {
    if (offline) throw ApiUnavailable('No hay conexión con el servidor.');
  }

  @override
  Future<List<BatchItemResult>> postBatch(List<Lap> laps) async {
    if (offline) throw ApiUnavailable('No hay conexión con el servidor.');
    batchCalls++;
    batchesReceived.add(laps.map((l) => l.id).toList());
    final out = <BatchItemResult>[];
    for (var i = 0; i < laps.length; i++) {
      final l = laps[i];
      if (tempError) {
        out.add(BatchItemResult(index: i, id: l.id, status: 'error', code: 'temporary_failure', message: 'fallo temporal'));
      } else if (l.lapMs <= 40000) {
        out.add(BatchItemResult(index: i, id: l.id, status: 'rejected', code: 'invalid_lap_time', message: 'lap_ms debe ser mayor que 40000 (recibido ${l.lapMs})'));
      } else if (saved.containsKey(l.id)) {
        final old = saved[l.id]!;
        final same = old.pilotId == l.pilotId && old.trackId == l.trackId && old.lapMs == l.lapMs;
        out.add(same
            ? BatchItemResult(index: i, id: l.id, status: 'duplicate')
            : BatchItemResult(index: i, id: l.id, status: 'rejected', code: 'id_conflict', message: 'ese id ya existe con datos distintos'));
      } else {
        saved[l.id] = l;
        serverClock++;
        out.add(BatchItemResult(index: i, id: l.id, status: 'accepted'));
      }
    }
    return out;
  }

  @override
  Future<LeaderboardResponse> getLeaderboard(String trackId, {String? updatedAfter}) async {
    if (offline) throw ApiUnavailable('No hay conexión con el servidor.');
    cursorsReceived.add(updatedAfter);
    final entries = trackId == 'colina_nevada' ? board : <CachedEntry>[];
    return LeaderboardResponse(trackId: trackId, serverTime: 'T$serverClock', entries: entries);
  }
}
