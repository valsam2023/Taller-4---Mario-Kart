// Arma la tabla que se muestra: copia del servidor (SQLite) + vueltas locales.
// Función pura (sin base ni red) para poder probarla fácil.

import '../models/lap.dart';

/// Mismos puntos que el backend: 25,18,15,12,10,8,6,4,2,1 y 0 desde el puesto 11.
/// Se repite aquí SOLO para mostrar una tabla provisional sin conexión; los puntos
/// oficiales siempre son los que calcula el servidor.
int pointsForRank(int rank) {
  const table = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];
  return (rank >= 1 && rank <= 10) ? table[rank - 1] : 0;
}

class _Best {
  _Best(this.ms, this.provisional, this.order);
  int ms;
  bool provisional;
  int order; // puesto en la copia del servidor (para desempates); grande si no está
}

/// - Parte de la copia del servidor.
/// - Si una vuelta local 'pending' o 'synced' mejora el tiempo de un piloto (o el piloto
///   no aparece), se usa ese tiempo; es "provisional" solo si la vuelta sigue 'pending'.
/// - Las 'rejected' nunca cuentan.
List<BoardRow> buildBoard(List<CachedEntry> cache, List<Lap> localLaps) {
  final best = <String, _Best>{
    for (final e in cache) e.pilotId: _Best(e.bestLapMs, false, e.rank),
  };
  for (final lap in localLaps) {
    if (lap.syncStatus == SyncStatus.rejected) continue;
    final provisional = lap.syncStatus == SyncStatus.pending;
    final current = best[lap.pilotId];
    if (current == null) {
      best[lap.pilotId] = _Best(lap.lapMs, provisional, 1 << 30);
    } else if (lap.lapMs < current.ms) {
      current.ms = lap.lapMs;
      current.provisional = provisional;
    }
  }
  final entries = best.entries.toList()
    ..sort((a, b) {
      final byTime = a.value.ms.compareTo(b.value.ms);
      if (byTime != 0) return byTime;
      // Empate: gana lo ya confirmado por el servidor; luego su puesto; luego el id.
      final byConfirmed = (a.value.provisional ? 1 : 0).compareTo(b.value.provisional ? 1 : 0);
      if (byConfirmed != 0) return byConfirmed;
      final byOrder = a.value.order.compareTo(b.value.order);
      return byOrder != 0 ? byOrder : a.key.compareTo(b.key);
    });
  return [
    for (var i = 0; i < entries.length; i++)
      BoardRow(
        rank: i + 1,
        pilotId: entries[i].key,
        bestLapMs: entries[i].value.ms,
        points: pointsForRank(i + 1),
        provisional: entries[i].value.provisional,
      ),
  ];
}
