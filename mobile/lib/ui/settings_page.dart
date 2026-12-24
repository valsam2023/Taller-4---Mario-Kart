import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../sync/lap_api.dart';
import 'theme.dart';
import 'widgets.dart';

/// Ajustes: dirección del servidor (editable) y prueba de conexión.
/// Enlace público a la política de privacidad (también debe ponerse en App Store Connect y Play Console).
const privacyPolicyUrl = 'https://github.com/valsam2023/Taller-4---Mario-Kart/blob/main/docs/politica-privacidad.md';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.state});
  final AppState state;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _controller = TextEditingController(text: widget.state.backendUrl);
  String? _message;
  bool _messageIsError = false;
  bool _testing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final error = widget.state.saveBackendUrl(_controller.text);
    setState(() {
      _message = error ?? 'Guardado: ${widget.state.backendUrl}';
      _messageIsError = error != null;
      if (error == null) _controller.text = widget.state.backendUrl;
    });
  }

  Future<void> _test() async {
    final error = widget.state.saveBackendUrl(_controller.text);
    if (error != null) {
      setState(() { _message = error; _messageIsError = true; });
      return;
    }
    setState(() { _testing = true; _message = null; });
    try {
      await widget.state.api.health();
      setState(() { _message = '✅ Conexión correcta con ${widget.state.backendUrl}'; _messageIsError = false; });
    } on ApiUnavailable catch (e) {
      setState(() { _message = '❌ ${e.message}'; _messageIsError = true; });
    } finally {
      setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      const SectionTitle('Dirección del servidor'),
      TextField(
        key: const Key('url_field'),
        controller: _controller,
        keyboardType: TextInputType.url,
        autocorrect: false,
        style: const TextStyle(fontSize: 18),
        decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'URL del backend', hintText: 'http://10.0.2.2:8081/'),
      ),
      const SizedBox(height: 12),
      FilledButton(key: const Key('save_url'), onPressed: _save, child: const Text('Guardar')),
      const SizedBox(height: 10),
      OutlinedButton(key: const Key('test_url'), onPressed: _testing ? null : _test, child: Text(_testing ? 'Probando…' : 'Probar conexión')),
      const SizedBox(height: 10),
      TextButton(
        key: const Key('reset_url'),
        onPressed: () {
          widget.state.resetBackendUrl();
          setState(() { _controller.text = widget.state.backendUrl; _message = 'Restablecida la dirección por defecto.'; _messageIsError = false; });
        },
        child: const Text('Restablecer (emulador: 10.0.2.2)', style: TextStyle(fontSize: 16)),
      ),
      if (_message != null)
        Container(
          key: const Key('settings_message'),
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: (_messageIsError ? kRed : kGreen).withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
          child: Text(_message!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
      const SectionTitle('Cuál dirección usar'),
      const Text(
        '• Emulador de Android: http://10.0.2.2:8081/ (10.0.2.2 es tu computador).\n'
        '• Celular real: la IP de tu computador en la red Wi-Fi, por ejemplo http://192.168.x.x:8081/.\n'
        '• Versión release: el servidor debe usar HTTPS.',
        style: TextStyle(fontSize: 15, height: 1.4),
      ),
      const SectionTitle('Política de privacidad'),
      Text(
        'Nieve Veloz no pide cuenta ni datos personales y no usa publicidad ni rastreo. Solo guarda en tu celular el piloto, '
        'el circuito y el tiempo de cada vuelta. Si pulsas «Sincronizar», esas vueltas se envían al servidor que configuraste arriba. '
        'Desinstalar la app borra todo lo del celular.\n\n'
        'Política completa: $privacyPolicyUrl',
        key: const Key('privacy_policy'),
        style: const TextStyle(fontSize: 15, height: 1.4),
      ),
      const SectionTitle('Información'),
      Text(kReleaseMode ? 'Versión: release' : 'Versión: debug', style: const TextStyle(fontSize: 15)),
      const SizedBox(height: 24),
    ]);
  }
}
