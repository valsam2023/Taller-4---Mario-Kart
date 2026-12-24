import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models/catalog.dart';
import '../models/lap.dart';
import 'theme.dart';
import 'widgets.dart';

/// Historial de vueltas con su estado: pendiente, sincronizada o rechazada (con el motivo).
class LapsPage extends StatelessWidget {
  const LapsPage({super.key, required this.state});
  final AppState state;

  static String _when(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return iso;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        return ListView(padding: const EdgeInsets.all(16), children: [
          SyncPanel(state: state),
          const SectionTitle('Mis vueltas'),
          FutureBuilder<List<Lap>>(
            key: ValueKey('laps-${state.revision}'),
            future: state.loadLaps(),
            builder: (context, snap) {
              if (!snap.hasData) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
              final laps = snap.data!;
              if (laps.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Aún no tienes vueltas. Ve a «Carrera» y registra la primera.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: Colors.black54)),
                );
              }
              final pending = laps.where((l) => l.syncStatus == SyncStatus.pending).length;
              final synced = laps.where((l) => l.syncStatus == SyncStatus.synced).length;
              final rejected = laps.where((l) => l.syncStatus == SyncStatus.rejected).length;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('Pendientes: $pending   ·   Sincronizadas: $synced   ·   Rechazadas: $rejected',
                      key: const Key('lap_counts'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kNight)),
                ),
                for (final lap in laps) _LapTile(lap),
              ]);
            },
          ),
          const SizedBox(height: 24),
        ]);
      },
    );
  }
}

class _LapTile extends StatelessWidget {
  const _LapTile(this.lap);
  final Lap lap;

  @override
  Widget build(BuildContext context) {
    final pilot = pilotById(lap.pilotId);
    final track = trackById(lap.trackId);
    return Container(
      key: Key('lap_${lap.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.black12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(shape: BoxShape.circle, color: pilot.body, border: Border.all(color: pilot.details, width: 4)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(formatLapMs(lap.lapMs), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900))),
          StatusChip(lap.syncStatus),
        ]),
        const SizedBox(height: 4),
        Text('${pilot.name} · ${track.name}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        Text(LapsPage._when(lap.recordedAt), style: const TextStyle(fontSize: 13, color: Colors.black54)),
        if (lap.syncStatus == SyncStatus.rejected)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Motivo: ${lap.rejectReason ?? 'rechazada por el servidor'}${lap.rejectCode == null ? '' : ' (${lap.rejectCode})'}',
              key: Key('reject_${lap.id}'),
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: kRed),
            ),
          ),
      ]),
    );
  }
}
