// Cliente HTTP del backend. Detrás de una interfaz (`LapApi`) para que las pruebas
// usen un servidor falso sin red.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/lap.dart';

/// Resultado de UNA vuelta dentro de POST /sync/batch.
class BatchItemResult {
  const BatchItemResult({required this.index, this.id, required this.status, this.code, this.message});
  final int index;
  final String? id;

  /// accepted | duplicate | rejected | error
  final String status;
  final String? code;
  final String? message;
}

class LeaderboardResponse {
  const LeaderboardResponse({required this.trackId, required this.serverTime, required this.entries});
  final String trackId;
  final String? serverTime; // hora del SERVIDOR: el cursor de la próxima descarga
  final List<CachedEntry> entries;
}

/// El servidor no respondió bien (sin red, tiempo agotado, 5xx...). Las vueltas se quedan 'pending'.
class ApiUnavailable implements Exception {
  ApiUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class LapApi {
  Future<List<BatchItemResult>> postBatch(List<Lap> laps);
  Future<LeaderboardResponse> getLeaderboard(String trackId, {String? updatedAfter});
  Future<void> health();
}

/// Valida la URL del backend. En RELEASE solo se acepta HTTPS (o HTTP hacia 127.0.0.1 / localhost,
/// que es lo único que permite la configuración de red de Android en release).
/// Devuelve un texto de error en español, o `null` si está bien.
String? validateBackendUrl(String raw, {required bool release}) {
  final text = raw.trim();
  if (text.isEmpty) return 'Escribe la dirección del servidor.';
  final uri = Uri.tryParse(text);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) {
    return 'La dirección no es válida. Ejemplo: http://10.0.2.2:8081/';
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') return 'Debe empezar con http:// o https://';
  final local = uri.host == '127.0.0.1' || uri.host == 'localhost';
  if (release && uri.scheme == 'http' && !local) {
    return 'En la versión release el servidor debe usar HTTPS (HTTP solo hacia 127.0.0.1).';
  }
  return null;
}

/// Deja la URL con una barra final: "http://10.0.2.2:8081" -> "http://10.0.2.2:8081/".
String normalizeBackendUrl(String raw) {
  final t = raw.trim();
  return t.endsWith('/') ? t : '$t/';
}

class HttpLapApi implements LapApi {
  HttpLapApi({required this.baseUrl, required this.release, http.Client? client, this.timeout = const Duration(seconds: 8)})
      : _client = client ?? http.Client();

  /// Se pide cada vez, así un cambio en Ajustes se aplica sin reiniciar la app.
  final String Function() baseUrl;
  final bool release;
  final Duration timeout;
  final http.Client _client;

  Uri _uri(String path, [Map<String, String>? query]) {
    final url = baseUrl();
    final error = validateBackendUrl(url, release: release);
    if (error != null) throw ApiUnavailable(error);
    return Uri.parse(normalizeBackendUrl(url)).resolve(path).replace(queryParameters: query);
  }

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on ApiUnavailable {
      rethrow;
    } on TimeoutException {
      throw ApiUnavailable('El servidor no respondió a tiempo.');
    } catch (_) {
      // SocketException (modo avión, sin red), ClientException, etc.
      throw ApiUnavailable('No hay conexión con el servidor.');
    }
  }

  @override
  Future<void> health() async {
    final r = await _send(() => _client.get(_uri('health')));
    if (r.statusCode != 200) throw ApiUnavailable('El servidor respondió ${r.statusCode}.');
  }

  @override
  Future<List<BatchItemResult>> postBatch(List<Lap> laps) async {
    final body = jsonEncode({'laps': laps.map((l) => l.toApiJson()).toList()});
    final r = await _send(() => _client.post(_uri('sync/batch'), headers: {'Content-Type': 'application/json'}, body: body));
    if (r.statusCode != 200) throw ApiUnavailable('El servidor respondió ${r.statusCode} al sincronizar.');
    final json = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    return (json['results'] as List)
        .map((e) => e as Map<String, dynamic>)
        .map((e) => BatchItemResult(
              index: e['index'] as int,
              id: e['id'] as String?,
              status: e['status'] as String,
              code: e['code'] as String?,
              message: e['message'] as String?,
            ))
        .toList();
  }

  @override
  Future<LeaderboardResponse> getLeaderboard(String trackId, {String? updatedAfter}) async {
    final query = {'track_id': trackId, 'updated_after': ?updatedAfter};
    final r = await _send(() => _client.get(_uri('leaderboard', query)));
    if (r.statusCode != 200) throw ApiUnavailable('El servidor respondió ${r.statusCode} al pedir la tabla.');
    final json = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    return LeaderboardResponse(
      trackId: json['track_id'] as String,
      serverTime: json['server_time'] as String?,
      entries: (json['entries'] as List)
          .map((e) => e as Map<String, dynamic>)
          .map((e) => CachedEntry(
                pilotId: e['pilot_id'] as String,
                rank: e['rank'] as int,
                bestLapMs: e['best_lap_ms'] as int,
                points: e['points'] as int,
                lapsCount: e['laps_count'] as int,
                updatedAt: e['updated_at'] as String,
              ))
          .toList(),
    );
  }
}
