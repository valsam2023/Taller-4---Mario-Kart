// La pantalla de la carrera debe poder cerrarse (botón de salir y botón atrás de Android).
// En pruebas no hay WebView real: la pantalla muestra su tarjeta de error, y de ahí se sale igual.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nieve_veloz/app_state.dart';
import 'package:nieve_veloz/game/race_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

void main() {
  setUpAll(initSqlite);

  Future<AppState> makeState(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late AppState state;
    await tester.runAsync(() async {
      final (_, store) = await memoryStore();
      state = AppState(store: store, prefs: prefs, release: false, api: FakeServer());
    });
    return state;
  }

  Future<void> openRace(WidgetTester tester, AppState state) async {
    HttpOverrides.global = null;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(child: FilledButton(key: const Key('open'), onPressed: () => openRaceScreen(context, state), child: const Text('abrir'))),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('open')));
    await tester.pump();
    // deja que corra el arranque real (SQLite + servidor local); sin WebView de plataforma cae en la tarjeta de error
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('el botón de salir cierra la carrera y vuelve al menú', (tester) async {
    final state = await makeState(tester);
    await openRace(tester, state);
    expect(find.byType(RaceScreen), findsOneWidget);
    expect(find.byKey(const Key('race_error_exit')), findsOneWidget);
    await tester.tap(find.byKey(const Key('race_error_exit')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(find.byType(RaceScreen), findsNothing);
    expect(find.byKey(const Key('open')), findsOneWidget);
    expect(await tester.runAsync(() => state.store.allLaps()), isEmpty, reason: 'salir no guarda nada');
  });

  testWidgets('el botón atrás de Android también cierra la carrera', (tester) async {
    final state = await makeState(tester);
    await openRace(tester, state);
    expect(find.byType(RaceScreen), findsOneWidget);
    await tester.binding.handlePopRoute(); // botón atrás
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(find.byType(RaceScreen), findsNothing);
    expect(await tester.runAsync(() => state.store.allLaps()), isEmpty);
  });
}
