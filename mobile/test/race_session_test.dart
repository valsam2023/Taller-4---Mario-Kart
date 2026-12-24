// Reglas de guardado de la carrera: la vuelta se guarda UNA vez al cruzar la meta;
// salir a mitad de carrera no guarda nada; mensajes basura se ignoran.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nieve_veloz/game/race_session.dart';
import 'package:nieve_veloz/models/lap.dart';

import 'helpers.dart';

String finish(String run, int ms) => jsonEncode({'type': 'finish', 'run': run, 'lap_ms': ms});

void main() {
  setUpAll(initSqlite);

  test('al cruzar la meta se guarda una sola vez como pending y se muestra el resultado', () async {
    final (_, store) = await memoryStore();
    RaceResult? shown;
    var saves = 0;
    final session = RaceSession(
      recordLap: (ms) async {
        saves++;
        return store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: ms);
      },
      onResult: (r) => shown = r,
    );
    await session.handleMessage(finish('a-1', 67097));
    // el mismo mensaje llega otra vez (reintento del WebView): no se duplica
    await session.handleMessage(finish('a-1', 67097));
    await session.handleMessage(finish('a-1', 67097));
    expect(saves, 1);
    final laps = await store.allLaps();
    expect(laps, hasLength(1));
    expect(laps.single.syncStatus, SyncStatus.pending);
    expect(laps.single.lapMs, 67097);
    expect(shown, isNotNull);
    expect(shown!.lapMs, 67097);
    expect(shown!.personalBest, isTrue, reason: 'primera vuelta = mejor tiempo');
  });

  test('"Otra vez": una carrera nueva (otro run) se guarda aparte y compara con el mejor', () async {
    final (_, store) = await memoryStore();
    final results = <RaceResult>[];
    final session = RaceSession(
      recordLap: (ms) => store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: ms),
      bestMs: 70000,
      onResult: results.add,
    );
    await session.handleMessage(finish('r-1', 75000));
    await session.handleMessage(finish('r-2', 66000));
    expect(await store.allLaps(), hasLength(2));
    expect(results[0].personalBest, isFalse);
    expect(results[0].previousBestMs, 70000);
    expect(results[1].personalBest, isTrue);
    expect(results[1].previousBestMs, 70000, reason: 'el mejor guardado antes de esa vuelta');
    expect(session.bestMs, 66000);
  });

  test('salir a mitad de carrera NO guarda nada', () async {
    final (_, store) = await memoryStore();
    var exited = false;
    final session = RaceSession(
      recordLap: (ms) => store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: ms),
      onExit: () => exited = true,
    );
    await session.handleMessage(jsonEncode({'type': 'started', 'run': 'x'}));
    await session.handleMessage(jsonEncode({'type': 'fps', 'avg': 58.0, 'min': 40.0}));
    await session.handleMessage(jsonEncode({'type': 'exit'}));
    expect(exited, isTrue);
    expect(await store.allLaps(), isEmpty);
    expect(session.savedLaps, 0);
  });

  test('mensajes corruptos o inválidos se ignoran y no guardan nada', () async {
    final (_, store) = await memoryStore();
    final session = RaceSession(recordLap: (ms) => store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: ms));
    for (final bad in [
      'esto no es json',
      '[1,2,3]',
      '{"type":"finish"}',
      '{"type":"finish","run":"a","lap_ms":"67000"}',
      '{"type":"finish","run":"a","lap_ms":0}',
      '{"type":"finish","run":"a","lap_ms":-5}',
      '{"type":"finish","run":5,"lap_ms":67000}',
      '{"type":"otra_cosa"}',
    ]) {
      await session.handleMessage(bad);
    }
    expect(await store.allLaps(), isEmpty);
  });

  test('un error del juego se avisa a la pantalla', () async {
    String? msg;
    final session = RaceSession(recordLap: (ms) => throw StateError('no debe guardar'), onError: (m) => msg = m);
    await session.handleMessage(jsonEncode({'type': 'error', 'message': 'WebGL no disponible'}));
    expect(msg, 'WebGL no disponible');
  });

  test('las estadísticas de fps se recuerdan', () async {
    final session = RaceSession(recordLap: (ms) => throw StateError('no'));
    await session.handleMessage(jsonEncode({'type': 'fps', 'avg': 57.5, 'min': 40.0}));
    expect(session.lastFps?['avg'], 57.5);
  });
}
