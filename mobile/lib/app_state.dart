// Estado de la app (un solo objeto compartido por todas las pantallas).
// Las pantallas LEEN de SQLite a través de aquí y nunca esperan a la red.

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/lap_store.dart';
import 'logic/board_builder.dart';
import 'models/catalog.dart';
import 'models/lap.dart';
import 'sync/lap_api.dart';
import 'sync/sync_service.dart';

/// En el emulador de Android, 10.0.2.2 es "el computador donde corre el emulador".
/// El puerto 8081 es el de este proyecto (el 8080 lo ocupa otro programa). Se cambia en Ajustes.
const defaultBackendUrl = 'http://10.0.2.2:8081/';

class BoardData {
  const BoardData(this.rows, this.pendingCount);
  final List<BoardRow> rows;
  final int pendingCount; // vueltas de este circuito que el servidor aún no confirmó
}

class AppState extends ChangeNotifier {
  AppState({required this.store, required this.prefs, required this.release, LapApi? api, SyncService? sync}) {
    pilotId = prefs.getString('pilot_id') ?? pilots.first.id;
    trackId = prefs.getString('track_id') ?? tracks.first.id;
    backendUrl = prefs.getString('backend_url') ?? defaultBackendUrl;
    this.api = api ?? HttpLapApi(baseUrl: () => backendUrl, release: release);
    _sync = sync ?? SyncService(store, this.api);
  }

  final LapStore store;
  final SharedPreferences prefs;
  final bool release;
  late final LapApi api;
  late final SyncService _sync;

  late String pilotId;
  late String trackId;
  late String backendUrl;
  bool syncing = false;
  SyncReport? lastReport;

  /// Sube cada vez que cambian los datos: las pantallas usan este número para recargar.
  int revision = 0;

  void selectPilot(String id) {
    pilotId = id;
    prefs.setString('pilot_id', id);
    notifyListeners();
  }

  void selectTrack(String id) {
    trackId = id;
    prefs.setString('track_id', id);
    notifyListeners();
  }

  /// Guarda la vuelta en SQLite al instante (queda 'pending'). Funciona sin internet.
  Future<Lap> recordLap(int lapMs) async {
    final lap = await store.insertPending(pilotId: pilotId, trackId: trackId, lapMs: lapMs);
    revision++;
    notifyListeners();
    return lap;
  }

  Future<List<Lap>> loadLaps() => store.allLaps();

  Future<Map<SyncStatus, int>> loadCounts() => store.countByStatus();

  /// Tabla de un circuito: SIEMPRE desde SQLite (copia del servidor + vueltas locales).
  Future<BoardData> loadBoard(String track) async {
    final cache = await store.cachedLeaderboard(track);
    final laps = await store.allLaps(trackId: track);
    return BoardData(buildBoard(cache, laps), laps.where((l) => l.syncStatus == SyncStatus.pending).length);
  }

  Future<void> runSync() async {
    if (syncing) return;
    syncing = true;
    notifyListeners();
    try {
      lastReport = await _sync.sync();
    } finally {
      syncing = false;
      revision++;
      notifyListeners();
    }
  }

  /// Devuelve un mensaje de error en español, o null si se guardó bien.
  String? saveBackendUrl(String raw) {
    final error = validateBackendUrl(raw, release: release);
    if (error != null) return error;
    backendUrl = normalizeBackendUrl(raw);
    prefs.setString('backend_url', backendUrl);
    notifyListeners();
    return null;
  }

  void resetBackendUrl() {
    backendUrl = defaultBackendUrl;
    prefs.remove('backend_url');
    notifyListeners();
  }
}
