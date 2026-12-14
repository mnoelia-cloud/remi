// Configuración inicial: crear el PIN, mostrar el código de recuperación una
// sola vez y confirmarlo. Nada se guarda hasta la confirmación.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../key_crypto.dart' show sameSecret, wipe;
import '../pin_policy.dart';
import '../security_service.dart';
import 'lock_style.dart';
import 'pin_entry.dart';
import 'skull.dart';

enum _Step { create, confirm, preparing, showCode, confirmCode, saving }

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.service, required this.onDone});

  final SecurityService service;
  final ValueChanged<Uint8List> onDone;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  _Step _step = _Step.create;
  String? _firstPin;
  PendingSetup? _pending;
  String? _message;
  final _codeField = TextEditingController();

  @override
  void dispose() {
    // Si se abandona la configuración, la clave nueva no queda en memoria.
    _pending?.discard();
    _pending = null;
    _codeField.dispose();
    super.dispose();
  }

  void _onCreate(String pin) {
    final problem = PinPolicy.problem(pin);
    setState(() {
      if (problem != null) {
        _message = problem;
      } else {
        _firstPin = pin;
        _message = null;
        _step = _Step.confirm;
      }
    });
  }

  Future<void> _onConfirm(String pin) async {
    final first = _firstPin;
    if (first == null || !sameSecret(pin, first)) {
      setState(() {
        _firstPin = null;
        _message = 'Los PIN no coinciden. Vuelve a crearlo.';
        _step = _Step.create;
      });
      return;
    }
    setState(() {
      _firstPin = null;
      _message = null;
      _step = _Step.preparing;
    });
    try {
      final pending = await widget.service.prepareSetup(pin);
      if (!mounted) return;
      setState(() {
        _pending = pending;
        _step = _Step.showCode;
      });
    } on PinRejectedException catch (e) {
      if (!mounted) return;
      setState(() {
        _message = e.message;
        _step = _Step.create;
      });
    }
  }

  Future<void> _onConfirmCode() async {
    final pending = _pending;
    if (pending == null) return;
    if (!pending.matchesRecoveryCode(_codeField.text)) {
      setState(() => _message = 'El código no coincide. Revisa lo que anotaste.');
      return;
    }
    setState(() {
      _message = null;
      _step = _Step.saving;
    });
    try {
      final key = await widget.service.commitSetup(pending);
      _pending = null;
      if (!mounted) {
        wipe(key); // nadie la va a usar
        return;
      }
      _codeField.clear();
      widget.onDone(key);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'No se pudo guardar la llave. Inténtalo otra vez.';
        _step = _Step.confirmCode;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return switch (_step) {
      _Step.create => _pinStep(
          key: const ValueKey('crear'),
          title: 'Crea tu PIN',
          text: widget.service.platform.allowsBiometrics
              ? 'Usa al menos 6 números. Después también podrás abrir Remi '
                  'con tu huella o tu rostro.'
              : 'Usa al menos 6 números. Remi te lo pedirá cada vez que lo '
                  'abras en este equipo.',
          advice: 'Mejor ${PinPolicy.recommendedLength} dígitos o más',
          onSubmit: _onCreate,
        ),
      _Step.confirm => _pinStep(
          key: const ValueKey('confirmar'),
          title: 'Repite tu PIN',
          text: 'Escríbelo otra vez para confirmar.',
          onSubmit: _onConfirm,
        ),
      _Step.preparing => _working('Preparando tu llave…'),
      _Step.saving => _working('Guardando tu llave…'),
      _Step.showCode => _showCode(),
      _Step.confirmCode => _confirmCode(),
    };
  }

  Widget _pinStep({
    required Key key,
    required String title,
    required String text,
    String? advice,
    required ValueChanged<String> onSubmit,
  }) {
    return LockScaffold(key: key, children: [
      const Skull(),
      const SizedBox(height: 12),
      Semantics(
        header: true,
        child: Text(title, style: LockStyle.title, textAlign: TextAlign.center),
      ),
      const SizedBox(height: 6),
      Text(text, style: LockStyle.body, textAlign: TextAlign.center),
      if (advice != null) ...[
        const SizedBox(height: 4),
        Text(advice, style: LockStyle.strong, textAlign: TextAlign.center),
      ],
      const SizedBox(height: 16),
      PinEntry(submitLabel: 'Siguiente', onSubmit: onSubmit),
      const SizedBox(height: 14),
      _messageText(),
    ]);
  }

  Widget _working(String text) {
    return LockScaffold(children: [
      const Skull(),
      const SizedBox(height: 24),
      const SizedBox(
        width: 36,
        height: 36,
        child: CircularProgressIndicator(color: RemiColors.red, strokeWidth: 3),
      ),
      const SizedBox(height: 16),
      Text(text, style: LockStyle.body, textAlign: TextAlign.center),
    ]);
  }

  Widget _showCode() {
    final code = _pending!.recoveryCode;
    final groups = code.split('-');
    return LockScaffold(children: [
      const Skull(width: 48),
      const SizedBox(height: 12),
      Semantics(
        header: true,
        child: const Text('Tu código de recuperación',
            style: LockStyle.title, textAlign: TextAlign.center),
      ),
      const SizedBox(height: 10),
      const Text(
        'Anótalo en papel y guárdalo en un lugar seguro. Si olvidas tu PIN, es '
        'la única forma de abrir tus datos.',
        style: LockStyle.body,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 18),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
        decoration: BoxDecoration(
          color: RemiColors.panel,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: RemiColors.red, width: 2),
        ),
        child: Semantics(
          label: 'Código de recuperación: ${groups.join(', ')}',
          child: ExcludeSemantics(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 10,
              children: [
                for (final g in groups) Text(g, style: LockStyle.code),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      const Text(
        'No se volverá a mostrar. No le tomes captura ni lo guardes en el '
        'celular o la PC.',
        style: LockStyle.strong,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 20),
      FilledButton(
        style: LockStyle.primaryButton,
        onPressed: () => setState(() {
          _message = null;
          _step = _Step.confirmCode;
        }),
        child: const Text('Ya lo anoté'),
      ),
    ]);
  }

  Widget _confirmCode() {
    return LockScaffold(children: [
      const Skull(width: 48),
      const SizedBox(height: 12),
      Semantics(
        header: true,
        child: const Text('Confirma tu código',
            style: LockStyle.title, textAlign: TextAlign.center),
      ),
      const SizedBox(height: 10),
      const Text(
        'Escribe el código que anotaste, para estar seguros de que lo tienes.',
        style: LockStyle.body,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 18),
      TextField(
        key: const ValueKey('codigo'),
        controller: _codeField,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        keyboardType: TextInputType.visiblePassword,
        style: LockStyle.fieldText,
        decoration: LockStyle.field('Código de recuperación',
            hint: 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX'),
        onSubmitted: (_) => _onConfirmCode(),
      ),
      const SizedBox(height: 18),
      FilledButton(
        style: LockStyle.primaryButton,
        onPressed: _onConfirmCode,
        child: const Text('Confirmar'),
      ),
      const SizedBox(height: 8),
      TextButton(
        style: LockStyle.secondaryButton,
        onPressed: () => setState(() {
          _message = null;
          _step = _Step.showCode;
        }),
        child: const Text('Ver el código otra vez'),
      ),
      const SizedBox(height: 8),
      _messageText(),
    ]);
  }

  Widget _messageText() {
    return SizedBox(
      height: 48,
      child: Semantics(
        liveRegion: true,
        child: Text(_message ?? '',
            style: LockStyle.error, textAlign: TextAlign.center),
      ),
    );
  }
}
