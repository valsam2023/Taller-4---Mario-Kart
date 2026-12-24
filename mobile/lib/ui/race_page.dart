import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models/catalog.dart';
import '../models/lap.dart';
import 'theme.dart';
import 'widgets.dart';

/// Pantalla "Carrera": elegir piloto y circuito y registrar una vuelta.
/// En la fase 5 el tiempo vendrá del juego 3D; aquí un cronómetro lo reemplaza.
class RacePage extends StatefulWidget {
  const RacePage({super.key, required this.state});
  final AppState state;
  @override
  State<RacePage> createState() => _RacePageState();
}

class _RacePageState extends State<RacePage> {
  final _watch = Stopwatch();
  Timer? _ticker;

  bool get _running => _watch.isRunning;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Un solo botón: primera pulsación inicia, segunda registra la vuelta.
  Future<void> _startOrRegister() async {
    if (!_running) {
      _watch.reset();
      _watch.start();
      _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => setState(() {}));
      setState(() {});
      return;
    }
    _watch.stop();
    _ticker?.cancel();
    final ms = _watch.elapsedMilliseconds;
    setState(() {});
    await _save(ms.clamp(1, 1 << 30));
  }

  void _cancel() {
    _watch.stop();
    _watch.reset();
    _ticker?.cancel();
    setState(() {});
  }

  Future<void> _save(int ms) async {
    final lap = await widget.state.recordLap(ms);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Vuelta guardada: ${formatLapMs(lap.lapMs)} (pendiente de sincronizar)', style: const TextStyle(fontSize: 16)),
      duration: const Duration(seconds: 3),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        return ListView(padding: const EdgeInsets.all(16), children: [
          const SectionTitle('1. Elige tu piloto'),
          LayoutBuilder(builder: (context, c) {
            final w = (c.maxWidth - 10) / 2;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final p in pilots) SizedBox(width: w, child: _PilotCard(p, selected: p.id == state.pilotId, onTap: () => state.selectPilot(p.id))),
            ]);
          }),
          const SectionTitle('2. Elige el circuito'),
          for (final t in tracks) _TrackCard(t, selected: t.id == state.trackId, onTap: () => state.selectTrack(t.id)),
          const SectionTitle('3. ¡A deslizar!'),
          if (_running)
            Container(
              key: const Key('stopwatch'),
              padding: const EdgeInsets.symmetric(vertical: 18),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(color: kNight, borderRadius: BorderRadius.circular(18)),
              child: Center(
                child: Text(formatLapMs(_watch.elapsedMilliseconds),
                    style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900, color: Colors.white, fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ),
          FilledButton.icon(
            key: const Key('start_register'),
            onPressed: _startOrRegister,
            icon: Icon(_running ? Icons.flag : Icons.play_arrow, size: 30),
            label: Text(_running ? 'Registrar vuelta' : 'Iniciar / Registrar vuelta'),
          ),
          if (_running) TextButton(onPressed: _cancel, child: const Text('Cancelar', style: TextStyle(fontSize: 17))),
          const SizedBox(height: 6),
          const Text(
            'Cada vuelta se guarda en tu celular al instante, aunque no tengas internet. '
            'Después puedes sincronizarla. (Una vuelta debe durar más de 40 s para ser válida.)',
            style: TextStyle(fontSize: 14, color: Colors.black54),
          ),
          if (kDebugMode) ...[
            const SectionTitle('🛠 Solo modo debug'),
            OutlinedButton(
              key: const Key('debug_39000'),
              onPressed: () => _save(39000),
              child: const Text('Probar vuelta de 39000 ms (inválida)'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('debug_valid'),
              onPressed: () => _save(45000 + Random().nextInt(15000)),
              child: const Text('Vuelta de prueba válida (45–60 s)'),
            ),
          ],
          const SizedBox(height: 24),
        ]);
      },
    );
  }
}

class _PilotCard extends StatelessWidget {
  const _PilotCard(this.pilot, {required this.selected, required this.onTap});
  final PilotInfo pilot;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: 'Piloto ${pilot.name}',
      child: InkWell(
        key: Key('pilot_${pilot.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          constraints: const BoxConstraints(minHeight: 112),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? kRed : Colors.black12, width: selected ? 3.5 : 1.5),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              // Los dos colores del trineo del piloto (carrocería y detalles).
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(shape: BoxShape.circle, color: pilot.body, border: Border.all(color: pilot.details, width: 6)),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(pilot.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              if (selected) const Icon(Icons.check_circle, color: kRed),
            ]),
            const SizedBox(height: 6),
            Text(pilot.personality, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
          ]),
        ),
      ),
    );
  }
}

class _TrackCard extends StatelessWidget {
  const _TrackCard(this.track, {required this.selected, required this.onTap});
  final TrackInfo track;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        key: Key('track_${track.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? kGreen : Colors.black12, width: selected ? 3.5 : 1.5),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(track.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(track.ambient, style: const TextStyle(fontSize: 13, color: Colors.black54)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('❄' * track.level, style: const TextStyle(fontSize: 16)),
              Text(track.difficulty, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kNight)),
            ]),
            if (selected) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.check_circle, color: kGreen)),
          ]),
        ),
      ),
    );
  }
}
