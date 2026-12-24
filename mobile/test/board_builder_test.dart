import 'package:flutter_test/flutter_test.dart';
import 'package:nieve_veloz/logic/board_builder.dart';
import 'package:nieve_veloz/models/lap.dart';

Lap lap(String pilot, int ms, SyncStatus s, [String id = '']) => Lap(
    id: id.isEmpty ? '$pilot-$ms-${s.name}' : id, pilotId: pilot, trackId: 'colina_nevada', lapMs: ms, recordedAt: '2026-12-24T10:00:00Z', syncStatus: s);

CachedEntry entry(String pilot, int rank, int ms) =>
    CachedEntry(pilotId: pilot, rank: rank, bestLapMs: ms, points: pointsForRank(rank), lapsCount: 1, updatedAt: 'x');

void main() {
  test('tabla de puntos 25,18,15,12,10,8,6,4,2,1 y luego 0', () {
    expect([for (var r = 1; r <= 12; r++) pointsForRank(r)], [25, 18, 15, 12, 10, 8, 6, 4, 2, 1, 0, 0]);
    expect(pointsForRank(0), 0);
  });

  test('sin datos la tabla está vacía', () => expect(buildBoard([], []), isEmpty));

  test('solo caché del servidor: filas confirmadas, no provisionales', () {
    final rows = buildBoard([entry('luna', 1, 50000), entry('pino', 2, 52000)], []);
    expect(rows.map((r) => r.pilotId), ['luna', 'pino']);
    expect(rows.every((r) => !r.provisional), isTrue);
    expect(rows.map((r) => r.points), [25, 18]);
  });

  test('una vuelta pendiente mejor que la del servidor es provisional y sube de puesto', () {
    final rows = buildBoard([entry('luna', 1, 50000), entry('pino', 2, 52000)], [lap('pino', 48000, SyncStatus.pending)]);
    expect(rows.map((r) => r.pilotId), ['pino', 'luna']);
    expect(rows[0].provisional, isTrue);
    expect(rows[0].bestLapMs, 48000);
    expect(rows[1].provisional, isFalse);
    expect(rows.map((r) => r.points), [25, 18]);
  });

  test('una vuelta pendiente peor que la confirmada no cambia nada', () {
    final rows = buildBoard([entry('luna', 1, 50000)], [lap('luna', 60000, SyncStatus.pending)]);
    expect(rows.single.bestLapMs, 50000);
    expect(rows.single.provisional, isFalse);
  });

  test('un piloto que solo existe localmente aparece como provisional', () {
    final rows = buildBoard([entry('luna', 1, 50000)], [lap('bruma', 55000, SyncStatus.pending)]);
    expect(rows.map((r) => r.pilotId), ['luna', 'bruma']);
    expect(rows[1].provisional, isTrue);
  });

  test('las rechazadas NUNCA cuentan', () {
    final rows = buildBoard([], [lap('luna', 39000, SyncStatus.rejected), lap('luna', 61000, SyncStatus.pending)]);
    expect(rows.single.bestLapMs, 61000);
  });

  test('una vuelta sincronizada que aún no llegó a la caché cuenta y NO es provisional', () {
    final rows = buildBoard([], [lap('luna', 52000, SyncStatus.synced)]);
    expect(rows.single.provisional, isFalse);
  });

  test('empate: gana lo confirmado por el servidor', () {
    final rows = buildBoard([entry('pino', 1, 50000)], [lap('luna', 50000, SyncStatus.pending)]);
    expect(rows.map((r) => r.pilotId), ['pino', 'luna']);
  });

  test('11 pilotos: el 11.º tiene 0 puntos', () {
    final laps = [for (var i = 0; i < 11; i++) lap('p${i.toString().padLeft(2, '0')}', 50000 + i * 1000, SyncStatus.pending)];
    final rows = buildBoard([], laps);
    expect(rows.length, 11);
    expect(rows.map((r) => r.points), [25, 18, 15, 12, 10, 8, 6, 4, 2, 1, 0]);
  });
}
