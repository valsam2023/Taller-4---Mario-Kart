// Servidor LOCAL mínimo: entrega el juego (HTML, JS, .glb, .json) desde los assets de la app,
// solo en 127.0.0.1 (nadie más en la red puede conectarse) y sin internet.
// Se usa porque un WebView con file:// bloquea módulos y .glb; así todo cargan desde http://127.0.0.1:<puerto>/.

import 'dart:io';

import 'package:flutter/services.dart';

class GameServer {
  GameServer._(this._server, this._bundle);

  final HttpServer _server;
  final AssetBundle _bundle;

  static const _types = {
    'html': 'text/html; charset=utf-8',
    'js': 'text/javascript; charset=utf-8',
    'json': 'application/json; charset=utf-8',
    'glb': 'model/gltf-binary',
    'css': 'text/css; charset=utf-8',
    'png': 'image/png',
  };

  /// Arranca en un puerto libre, SOLO en la interfaz de loopback.
  static Future<GameServer> start({AssetBundle? bundle}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final gs = GameServer._(server, bundle ?? rootBundle);
    server.listen(gs._handle);
    return gs;
  }

  int get port => _server.port;
  String get host => '127.0.0.1';

  Uri url(String path, [Map<String, String>? query]) => Uri(scheme: 'http', host: host, port: port, path: path, queryParameters: query);

  Future<void> close() => _server.close(force: true);

  /// Convierte la ruta pedida en una ruta de assets, o null si no es segura.
  static String? assetPathFor(String uriPath) {
    final segments = uriPath.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return 'assets/game/index.html';
    for (final s in segments) {
      if (s == '.' || s == '..' || s.contains('\\') || s.contains(':')) return null;
    }
    return 'assets/game/${segments.join('/')}';
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      if (req.method != 'GET' && req.method != 'HEAD') {
        res.statusCode = HttpStatus.methodNotAllowed;
      } else {
        final path = assetPathFor(Uri.decodeFull(req.uri.path));
        if (path == null) {
          res.statusCode = HttpStatus.forbidden;
        } else {
          final data = await _bundle.load(path);
          final ext = path.contains('.') ? path.split('.').last.toLowerCase() : '';
          res.headers.contentType = ContentType.parse(_types[ext] ?? 'application/octet-stream');
          res.headers.set('Cache-Control', 'no-cache');
          res.headers.set('X-Content-Type-Options', 'nosniff');
          res.contentLength = data.lengthInBytes;
          if (req.method == 'GET') res.add(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        }
      }
    } catch (_) {
      res.statusCode = HttpStatus.notFound; // el asset no existe
    }
    await res.close();
  }
}
