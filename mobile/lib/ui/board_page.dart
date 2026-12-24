import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models/catalog.dart';
import '../models/lap.dart';
import 'theme.dart';
import 'widgets.dart';

/// Tabla de posiciones. SIEMPRE se lee de SQLite (copia del servidor + vueltas locales);
/// las vueltas aún no confirmadas salen como "provisional".
class BoardPage extends StatelessWidget {
  const BoardPage({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        return ListView(padding: const EdgeInsets.all(16), children: [
          SyncPanel(state: state),
          const SectionTitle('Circuito'),
          SizedBox(
            height: 52,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final t in tracks)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: Key('board_track_${t.id}'),
                    label: Text(t.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    selected: t.id == state.trackId,
                    onSelected: (_) => state.selectTrack(t.id),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          FutureBuilder<BoardData>(
            key: ValueKey('${state.revision}-${state.trackId}'),
            future: state.loadBoard(state.trackId),
            builder: (context, snap) {
              if (!snap.hasData) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
              final data = snap.data!;
              if (data.rows.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Todavía no hay tiempos en este circuito. ¡Registra una vuelta o sincroniza!',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: Colors.black54)),
                );
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (data.pendingCount > 0)
                  Container(
                    key: const Key('provisional_banner'),
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFFFF3E0), borderRadius: BorderRadius.circular(12)),
                    child: Text(
                      '⏳ Tienes ${data.pendingCount} vuelta${data.pendingCount == 1 ? '' : 's'} sin sincronizar en este circuito: '
                      'los tiempos marcados "provisional" y los puntos pueden cambiar.',
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                for (final row in data.rows) _BoardRowTile(row),
              ]);
            },
          ),
          const SizedBox(height: 24),
        ]);
      },
    );
  }
}

class _BoardRowTile extends StatelessWidget {
  const _BoardRowTile(this.row);
  final BoardRow row;

  @override
  Widget build(BuildContext context) {
    final pilot = pilotById(row.pilotId);
    final medal = switch (row.rank) { 1 => '🥇', 2 => '🥈', 3 => '🥉', _ => '${row.rank}' };
    return Container(
      key: Key('row_${row.pilotId}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: row.provisional ? const Color(0xFFFFF8E8) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: row.provisional ? const Color(0xFFE0A030) : Colors.black12, width: row.provisional ? 2 : 1),
      ),
      child: Row(children: [
        SizedBox(width: 40, child: Text(medal, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900))),
        const SizedBox(width: 6),
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(shape: BoxShape.circle, color: pilot.body, border: Border.all(color: pilot.details, width: 4)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(pilot.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            Text(formatLapMs(row.bestLapMs) + (row.provisional ? '  · provisional' : ''),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: row.provisional ? const Color(0xFFB26A00) : Colors.black54)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${row.points}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: kRed)),
          const Text('puntos', style: TextStyle(fontSize: 12, color: Colors.black54)),
        ]),
      ]),
    );
  }
}
