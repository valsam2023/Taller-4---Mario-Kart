import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models/lap.dart';
import 'theme.dart';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(text, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kNight)),
      );
}

/// Etiqueta de estado de una vuelta: pendiente / sincronizada / rechazada.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (status) {
      SyncStatus.pending => ('Pendiente', const Color(0xFFB26A00), Icons.schedule),
      SyncStatus.synced => ('Sincronizada', kGreen, Icons.check_circle),
      SyncStatus.rejected => ('Rechazada', kRed, Icons.cancel),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 14)),
      ]),
    );
  }
}

/// Botón grande "Sincronizar" + resultado de la última sincronización.
class SyncPanel extends StatelessWidget {
  const SyncPanel({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final report = state.lastReport;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton.icon(
        onPressed: state.syncing ? null : state.runSync,
        style: FilledButton.styleFrom(backgroundColor: kGreen),
        icon: state.syncing
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
            : const Icon(Icons.sync, size: 28),
        label: Text(state.syncing ? 'Sincronizando…' : 'Sincronizar'),
      ),
      if (report != null && !state.syncing)
        Container(
          key: const Key('sync_result'),
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: (report.ok ? kGreen : (report.error != null ? kRed : const Color(0xFFB26A00))).withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(report.summary, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
    ]);
  }
}
