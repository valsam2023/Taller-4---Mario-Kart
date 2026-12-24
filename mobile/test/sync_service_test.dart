import 'package:flutter_test/flutter_test.dart';
import 'package:nieve_veloz/models/lap.dart';
import 'package:nieve_veloz/sync/lap_api.dart';
import 'package:nieve_veloz/sync/sync_service.dart';

import 'helpers.dart';

void main() {
  setUpAll(initSqlite);

  Future<Map<String, Lap>> laps(store) async => {for (final l in await store.allLaps()) l.id: l};

  test('vuelta nueva -> synced; el servidor la guarda', () async {
    final (db, store) = await memoryStore();
    final server = FakeServer();
    final lap = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52340);
    final report = await SyncService(store, server).sync();
    expect(report.uploaded, 1);
    expect((await laps(store))[lap.id]!.syncStatus, SyncStatus.synced);
    expect(server.saved.keys, [lap.id]);
    expect(report.ok, isTrue);
    await db.close();
  });

  test('39000 ms -> rejected con su motivo', () async {
    final (db, store) = await memoryStore();
    final lap = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 39000);
    final report = await SyncService(store, FakeServer()).sync();
    final saved = (await laps(store))[lap.id]!;
    expect(report.rejected, 1);
    expect(saved.syncStatus, SyncStatus.rejected);
    expect(saved.rejectCode, 'invalid_lap_time');
    expect(saved.rejectReason, contains('40000'));
    await db.close();
  });

  test('conflicto de UUID con datos distintos -> rejected (id_conflict)', () async {
    final (db, store) = await memoryStore();
    final server = FakeServer();
    final lap = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52000);
    // El servidor ya tiene ese UUID pero con OTRO tiempo.
    server.saved[lap.id] = Lap(id: lap.id, pilotId: 'luna', trackId: 'colina_nevada', lapMs: 49000, recordedAt: 'x');
    await SyncService(store, server).sync();
    final saved = (await laps(store))[lap.id]!;
    expect(saved.syncStatus, SyncStatus.rejected);
    expect(saved.rejectCode, 'id_conflict');
    await db.close();
  });

  test("'duplicate' (el servidor ya la tenía igual) -> synced", () async {
    final (db, store) = await memoryStore();
    final server = FakeServer();
    final lap = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52000);
    server.saved[lap.id] = lap; // se enviaron antes, pero la respuesta nunca llegó al celular
    final report = await SyncService(store, server).sync();
    expect(report.duplicates, 1);
    expect((await laps(store))[lap.id]!.syncStatus, SyncStatus.synced);
    await db.close();
  });

  test('sin conexión (modo avión): todo sigue pending y NO se intenta bajar la tabla', () async {
    final (db, store) = await memoryStore();
    final server = FakeServer()..offline = true;
    await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52000);
    await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 53000);
    final report = await SyncService(store, server).sync();
    expect(report.error, isNotNull);
    expect(report.stillPending, 2);
    expect((await store.pendingLaps()).length, 2);
    expect(server.cursorsReceived, isEmpty);
    expect(report.summary, contains('siguen guardadas'));
    await db.close();
  });

  test("error temporal por vuelta ('error') -> sigue pending y se reintenta después", () async {
    final (db, store) = await memoryStore();
    final server = FakeServer()..tempError = true;
    final lap = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52000);
    final svc = SyncService(store, server);
    final r1 = await svc.sync();
    expect(r1.stillPending, 1);
    expect((await laps(store))[lap.id]!.syncStatus, SyncStatus.pending);
    server.tempError = false; // el servidor se recupera
    final r2 = await svc.sync();
    expect(r2.uploaded, 1);
    expect((await laps(store))[lap.id]!.syncStatus, SyncStatus.synced);
    await db.close();
  });

  test('sincronizar DOS veces no duplica nada y no reenvía lo ya sincronizado', () async {
    final (db, store) = await memoryStore();
    final server = FakeServer();
    await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52000);
    await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 53000);
    final svc = SyncService(store, server);
    final r1 = await svc.sync();
    final r2 = await svc.sync();
    expect(r1.uploaded, 2);
    expect(r2.uploaded + r2.duplicates + r2.rejected, 0, reason: 'la segunda vez no hay nada que enviar');
    expect(server.saved.length, 2);
    expect(server.batchCalls, 1, reason: 'la 2.ª sincronización ni siquiera llama a /sync/batch');
    await db.close();
  });

  test('las rechazadas NO se reenvían en la siguiente sincronización', () async {
    final (db, store) = await memoryStore();
    final server = FakeServer();
    final bad = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 39000);
    final svc = SyncService(store, server);
    await svc.sync();
    expect(server.batchesReceived, [[bad.id]]);
    await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 55000);
    await svc.sync();
    expect(server.batchesReceived.last, isNot(contains(bad.id)));
    expect(server.batchesReceived.last.length, 1);
    await db.close();
  });

  test('reenviar tras perder la respuesta (servidor guardó, celular no se enteró) no duplica', () async {
    final (db, store) = await memoryStore();
    final server = FakeServer();
    final lap = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52000);
    await server.postBatch([lap]); // llegó al servidor pero el celular no vio la respuesta
    await SyncService(store, server).sync();
    expect(server.saved.length, 1);
    expect((await laps(store))[lap.id]!.syncStatus, SyncStatus.synced);
    await db.close();
  });

  test('los lotes respetan el tamaño máximo', () async {
    final (db, store) = await memoryStore();
    final server = FakeServer();
    for (var i = 0; i < 5; i++) {
      await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 50000 + i);
    }
    final report = await SyncService(store, server, batchSize: 2).sync();
    expect(server.batchCalls, 3);
    expect(report.uploaded, 5);
    await db.close();
  });

  test('descarga: guarda la tabla y el cursor de HORA DEL SERVIDOR, y lo usa la próxima vez', () async {
    final (db, store) = await memoryStore();
    final server = FakeServer()
      ..board = [const CachedEntry(pilotId: 'pino', rank: 1, bestLapMs: 48000, points: 25, lapsCount: 2, updatedAt: 'u')];
    final svc = SyncService(store, server);
    final r1 = await svc.sync();
    expect(r1.tracksUpdated, 1);
    expect((await store.cachedLeaderboard('colina_nevada')).single.pilotId, 'pino');
    final cursor = await store.lastServerTime('colina_nevada');
    expect(cursor, startsWith('T'));
    server.cursorsReceived.clear();
    server.board = []; // nada cambió desde el cursor
    await svc.sync();
    expect(server.cursorsReceived, everyElement(isNotNull));
    expect(server.cursorsReceived.first, cursor);
    expect((await store.cachedLeaderboard('colina_nevada')).single.pilotId, 'pino', reason: 'vacío = sin cambios, no borra la caché');
    await db.close();
  });

  test('si falla la descarga las subidas ya hechas se conservan', () async {
    final (db, store) = await memoryStore();
    final server = _FailsOnDownload();
    final lap = await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52000);
    final report = await SyncService(store, server).sync();
    expect(report.error, isNull);
    expect(report.downloadError, isNotNull);
    expect((await laps(store))[lap.id]!.syncStatus, SyncStatus.synced);
    await db.close();
  });
}

class _FailsOnDownload extends FakeServer {
  @override
  Future<LeaderboardResponse> getLeaderboard(String trackId, {String? updatedAfter}) =>
      throw ApiUnavailable('No hay conexión con el servidor.');
}
