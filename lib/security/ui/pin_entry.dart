// Teclado de PIN con puntos (como la maqueta del plan) y soporte de teclado
// físico en la PC: números, Retroceso y Enter.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../pin_policy.dart';
import 'lock_style.dart';

class PinEntry extends StatefulWidget {
  const PinEntry({
    super.key,
    required this.onSubmit,
    this.enabled = true,
    this.submitLabel = 'Entrar',
    this.bottomLeft,
  });

  /// Se llama con el PIN escrito; el campo se vacía enseguida.
  final ValueChanged<String> onSubmit;
  final bool enabled;
  final String submitLabel;

  /// Botón opcional en la esquina inferior izquierda (huella en Android).
  final Widget? bottomLeft;

  @override
  State<PinEntry> createState() => _PinEntryState();
}

class _PinEntryState extends State<PinEntry> {
  String _pin = '';

  bool get _canSubmit =>
      widget.enabled && _pin.length >= PinPolicy.minLength;

  void _digit(String d) {
    if (!widget.enabled || _pin.length >= PinPolicy.maxLength) return;
    setState(() => _pin += d);
  }

  void _backspace() {
    if (!widget.enabled || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _submit() {
    if (!_canSubmit) return;
    final pin = _pin;
    setState(() => _pin = '');
    widget.onSubmit(pin);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      _submit();
      return KeyEventResult.handled;
    }
    final c = _digitKeys[key] ?? event.character;
    if (c != null && c.length == 1 && '0123456789'.contains(c)) {
      _digit(c);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  static final Map<LogicalKeyboardKey, String> _digitKeys = {
    LogicalKeyboardKey.digit0: '0',
    LogicalKeyboardKey.digit1: '1',
    LogicalKeyboardKey.digit2: '2',
    LogicalKeyboardKey.digit3: '3',
    LogicalKeyboardKey.digit4: '4',
    LogicalKeyboardKey.digit5: '5',
    LogicalKeyboardKey.digit6: '6',
    LogicalKeyboardKey.digit7: '7',
    LogicalKeyboardKey.digit8: '8',
    LogicalKeyboardKey.digit9: '9',
    LogicalKeyboardKey.numpad0: '0',
    LogicalKeyboardKey.numpad1: '1',
    LogicalKeyboardKey.numpad2: '2',
    LogicalKeyboardKey.numpad3: '3',
    LogicalKeyboardKey.numpad4: '4',
    LogicalKeyboardKey.numpad5: '5',
    LogicalKeyboardKey.numpad6: '6',
    LogicalKeyboardKey.numpad7: '7',
    LogicalKeyboardKey.numpad8: '8',
    LogicalKeyboardKey.numpad9: '9',
  };

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PinDots(length: _pin.length),
          const SizedBox(height: 18),
          _PinPad(
            enabled: widget.enabled,
            onDigit: _digit,
            onBackspace: _backspace,
            bottomLeft: widget.bottomLeft,
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: LockStyle.primaryButton,
            onPressed: _canSubmit ? _submit : null,
            child: Text(widget.submitLabel),
          ),
        ],
      ),
    );
  }
}

/// Puntos del PIN: al menos 6, y uno más por cada dígito extra.
class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.length});

  final int length;

  @override
  Widget build(BuildContext context) {
    final count = length > PinPolicy.minLength ? length : PinPolicy.minLength;
    return Semantics(
      label: length == 1 ? '1 dígito escrito' : '$length dígitos escritos',
      liveRegion: true,
      child: ExcludeSemantics(
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (var i = 0; i < count; i++)
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < length ? RemiColors.bone : null,
                  border: Border.all(
                    color: i < length ? RemiColors.bone : RemiColors.muted,
                    width: 2,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PinPad extends StatelessWidget {
  const _PinPad({
    required this.enabled,
    required this.onDigit,
    required this.onBackspace,
    this.bottomLeft,
  });

  final bool enabled;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final Widget? bottomLeft;

  @override
  Widget build(BuildContext context) {
    Widget digit(String d) => PadKey(
          label: d,
          enabled: enabled,
          onTap: () => onDigit(d),
          child: Text(
            d,
            style: const TextStyle(
              fontFamily: RemiFonts.display,
              fontSize: 30,
              height: 1,
              color: RemiColors.bone,
            ),
          ),
        );
    Widget row(List<Widget> keys) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < keys.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                keys[i],
              ],
            ],
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row([digit('1'), digit('2'), digit('3')]),
        row([digit('4'), digit('5'), digit('6')]),
        row([digit('7'), digit('8'), digit('9')]),
        row([
          bottomLeft ?? const SizedBox(width: PadKey.width, height: PadKey.height),
          digit('0'),
          PadKey(
            label: 'Borrar',
            enabled: enabled,
            onTap: onBackspace,
            child: const Text(
              'Borrar',
              style: TextStyle(
                fontFamily: RemiFonts.body,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: RemiColors.bone,
              ),
            ),
          ),
        ]),
      ],
    );
  }
}

/// Tecla del teclado de PIN (al menos 48 dp).
class PadKey extends StatelessWidget {
  const PadKey({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.enabled = true,
  });

  static const double width = 76;
  static const double height = 58;

  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: height,
        child: Material(
          color: RemiColors.panel2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: RemiColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            canRequestFocus: false,
            hoverColor: RemiColors.red.withValues(alpha: 0.18),
            splashColor: RemiColors.red.withValues(alpha: 0.30),
            child: Center(
              child: Opacity(opacity: enabled ? 1 : 0.4, child: child),
            ),
          ),
        ),
      ),
    );
  }
}
