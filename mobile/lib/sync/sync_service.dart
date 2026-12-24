// Sincronización: sube las vueltas 'pending' y baja la tabla de posiciones.
//
// Reglas (ver docs/plan.md):
//  - accepted / duplicate  -> 'synced'
//  - rejected              -> 'rejected' + motivo (y NUNCA se reenvía)
//  - error temporal / sin red / 5xx -> se queda 'pending' (se reintentará en la próxima sincronización)
// Reenviar es seguro: el servidor es idempotente por UUID, así que no se duplica nada.

import '../data/lap_store.dart';
import '../models/catalog.dart';
import 'lap_api.dart';

class SyncReport {
  SyncReport({
    this.uploaded = 0,
    this.duplicates = 0,
    this.rejected = 0,
    this.stillPending = 0,
    this.tracksUpdated = 0,
    this.error,
    this.downloadError,
  });

  int uploaded; // vueltas nuevas aceptadas
  int duplicates; // el servidor ya las tenía (iguales): también quedan 'synced'
  int rejected;
  int stillPending;
  int tracksUpdated;
  String? error; // falló la SUBIDA
  String? downloadError; // la subida fue bien pero falló la BAJADA

  bool get ok => error == null && downloadError == null;

  /// Resumen en español para mostrar en pantalla.
  String get summary {
    if (error != null) {
      return 'No se pudo sincronizar: $error Tus vueltas siguen guardadas en el celular.';
    }
    final parts = <String>[
      if (uploaded > 0) '$uploaded nueva${uploaded == 1 ? '' : 's'} aceptada${uploaded == 1 ? '' : 's'}',
      if (duplicates > 0) '$duplicates ya estaba${duplicates == 1 ? '' : 'n'} en el servidor',
      if (rejected > 0) '$rejected rechazada${rejected == 1 ? '' : 's'}',
      if (stillPending > 0) '$stillPending sigue${stillPending == 1 ? '' : 'n'} pendiente${stillPending == 1 ? '' : 's'}',
    ];
    final up = parts.isEmpty ? 'No había vueltas pendientes.' : '${parts.join(', ')}.';
    if (downloadError != null) return '$up No se pudo actualizar la tabla: $downloadError';
    return '$up Tabla actualizada.';
  }
}

class SyncService {
  SyncService(this._store, this._api, {DateTime Function()? clock, this.batchSize = 200})
      : _clock = clock ?? DateTime.now;

  final LapStore _store;
  final LapApi _api;
  final DateTime Function() _clock;
  final int batchSize; // el backend acepta hasta 200 por lote
  bool _running = false;

  bool get isRunning => _running;

  Future<SyncReport> sync() async {
    if (_running) return SyncReport(error: 'Ya hay una sincronización en curso.');
    _running = true;
    final report = SyncReport();
    try {
      await _upload(report);
      // Si no hubo conexión al subir, bajar también fallaría: se evita esperar otro timeout.
      if (report.error == null) await _download(report);
      report.stillPending = (await _store.pendingLaps()).length;
    } finally {
      _running = false;
    }
    return report;
  }

  Future<void> _upload(SyncReport report) async {
    final pending = await _store.pendingLaps(); // solo 'pending': las 'rejected' no se reenvían
    for (var start = 0; start < pending.length; start += batchSize) {
      final end = (start + batchSize).clamp(0, pending.length);
      final batch = pending.sublist(start, end);
      final List<BatchItemResult> results;
      try {
        results = await _api.postBatch(batch);
      } on ApiUnavailable catch (e) {
        report.error = e.message;
        return; // todo el lote queda 'pending'
      } catch (e) {
        report.error = 'Respuesta inesperada del servidor.';
        return;
      }
      final byIndex = {for (final r in results) r.index: r};
      for (var i = 0; i < batch.length; i++) {
        final lap = batch[i];
        final r = byIndex[i];
        if (r == null) continue; // sin respuesta para esta vuelta: sigue 'pending'
        switch (r.status) {
          case 'accepted':
            await _store.markSynced(lap.id, _clock());
            report.uploaded++;
          case 'duplicate':
            await _store.markSynced(lap.id, _clock());
            report.duplicates++;
          case 'rejected':
            await _store.markRejected(lap.id, code: r.code, reason: r.message);
            report.rejected++;
          default: // 'error' (temporal) o desconocido: se reintenta luego
            break;
        }
      }
    }
  }

  Future<void> _download(SyncReport report) async {
    for (final track in tracks) {
      try {
        final cursor = await _store.lastServerTime(track.id);
        final res = await _api.getLeaderboard(track.id, updatedAfter: cursor);
        if (res.entries.isNotEmpty) report.tracksUpdated++;
        await _store.saveLeaderboard(track.id, res.entries, res.serverTime);
      } on ApiUnavailable catch (e) {
        report.downloadError = e.message;
        return;
      } catch (_) {
        report.downloadError = 'Respuesta inesperada del servidor.';
        return;
      }
    }
  }
}
