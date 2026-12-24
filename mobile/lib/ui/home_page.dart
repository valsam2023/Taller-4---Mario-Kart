import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import 'board_page.dart';
import 'laps_page.dart';
import 'race_page.dart';
import 'settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.state});
  final AppState state;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final pages = [
      RacePage(state: state),
      BoardPage(state: state),
      LapsPage(state: state),
      SettingsPage(state: state),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('❄ Nieve Veloz ❄')),
      body: SafeArea(child: IndexedStack(index: _tab, children: pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.flag_outlined, size: 28), selectedIcon: Icon(Icons.flag, size: 28), label: 'Carrera'),
          NavigationDestination(icon: Icon(Icons.emoji_events_outlined, size: 28), selectedIcon: Icon(Icons.emoji_events, size: 28), label: 'Tabla'),
          NavigationDestination(icon: Icon(Icons.list_alt_outlined, size: 28), selectedIcon: Icon(Icons.list_alt, size: 28), label: 'Vueltas'),
          NavigationDestination(icon: Icon(Icons.settings_outlined, size: 28), selectedIcon: Icon(Icons.settings, size: 28), label: 'Ajustes'),
        ],
      ),
    );
  }
}
