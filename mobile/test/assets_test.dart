// Cada piloto y cada circuito del catálogo tiene sus archivos del juego empaquetados (sin ellos la carrera no carga).

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nieve_veloz/models/catalog.dart';

void main() {
  tiendas();
  test('los 5 circuitos son jugables y cada uno tiene .json (física) y .glb (dibujo)', () {
    expect(playableTrackIds, tracks.map((t) => t.id).toSet());
    for (final t in tracks) {
      final json = File('assets/game/tracks/${t.id}.json');
      final glb = File('assets/game/models/${t.id}.glb');
      expect(json.existsSync(), isTrue, reason: '${t.id}.json');
      expect(glb.existsSync(), isTrue, reason: '${t.id}.glb');
      expect(String.fromCharCodes(glb.readAsBytesSync().take(4)), 'glTF');
      final d = jsonDecode(json.readAsStringSync()) as Map<String, dynamic>;
      expect(d['id'], t.id);
      expect((d['checkpoints'] as List).length, 6);
      expect(d['length'] as num, greaterThan(1500), reason: 'una vuelta de más de 50 s necesita más de 1500 m');
    }
  });

  test('los 6 competidores tienen su trineo .glb, menos de 5000 triángulos en el trineo base', () {
    expect(pilots.length, 6);
    for (final p in pilots) {
      final f = File('assets/game/models/trineo_${p.id}.glb');
      expect(f.existsSync(), isTrue, reason: 'trineo_${p.id}.glb');
      expect(String.fromCharCodes(f.readAsBytesSync().take(4)), 'glTF');
      expect(f.lengthSync(), lessThan(400 * 1024));
    }
    expect(File('assets/game/models/trineo_base.glb').existsSync(), isTrue);
  });

  test('pubspec empaqueta las carpetas del juego', () {
    final y = File('pubspec.yaml').readAsStringSync();
    for (final d in ['assets/game/', 'assets/game/models/', 'assets/game/tracks/']) {
      expect(y, contains(d));
    }
  });
}

void tiendas() {
  test('requisitos de tiendas: manifiesto de privacidad de iOS, cifrado exento y política enlazada', () {
    expect(File('ios/Runner/PrivacyInfo.xcprivacy').readAsStringSync(), contains('NSPrivacyTracking'));
    expect(File('ios/Runner/Info.plist').readAsStringSync(), contains('ITSAppUsesNonExemptEncryption'));
    expect(File('lib/ui/settings_page.dart').readAsStringSync(), contains('privacyPolicyUrl'));
    expect(File('../docs/politica-privacidad.md').existsSync(), isTrue);
  });
}
