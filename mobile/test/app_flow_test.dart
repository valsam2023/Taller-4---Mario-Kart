// Prueba de interfaz: recorre la app como lo haría una persona (guardar vueltas,
// ver estados, sincronizar, ver el rechazo) con SQLite real y un servidor falso.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nieve_veloz/app_state.dart';
import 'package:nieve_veloz/main.dart';
import 'package:nieve_veloz/models/catalog.dart';
import 'package:nieve_veloz/sync/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

/// ListView construye sus hijos solo cuando aparecen: hay que desplazarse hasta el widget.
Future<void> scrollTo(WidgetTester tester, Finder finder) =>
    tester.scrollUntilVisible(finder, 250, scrollable: find.byType(Scrollable).first);

/// Cierra el árbol y deja pasar el tiempo para que no queden temporizadores pendientes.
Future<void> finish(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(null);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 11));
}

void main() {
  setUpAll(initSqlite);

  testWidgets('guardar vueltas sin red, ver pendientes, sincronizar y ver el rechazo del 39000', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final server = FakeServer()..offline = true; // empieza en "modo avión"
    late AppState state;
    await tester.runAsync(() async {
      final (_, store) = await memoryStore();
      state = AppState(store: store, prefs: prefs, release: false, api: server, sync: SyncService(store, server));
    });

    await tester.binding.setSurfaceSize(const Size(420, 1000));
    await tester.pumpWidget(NieveVelozApp(state: state));
    await tester.pump();

    // La URL por defecto es la del emulador.
    expect(state.backendUrl, 'http://10.0.2.2:8081/');

    // Elegir piloto y circuito.
    await scrollTo(tester, find.byKey(const Key('pilot_chispa')));
    await tester.tap(find.byKey(const Key('pilot_chispa')));
    await scrollTo(tester, find.byKey(const Key('track_lago_helado')));
    await tester.tap(find.byKey(const Key('track_lago_helado')));
    await tester.pump();
    expect(state.pilotId, 'chispa');
    expect(state.trackId, 'lago_helado');

    // Dos vueltas (una válida, una de 39000) guardadas SIN red.
    final valid = find.byKey(const Key('debug_valid'));
    await scrollTo(tester, valid);
    await scrollTo(tester, find.byKey(const Key('debug_39000')));
    await tester.runAsync(() async {
      await tester.tap(valid);
      await tester.tap(find.byKey(const Key('debug_39000')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    // Ir a "Vueltas": ambas pendientes.
    await tester.tap(find.text('Vueltas'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.text('Pendiente'), findsNWidgets(2));
    expect(find.textContaining('Pendientes: 2'), findsOneWidget);

    // Sincronizar con el servidor caído: siguen pendientes y se explica por qué.
    await tester.runAsync(() async {
      await tester.tap(find.text('Sincronizar'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.text('Pendiente'), findsNWidgets(2));
    expect(find.textContaining('siguen guardadas'), findsOneWidget);

    // Vuelve la red: sincronizar -> 1 sincronizada y 1 rechazada con motivo.
    server.offline = false;
    await tester.runAsync(() async {
      await tester.tap(find.text('Sincronizar'));
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.text('Sincronizada'), findsOneWidget);
    expect(find.text('Rechazada'), findsOneWidget);
    expect(find.textContaining('40000'), findsWidgets);
    expect(find.textContaining('invalid_lap_time'), findsOneWidget);
    expect(server.saved.length, 1);

    // Segunda sincronización: nada nuevo, nada se duplica.
    await tester.runAsync(() async {
      await tester.tap(find.text('Sincronizar'));
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    expect(server.saved.length, 1);
    expect(server.batchCalls, 1, reason: 'no había nada pendiente que reenviar');

    await finish(tester);
  });

  testWidgets('"Iniciar / Registrar vuelta" abre la carrera; al terminar queda pending; salir a mitad no guarda', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late AppState state;
    await tester.runAsync(() async {
      final (_, store) = await memoryStore();
      state = AppState(store: store, prefs: prefs, release: false, api: FakeServer());
    });
    final opened = <String>[];
    var finishRace = true;
    state.raceLauncher = (context, st) async {
      opened.add('${st.pilotId}/${st.trackId}');
      if (finishRace) await st.recordLap(67097); // la carrera real guarda sola al cruzar la meta
    };
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    await tester.pumpWidget(NieveVelozApp(state: state));
    await tester.pump();

    // 1) carrera completa: se abre con el piloto/circuito elegidos y la vuelta queda 'pending'
    final start = find.byKey(const Key('start_register'));
    await scrollTo(tester, start);
    await tester.ensureVisible(start);
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(start);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(opened, ['luna/colina_nevada']);
    var laps = await tester.runAsync(() => state.store.allLaps());
    expect(laps, hasLength(1));
    expect(laps!.single.syncStatus.name, 'pending');
    expect(laps.single.lapMs, 67097);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('1 vuelta pendiente'), findsOneWidget);

    // 2) salir a mitad de carrera: no se guarda nada nuevo
    finishRace = false;
    await tester.runAsync(() async {
      await tester.tap(start);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(opened, hasLength(2));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300))); // termina de consultar SQLite
    await tester.pump();
    laps = await tester.runAsync(() => state.store.allLaps());
    expect(laps, hasLength(1), reason: 'salir sin cruzar la meta no guarda nada');

    // 3) los cinco circuitos se pueden correr: cada uno abre la carrera con su propio id
    for (final t in tracks) {
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
      state.selectTrack(t.id);
      await tester.pump(const Duration(milliseconds: 500));
      await scrollTo(tester, start);
      await tester.ensureVisible(start);
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(start);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      expect(opened.last, 'luna/${t.id}');
    }
    expect(opened, hasLength(2 + tracks.length));
    await finish(tester);
  });

  testWidgets('Ajustes: URL editable, validación y restablecer', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late AppState state;
    await tester.runAsync(() async {
      final (_, store) = await memoryStore();
      state = AppState(store: store, prefs: prefs, release: false, api: FakeServer());
    });
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    await tester.pumpWidget(NieveVelozApp(state: state));
    await tester.tap(find.text('Ajustes'));
    await tester.pump();

    await tester.enterText(find.byKey(const Key('url_field')), 'http://192.168.1.20:8081');
    await tester.tap(find.byKey(const Key('save_url')));
    await tester.pump();
    expect(state.backendUrl, 'http://192.168.1.20:8081/');
    expect(prefs.getString('backend_url'), 'http://192.168.1.20:8081/');

    await tester.enterText(find.byKey(const Key('url_field')), 'esto no es una url');
    await tester.tap(find.byKey(const Key('save_url')));
    await tester.pump();
    expect(state.backendUrl, 'http://192.168.1.20:8081/', reason: 'una URL inválida no se guarda');
    expect(find.byKey(const Key('settings_message')), findsOneWidget);

    await scrollTo(tester, find.byKey(const Key('reset_url')));
    await tester.tap(find.byKey(const Key('reset_url')));
    await tester.pump();
    expect(state.backendUrl, defaultBackendUrl);
    await finish(tester);
  });

  testWidgets('la tabla muestra las vueltas pendientes como provisionales', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late AppState state;
    await tester.runAsync(() async {
      final (_, store) = await memoryStore();
      state = AppState(store: store, prefs: prefs, release: false, api: FakeServer()..offline = true);
      await store.insertPending(pilotId: 'luna', trackId: 'colina_nevada', lapMs: 52340);
    });
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    await tester.pumpWidget(NieveVelozApp(state: state));
    await tester.tap(find.text('Tabla'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.byKey(const Key('row_luna')), findsOneWidget);
    expect(find.textContaining('provisional'), findsWidgets);
    expect(find.byKey(const Key('provisional_banner')), findsOneWidget);
    await finish(tester);
  });
}
