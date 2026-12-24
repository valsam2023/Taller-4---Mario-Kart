// Pantalla de la carrera: WebView con el juego 3D (Three.js) servido desde 127.0.0.1.
// Horizontal mientras se corre; al salir vuelve a vertical.

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../app_state.dart';
import '../models/catalog.dart';
import '../models/lap.dart';
import '../ui/theme.dart';
import 'game_server.dart';
import 'race_session.dart';

/// true solo si se compila con --dart-define=NV_TEL=true (pruebas en el emulador).
const _telemetry = bool.fromEnvironment('NV_TEL');

/// Parámetros extra de prueba para el juego (solo con --dart-define=NV_QUERY=pr=1,aa=0). Se ignora en release.
const _extraQuery = String.fromEnvironment('NV_QUERY');

/// Abre la carrera. Se usa desde el botón "Iniciar / Registrar vuelta".
Future<void> openRaceScreen(BuildContext context, AppState state) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => RaceScreen(state: state, pilot: pilotById(state.pilotId), track: trackById(state.trackId)),
  ));
}

class RaceScreen extends StatefulWidget {
  const RaceScreen({super.key, required this.state, required this.pilot, required this.track});
  final AppState state;
  final PilotInfo pilot;
  final TrackInfo track;
  @override
  State<RaceScreen> createState() => _RaceScreenState();
}

String _hex(Color c) => (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

class _RaceScreenState extends State<RaceScreen> {
  GameServer? _server;
  WebViewController? _web;
  late final RaceSession _session;
  RaceResult? _result;
  String? _error;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _session = RaceSession(
      recordLap: widget.state.recordLap,
      onResult: (r) {
        if (mounted) setState(() => _result = r);
      },
      onExit: _exit,
      onError: (m) {
        if (mounted) setState(() => _error = m);
      },
      onLog: (l) => debugPrint(l),
    );
    _boot();
  }

  Future<void> _boot() async {
    try {
      await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      _session.bestMs = await widget.state.bestLapMs(widget.pilot.id, widget.track.id);
      final server = await GameServer.start();
      _server = server;
      if (!mounted) return;
      final suit = Color.lerp(widget.pilot.body, const Color(0xFF000000), 0.55)!;
      final url = server.url('/index.html', {
        'track': widget.track.id,
        'pilot': widget.pilot.id,
        'body': _hex(widget.pilot.body),
        'details': _hex(widget.pilot.details),
        'suit': _hex(suit),
        if (_session.bestMs != null) 'best': '${_session.bestMs}',
        if (kDebugMode) 'fps': '1',   // el contador de fps solo se ve en debug
        if (_telemetry) 'tel': '1',
        if (kDebugMode && _extraQuery.isNotEmpty) ...{for (final kv in _extraQuery.split(',')) if (kv.contains('=')) kv.split('=')[0]: kv.split('=')[1]},
      });
      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF173B6D))
        ..addJavaScriptChannel('NV', onMessageReceived: (m) => _session.handleMessage(m.message))
        ..setNavigationDelegate(NavigationDelegate(
          // El juego solo puede hablar con el servidor local: nada de internet.
          onNavigationRequest: (r) {
            final u = Uri.tryParse(r.url);
            return (u != null && (u.host == '127.0.0.1' || u.host == 'localhost')) ? NavigationDecision.navigate : NavigationDecision.prevent;
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? true) {
              if (mounted) setState(() => _error = e.description);
            }
          },
        ));
      if (kDebugMode) c.setOnConsoleMessage((m) => debugPrint('NV_JS ${m.level.name}: ${m.message}'));
      await c.loadRequest(url);
      if (mounted) setState(() => _web = c);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// Salir de la carrera. NO guarda nada: la vuelta solo se guarda al cruzar la meta.
  /// Se usa pop() directo (maybePop quedaría bloqueado por el propio PopScope).
  void _exit() {
    if (_closing || !mounted) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _server?.close();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _again() {
    setState(() => _result = null);
    _web?.runJavaScript('nvRestart()');
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    return PopScope(
      canPop: false, // el botón atrás de Android = salir de la carrera sin guardar nada (lo maneja _exit)
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF173B6D),
        body: Stack(children: [
          if (web != null)
            Positioned.fill(
              child: _gameView(web),
            )
          else
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (_error != null) _ErrorCard(message: _error!, onExit: _exit),
          if (_result != null) _ResultCard(result: _result!, onAgain: _again, onExit: _exit),
        ]),
      ),
    );
  }
}

/// El juego se queda con todos los toques (joystick + botones a la vez).
/// En Android se usa composición híbrida: el WebView es una vista nativa real (menos copias por cuadro).
Widget _gameView(WebViewController web) {
  final gestures = <Factory<OneSequenceGestureRecognizer>>{Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())};
  if (defaultTargetPlatform == TargetPlatform.android && web.platform is AndroidWebViewController) {
    return WebViewWidget.fromPlatformCreationParams(
      params: AndroidWebViewWidgetCreationParams(
        controller: web.platform,
        gestureRecognizers: gestures,
        displayWithHybridComposition: true,
      ),
    );
  }
  return WebViewWidget(controller: web, gestureRecognizers: gestures);
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onExit});
  final String message;
  final VoidCallback onExit;
  @override
  Widget build(BuildContext context) => Container(
        color: Colors.black54,
        alignment: Alignment.center,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('No se pudo abrir la carrera', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(key: const Key('race_error_exit'), onPressed: onExit, child: const Text('Volver')),
            ]),
          ),
        ),
      );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result, required this.onAgain, required this.onExit});
  final RaceResult result;
  final VoidCallback onAgain;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final best = result.personalBest;
    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            child: Row(children: [
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('🏁 ¡Meta!', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: kNight)),
                  Text(formatLapMs(result.lapMs),
                      key: const Key('result_time'), style: const TextStyle(fontSize: 54, fontWeight: FontWeight.w900, color: kRed, fontFeatures: [FontFeature.tabularFigures()])),
                  if (best)
                    const Text('🏆 ¡Nuevo mejor tiempo!', key: Key('result_best'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFFB07A00)))
                  else
                    Text('Tu mejor: ${formatLapMs(result.previousBestMs!)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('✔ Guardada en tu celular (${result.lap.syncStatus == SyncStatus.pending ? 'pendiente de sincronizar' : result.lap.syncStatus.name})',
                      key: const Key('result_saved'), style: const TextStyle(fontSize: 14, color: kGreen, fontWeight: FontWeight.w700)),
                ]),
              ),
              const SizedBox(width: 16),
              Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 190, child: FilledButton(key: const Key('race_again'), onPressed: onAgain, child: const Text('Otra vez'))),
                const SizedBox(height: 10),
                SizedBox(width: 190, child: OutlinedButton(key: const Key('race_exit'), onPressed: onExit, child: const Text('Salir'))),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
