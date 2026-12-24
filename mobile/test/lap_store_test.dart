import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nieve_veloz/data/app_database.dart';
import 'package:nieve_veloz/data/lap_store.dart';
import 'package:nieve_veloz/models/lap.dart';
import 'package:path/path.dart' as p;

import 'helpers.dart';

void main() {
  setUpAll(initSqlite);

  test('una vuelta nueva se guarda al instante como pending, con UUID y hora UTC', () async {
    final (db, store) = await memoryStore(clock: () => DateTime.utc(2026, 12, 24, 18, 30));
    final lap = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52340);
    expect(lap.syncStatus, SyncStatus.pending);
    expect(lap.recordedAt, '2026-12-24T18:30:00.000Z');
    final saved = await store.allLaps();
    expect(saved.single.id, lap.id);
    expect(saved.single.lapMs, 52340);
    expect(saved.single.syncStatus, SyncStatus.pending);
    await db.close();
  });

  test('con UUID real cada vuelta tiene un id distinto', () async {
    final db = await AppDatabase.open(path: ':memory:', singleInstance: false);
    final store = LapStore(db);
    final a = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 50000);
    final b = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 50000);
    expect(a.id, isNot(b.id));
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(a.id), isTrue);
    await db.close();
  });

  test('la base rechaza estados inválidos (CHECK)', () async {
    final (db, _) = await memoryStore();
    expect(
      () => db.insert('laps', {'id': 'x', 'pilot_id': 'a', 'track_id': 'b', 'lap_ms': 1, 'recorded_at': 't', 'sync_status': 'otro'}),
      throwsA(anything),
    );
    await db.close();
  });

  test('se puede guardar 39000 ms (el servidor es quien lo rechaza)', () async {
    final (db, store) = await memoryStore();
    final lap = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 39000);
    expect(lap.syncStatus, SyncStatus.pending);
    await db.close();
  });

  test('tiempo no positivo se rechaza al guardar', () async {
    final (db, store) = await memoryStore();
    expect(() => store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 0), throwsArgumentError);
    await db.close();
  });

  test('las vueltas sobreviven a cerrar y abrir la base (como cerrar y abrir la app)', () async {
    final dir = await Directory.systemTemp.createTemp('nieve_veloz_test');
    final path = p.join(dir.path, 'app.db');
    var db = await AppDatabase.open(path: path);
    var store = LapStore(db);
    final lap = await store.insertPending(pilotId: 'pino', trackId: 'lago_helado', lapMs: 61000);
    await db.close(); // "cerrar la app"

    db = await AppDatabase.open(path: path); // "abrir la app"
    store = LapStore(db);
    final after = await store.allLaps();
    expect(after.single.id, lap.id);
    expect(after.single.syncStatus, SyncStatus.pending);
    expect((await store.pendingLaps()).length, 1);
    await db.close();
    await dir.delete(recursive: true);
  });

  test('markSynced y markRejected cambian el estado; pendingLaps solo devuelve pending', () async {
    final (db, store) = await memoryStore();
    final a = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 50000);
    final b = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 39000);
    final c = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 51000);
    await store.markSynced(a.id, DateTime.utc(2026, 12, 24));
    await store.markRejected(b.id, code: 'invalid_lap_time', reason: 'muy corta');
    expect((await store.pendingLaps()).map((l) => l.id), [c.id]);
    final laps = {for (final l in await store.allLaps()) l.id: l};
    expect(laps[a.id]!.syncStatus, SyncStatus.synced);
    expect(laps[a.id]!.syncedAt, isNotNull);
    expect(laps[b.id]!.syncStatus, SyncStatus.rejected);
    expect(laps[b.id]!.rejectCode, 'invalid_lap_time');
    expect(laps[b.id]!.rejectReason, 'muy corta');
    final counts = await store.countByStatus();
    expect([counts[SyncStatus.pending], counts[SyncStatus.synced], counts[SyncStatus.rejected]], [1, 1, 1]);
    await db.close();
  });

  test('caché del leaderboard: reemplaza el circuito, vacío no borra, guarda el cursor', () async {
    final (db, store) = await memoryStore();
    CachedEntry e(String pilot, int rank, int ms) =>
        CachedEntry(pilotId: pilot, rank: rank, bestLapMs: ms, points: 25, lapsCount: 1, updatedAt: 'u');
    await store.saveLeaderboard('colina_nevada', [e('luna', 1, 50000), e('pino', 2, 52000)], 'T1');
    expect((await store.cachedLeaderboard('colina_nevada')).map((x) => x.pilotId), ['luna', 'pino']);
    expect(await store.lastServerTime('colina_nevada'), 'T1');
    await store.saveLeaderboard('colina_nevada', [], 'T2'); // "sin cambios": no se borra nada
    expect((await store.cachedLeaderboard('colina_nevada')).length, 2);
    expect(await store.lastServerTime('colina_nevada'), 'T2');
    await store.saveLeaderboard('colina_nevada', [e('estrella', 1, 45000)], 'T3'); // tabla nueva completa
    expect((await store.cachedLeaderboard('colina_nevada')).map((x) => x.pilotId), ['estrella']);
    expect(await store.cachedLeaderboard('lago_helado'), isEmpty);
    await db.close();
  });
}
