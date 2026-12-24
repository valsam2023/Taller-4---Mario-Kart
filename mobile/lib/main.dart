import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'data/app_database.dart';
import 'data/lap_store.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await AppDatabase.open(); // SQLite local: todo funciona sin internet
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(store: LapStore(db), prefs: prefs, release: kReleaseMode);
  runApp(NieveVelozApp(state: state));
}

class NieveVelozApp extends StatelessWidget {
  const NieveVelozApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nieve Veloz',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: HomePage(state: state),
    );
  }
}
