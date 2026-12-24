// El servidor local del juego: solo 127.0.0.1, entrega los archivos del juego y rechaza rutas peligrosas.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nieve_veloz/game/game_server.dart';

Future<(int, List<int>, ContentType?)> get(GameServer s, String path) async {
  final c = HttpClient();
  try {
    final req = await c.getUrl(Uri(scheme: 'http', host: '127.0.0.1', port: s.port, path: path));
    final res = await req.close();
    final bytes = await res.fold<List<int>>([], (a, b) => a..addAll(b));
    return (res.statusCode, bytes, res.headers.contentType);
  } finally {
    c.close(force: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // las pruebas de widgets bloquean HTTP: aquí queremos el real, solo a 127.0.0.1

  late GameServer server;
  setUp(() async => server = await GameServer.start());
  tearDown(() => server.close());

  test('solo escucha en 127.0.0.1', () {
    expect(server.host, '127.0.0.1');
    expect(server.url('/index.html').host, '127.0.0.1');
  });

  test('entrega index.html, game.js, el circuito y el trineo (todo empaquetado, sin CDN)', () async {
    final (c1, b1, t1) = await get(server, '/index.html');
    expect(c1, 200);
    expect(t1?.mimeType, 'text/html');
    final html = utf8.decode(b1);
    expect(html, contains('game.js'));
    expect(html, isNot(contains('http://')), reason: 'nada de CDN ni enlaces externos');
    expect(html, isNot(contains('https://')));

    final (c2, b2, t2) = await get(server, '/game.js');
    expect(c2, 200);
    expect(t2?.mimeType, 'text/javascript');
    expect(b2.length, greaterThan(300000), reason: 'Three.js va dentro del paquete');

    final (c3, b3, t3) = await get(server, '/models/colina_nevada.glb');
    expect(c3, 200);
    expect(t3?.mimeType, 'model/gltf-binary');
    expect(String.fromCharCodes(b3.take(4)), 'glTF');

    final (c4, b4, _) = await get(server, '/models/trineo_base.glb');
    expect(c4, 200);
    expect(String.fromCharCodes(b4.take(4)), 'glTF');

    final (c5, b5, _) = await get(server, '/tracks/colina_nevada.json');
    expect(c5, 200);
    final json = jsonDecode(utf8.decode(b5)) as Map<String, dynamic>;
    expect(json['id'], 'colina_nevada');
    expect((json['checkpoints'] as List).length, 6);
  });

  test('la raíz sirve el juego y un archivo inexistente da 404', () async {
    expect((await get(server, '/')).$1, 200);
    expect((await get(server, '/no_existe.js')).$1, 404);
  });

  test('rutas peligrosas se rechazan (no se puede salir de la carpeta del juego)', () {
    expect(GameServer.assetPathFor('/../pubspec.yaml'), isNull);
    expect(GameServer.assetPathFor('/models/../../pubspec.yaml'), isNull);
    expect(GameServer.assetPathFor('/C:/Windows/win.ini'), isNull);
    expect(GameServer.assetPathFor('/models\\..\\x'), isNull);
    expect(GameServer.assetPathFor('/'), 'assets/game/index.html');
    expect(GameServer.assetPathFor('/models/colina_nevada.glb'), 'assets/game/models/colina_nevada.glb');
  });

  test('solo acepta GET y HEAD', () async {
    final c = HttpClient();
    final req = await c.postUrl(Uri(scheme: 'http', host: '127.0.0.1', port: server.port, path: '/index.html'));
    final res = await req.close();
    await res.drain<void>();
    expect(res.statusCode, 405);
    c.close(force: true);
  });
}
