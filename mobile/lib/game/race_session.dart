// Lógica (sin pantalla ni WebView) que entiende los mensajes del juego.
// Reglas: al cruzar la meta la vuelta se guarda UNA sola vez en SQLite como 'pending';
// si el jugador sale a mitad de carrera, no se guarda nada.

import 'dart:convert';

import '../models/lap.dart';

class RaceResult {
  const RaceResult({required this.lap, required this.previousBestMs});
  final Lap lap;
  final int? previousBestMs; // mejor tiempo guardado antes de esta vuelta (null = primera vuelta)
  int get lapMs => lap.lapMs;
  bool get personalBest => previousBestMs == null || lapMs < previousBestMs!;
}

class RaceSession {
  RaceSession({required this.recordLap, this.bestMs, this.onResult, this.onExit, this.onError, this.onReady, this.onLog});

  /// Guarda la vuelta en SQLite (queda 'pending').
  final Future<Lap> Function(int lapMs) recordLap;
  int? bestMs;
  final void Function(RaceResult result)? onResult;
  final void Function()? onExit;
  final void Function(String message)? onError;
  final void Function()? onReady;
  final void Function(String line)? onLog;

  final Set<String> _handledRuns = {};
  int savedLaps = 0;
  Map<String, dynamic>? lastFps;

  /// Procesa un mensaje JSON enviado por el juego (canal "NV").
  Future<void> handleMessage(String raw) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return; // mensaje corrupto: se ignora
    }
    if (decoded is! Map) return;
    switch (decoded['type']) {
      case 'finish':
        await _onFinish(decoded);
      case 'exit':
        onExit?.call(); // salir a mitad de carrera: NO se guarda nada
      case 'ready':
        onReady?.call();
      case 'error':
        onError?.call('${decoded['message']}');
      case 'fps':
        lastFps = Map<String, dynamic>.from(decoded);
        onLog?.call('NV_FPS ${jsonEncode(decoded)}');
      case 'tel':
      case 'touch':
      case 'layout':
        onLog?.call('NV_${(decoded['type'] as String).toUpperCase()} ${jsonEncode(decoded)}');
    }
  }

  Future<void> _onFinish(Map msg) async {
    final run = msg['run'];
    final ms = msg['lap_ms'];
    if (run is! String || ms is! int || ms <= 0) return;
    if (!_handledRuns.add(run)) return; // la misma carrera no se guarda dos veces
    final previous = bestMs;
    final lap = await recordLap(ms);
    savedLaps++;
    if (bestMs == null || ms < bestMs!) bestMs = ms;
    onLog?.call('NV_FPS_FINISH avg=${msg['fps_avg']} min=${msg['fps_min']}');
    onResult?.call(RaceResult(lap: lap, previousBestMs: previous));
  }
}
