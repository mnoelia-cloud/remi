// Recuperación: con el código de recuperación se pone un PIN nuevo. También se
// usa si el almacenamiento seguro se perdió y solo queda el respaldo.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../key_crypto.dart' show sameSecret, wipe;
import '../pin_policy.dart';
import '../security_service.dart';
import 'lock_style.dart';
import 'skull.dart';

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({
    super.key,
    required this.service,
    required this.onRecovered,
    this.onCancel,
    this.lostStorage = false,
  });

  final SecurityService service;
  final ValueChanged<Uint8List> onRecovered;

  /// "Volver" al bloqueo. `null` si no hay a dónde volver.
  final VoidCallback? onCancel;

  /// `true` si no se encontró la llave en este equipo (solo el respaldo).
  final bool lostStorage;

  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final _code = TextEditingController();
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _code.dispose();
    _pin.dispose();
    _pin2.dispose();
    super.dispose();
  }

  void _clearPins() {
    _pin.clear();
    _pin2.clear();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final problem = PinPolicy.problem(_pin.text);
    if (problem != null) {
      setState(() => _message = problem);
      return;
    }
    if (!sameSecret(_pin.text, _pin2.text)) {
      setState(() => _message = 'Los PIN nuevos no coinciden.');
      _pin2.clear();
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    Uint8List? key;
    String? error;
    try {
      key = await widget.service.recover(_code.text, _pin.text);
      if (key == null) error = 'El código no es correcto. Revisa lo que anotaste.';
    } on PinRejectedException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No se pudo recuperar la llave en este equipo.';
    }
    if (!mounted) {
      wipe(key); // nadie la va a usar
      return;
    }
    if (key != null) {
      _code.clear();
      _clearPins();
      widget.onRecovered(key);
      return;
    }
    setState(() {
      _busy = false;
      _message = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pinField = <TextInputFormatter>[
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(PinPolicy.maxLength),
    ];
    return LockScaffold(children: [
      const Skull(width: 48),
      const SizedBox(height: 12),
      Semantics(
        header: true,
        child: const Text('Recupera tu acceso',
            style: LockStyle.title, textAlign: TextAlign.center),
      ),
      const SizedBox(height: 10),
      Text(
        widget.lostStorage
            ? 'No encontramos la llave de Remi en este equipo. Escribe tu '
                'código de recuperación para recuperarla y elige un PIN nuevo.'
            : 'Escribe tu código de recuperación y elige un PIN nuevo.',
        style: LockStyle.body,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 18),
      TextField(
        key: const ValueKey('rec-codigo'),
        controller: _code,
        enabled: !_busy,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        keyboardType: TextInputType.visiblePassword,
        style: LockStyle.fieldText,
        decoration: LockStyle.field('Código de recuperación',
            hint: 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX'),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('rec-pin'),
        controller: _pin,
        enabled: !_busy,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.number,
        inputFormatters: pinField,
        style: LockStyle.fieldText,
        decoration: LockStyle.field('PIN nuevo (al menos 6 números)'),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('rec-pin2'),
        controller: _pin2,
        enabled: !_busy,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.number,
        inputFormatters: pinField,
        style: LockStyle.fieldText,
        decoration: LockStyle.field('Repite el PIN nuevo'),
        onSubmitted: (_) => _submit(),
      ),
      const SizedBox(height: 18),
      FilledButton(
        style: LockStyle.primaryButton,
        onPressed: _busy ? null : _submit,
        child: Text(_busy ? 'Comprobando…' : 'Guardar PIN nuevo'),
      ),
      if (widget.onCancel != null) ...[
        const SizedBox(height: 8),
        TextButton(
          style: LockStyle.secondaryButton,
          onPressed: _busy ? null : widget.onCancel,
          child: const Text('Volver'),
        ),
      ],
      const SizedBox(height: 8),
      SizedBox(
        height: 48,
        child: Semantics(
          liveRegion: true,
          child: Text(_message ?? '',
              style: LockStyle.error, textAlign: TextAlign.center),
        ),
      ),
    ]);
  }
}
