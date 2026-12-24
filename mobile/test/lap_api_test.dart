import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nieve_veloz/models/lap.dart';
import 'package:nieve_veloz/sync/lap_api.dart';

const lap = Lap(id: '3f2b8c1e-5a4d-4e7a-9b21-0c6f1d2a8e11', pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52340, recordedAt: '2026-12-24T18:30:00.000Z');

HttpLapApi api(MockClient c, {String url = 'http://10.0.2.2:8081/', bool release = false}) =>
    HttpLapApi(baseUrl: () => url, release: release, client: c);

void main() {
  group('validateBackendUrl', () {
    test('acepta la URL por defecto del emulador en debug', () => expect(validateBackendUrl('http://10.0.2.2:8081/', release: false), isNull));
    test('acepta IP local en debug', () => expect(validateBackendUrl('http://192.168.1.20:8081', release: false), isNull));
    test('release: HTTP a una IP de red se rechaza', () => expect(validateBackendUrl('http://192.168.1.20:8081', release: true), contains('HTTPS')));
    test('release: HTTP a 10.0.2.2 se rechaza', () => expect(validateBackendUrl('http://10.0.2.2:8081/', release: true), isNotNull));
    test('release: HTTPS se acepta', () => expect(validateBackendUrl('https://api.ejemplo.com/', release: true), isNull));
    test('release: HTTP solo a 127.0.0.1 / localhost', () {
      expect(validateBackendUrl('http://127.0.0.1:8081/', release: true), isNull);
      expect(validateBackendUrl('http://localhost:8081/', release: true), isNull);
    });
    test('vacío o mal escrito', () {
      expect(validateBackendUrl('', release: false), isNotNull);
      expect(validateBackendUrl('hola', release: false), isNotNull);
      expect(validateBackendUrl('ftp://x.com/', release: false), isNotNull);
    });
    test('normalize agrega la barra final', () {
      expect(normalizeBackendUrl(' http://10.0.2.2:8081 '), 'http://10.0.2.2:8081/');
      expect(normalizeBackendUrl('http://10.0.2.2:8081/'), 'http://10.0.2.2:8081/');
    });
  });

  group('HttpLapApi', () {
    test('postBatch envía el JSON del contrato y entiende cada resultado', () async {
      late http.Request seen;
      final c = MockClient((req) async {
        seen = req;
        return http.Response(
            jsonEncode({'results': [
              {'index': 0, 'id': lap.id, 'status': 'accepted', 'server_updated_at': '2026-12-24T18:31:00Z'},
              {'index': 1, 'status': 'rejected', 'code': 'invalid_lap_time', 'message': 'muy corta'},
            ]}),
            200,
            headers: {'content-type': 'application/json'});
      });
      final res = await api(c).postBatch([lap, lap]);
      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'http://10.0.2.2:8081/sync/batch');
      final body = jsonDecode(seen.body) as Map<String, dynamic>;
      expect((body['laps'] as List).first, {'id': lap.id, 'pilot_id': 'luna', 'track_id': 'colina_nevada', 'lap_ms': 52340, 'recorded_at': '2026-12-24T18:30:00.000Z'});
      expect(res[0].status, 'accepted');
      expect(res[1].code, 'invalid_lap_time');
      expect(res[1].message, 'muy corta');
    });

    test('getLeaderboard pide track_id y updated_after bien codificados', () async {
      late Uri seen;
      final c = MockClient((req) async {
        seen = req.url;
        return http.Response(
            jsonEncode({'track_id': 'colina_nevada', 'server_time': '2026-12-24T18:31:00.5Z', 'entries': [
              {'rank': 1, 'pilot_id': 'luna', 'best_lap_ms': 52340, 'points': 25, 'laps_count': 3, 'updated_at': 'u'}
            ]}),
            200);
      });
      final res = await api(c).getLeaderboard('colina_nevada', updatedAfter: '2026-12-24T18:00:00+00:00');
      expect(seen.path, '/leaderboard');
      expect(seen.queryParameters, {'track_id': 'colina_nevada', 'updated_after': '2026-12-24T18:00:00+00:00'});
      expect(res.serverTime, '2026-12-24T18:31:00.5Z');
      expect(res.entries.single.points, 25);
    });

    test('sin cursor no manda updated_after', () async {
      late Uri seen;
      final c = MockClient((req) async {
        seen = req.url;
        return http.Response(jsonEncode({'track_id': 't', 'server_time': null, 'entries': []}), 200);
      });
      final res = await api(c).getLeaderboard('t');
      expect(seen.queryParameters.containsKey('updated_after'), isFalse);
      expect(res.serverTime, isNull);
    });

    test('sin red (SocketException) -> ApiUnavailable', () async {
      final c = MockClient((_) async => throw const SocketException('sin red'));
      expect(() => api(c).postBatch([lap]), throwsA(isA<ApiUnavailable>()));
    });

    test('503 del servidor -> ApiUnavailable', () async {
      final c = MockClient((_) async => http.Response('{}', 503));
      expect(() => api(c).postBatch([lap]), throwsA(isA<ApiUnavailable>()));
      expect(() => api(c).getLeaderboard('x'), throwsA(isA<ApiUnavailable>()));
    });

    test('tiempo agotado -> ApiUnavailable', () async {
      final c = MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return http.Response('{}', 200);
      });
      final slow = HttpLapApi(baseUrl: () => 'http://10.0.2.2:8081/', release: false, client: c, timeout: const Duration(milliseconds: 30));
      expect(() => slow.health(), throwsA(isA<ApiUnavailable>()));
    });

    test('release con HTTP a una IP de red: ni siquiera se hace la petición', () async {
      var called = false;
      final c = MockClient((_) async { called = true; return http.Response('{}', 200); });
      await expectLater(api(c, url: 'http://192.168.1.20:8081/', release: true).health(), throwsA(isA<ApiUnavailable>()));
      expect(called, isFalse);
    });

    test('la URL se lee en cada llamada (un cambio en Ajustes se aplica sin reiniciar)', () async {
      var url = 'http://10.0.2.2:8081/';
      final seen = <String>[];
      final c = MockClient((req) async { seen.add(req.url.toString()); return http.Response('ok', 200); });
      final a = HttpLapApi(baseUrl: () => url, release: false, client: c);
      await a.health();
      url = 'http://192.168.1.20:8081';
      await a.health();
      expect(seen, ['http://10.0.2.2:8081/health', 'http://192.168.1.20:8081/health']);
    });
  });
}
