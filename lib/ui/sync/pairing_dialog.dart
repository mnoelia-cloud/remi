// Emparejar. En la PC muestra el QR (vence a los 2 minutos); en el celular
// espera a que termine la conexión con lo que escaneó. En los dos, al final
// aparece el código de 4 dígitos para confirmar que coinciden.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../theme/tokens.dart';
import 'sync_controller.dart';

enum _Stage { starting, showQr, connecting, code, saving, done, expired, error }

/// Cuadro de emparejamiento. [qr] null = lado PC (muestra el QR); con [qr] =
/// lado celular (ya escaneó). Devuelve el dispositivo emparejado, o null.
class PairingDialog extends StatefulWidget {
  const PairingDialog({super.key, required this.controller, required this.now, this.qr, this.isGone});

  /// Remi se bloqueó: tras un `await` no se sigue ni se cierra nada.
  final bool Function()? isGone;

  final SyncController controller;
  final DateTime Function() now;
  final String? qr;

  @override
  State<PairingDialog> createState() => _PairingDialogState();
}

class _PairingDialogState extends State<PairingDialog> {
  _Stage _stage = _Stage.starting;
  String? _qr;
  DateTime? _expires;
  String? _code;
  String? _error;
  SyncDevice? _device;
  Completer<bool>? _answer;
  Timer? _tick;
  int _run = 0;
  bool _finished = false;

  bool get _host => widget.qr == null;

  bool get _gone => !mounted || (widget.isGone?.call() ?? false);

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _run++;
    final a = _answer;
    if (a != null && !a.isCompleted) a.complete(false);
    if (_host && !_finished) unawaited(_safeCancel());
    super.dispose();
  }

  Future<void> _safeCancel() async {
    try {
      await widget.controller.cancelPairing();
    } catch (_) {}
  }

  Future<bool> _confirm(int run, String code) {
    if (_gone || run != _run) return Future.value(false);
    final a = Completer<bool>();
    _answer = a;
    setState(() {
      _code = code;
      _stage = _Stage.code;
    });
    return a.future;
  }

  void _fail(int run, Object e) {
    if (_gone || run != _run) return;
    _tick?.cancel();
    setState(() {
      _stage = _Stage.error;
      _error = e is UserMessageException ? e.message : 'No se pudo emparejar. Intenta de nuevo.';
    });
  }

  void _success(int run, SyncDevice d) {
    if (_gone || run != _run) return;
    _tick?.cancel();
    _finished = true;
    setState(() {
      _device = d;
      _stage = _Stage.done;
    });
  }

  Future<void> _start() async {
    final run = ++_run;
    _tick?.cancel();
    setState(() {
      _stage = _host ? _Stage.starting : _Stage.connecting;
      _code = null;
      _error = null;
    });
    try {
      if (_host) {
        final invite = await widget.controller.startPairing(confirm: (code) => _confirm(run, code));
        if (_gone || run != _run) return;
        setState(() {
          _qr = invite.qr;
          _expires = invite.expiresAt;
          _stage = _Stage.showQr;
        });
        _tick = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!mounted) return;
          if (_stage == _Stage.showQr && !widget.now().isBefore(_expires!)) {
            setState(() => _stage = _Stage.expired);
          } else if (_stage == _Stage.showQr) {
            setState(() {});
          }
        });
        unawaited(
          invite.result.then<void>((d) => _success(run, d), onError: (Object e) {
            if (_stage != _Stage.expired || run != _run) _fail(run, e);
          }),
        );
      } else {
        final d = await widget.controller.pairWith(widget.qr!, confirm: (code) => _confirm(run, code));
        _success(run, d);
      }
    } catch (e) {
      _fail(run, e);
    }
  }

  void _answerCode(bool ok) {
    final a = _answer;
    if (a == null || a.isCompleted) return;
    setState(() => _stage = ok ? _Stage.saving : _Stage.connecting);
    a.complete(ok);
  }

  Future<void> _another() async {
    await _safeCancel();
    if (_gone) return;
    await _start();
  }

  Future<void> _cancel() async {
    final a = _answer;
    if (a != null && !a.isCompleted) a.complete(false);
    _run++;
    _finished = true;
    if (_host) await _safeCancel();
    if (mounted && !_gone) Navigator.of(context).pop();
  }

  String _remaining() {
    final left = _expires!.difference(widget.now());
    final s = left.isNegative ? 0 : left.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium!.copyWith(color: RemiColors.muted);
    final List<Widget> body;
    final List<Widget> actions;
    switch (_stage) {
      case _Stage.starting:
      case _Stage.connecting:
      case _Stage.saving:
        body = [
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 16),
          Text(
            _stage == _Stage.saving
                ? 'Guardando…'
                : _host
                ? 'Preparando el código…'
                : 'Conectando con la PC…',
            textAlign: TextAlign.center,
            style: t.bodyLarge,
          ),
        ];
        actions = [TextButton(onPressed: _cancel, child: const Text('Cancelar'))];
      case _Stage.showQr:
        body = [
          Text('Abre Remi en el celular, entra en Ajustes y toca "Emparejar con la PC". Escanea este código.', style: t.bodyLarge),
          const SizedBox(height: 14),
          Center(
            child: Semantics(
              image: true,
              label: 'Código QR para emparejar el celular',
              child: Container(
                padding: const EdgeInsets.all(10),
                color: RemiColors.bone,
                // CustomPaint y no QrImageView: este usa LayoutBuilder, que el
                // AlertDialog no puede medir.
                child: CustomPaint(
                  key: const ValueKey('qr-code'),
                  size: const Size.square(220),
                  painter: QrPainter(
                    data: _qr!,
                    version: QrVersions.auto,
                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: RemiColors.ink),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: RemiColors.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(child: Text('Vence en ${_remaining()}', style: muted)),
          const SizedBox(height: 6),
          Text('Solo funciona dentro de tu Wi-Fi de casa y una sola vez.', style: muted),
        ];
        actions = [
          TextButton(onPressed: _another, child: const Text('Generar otro')),
          TextButton(onPressed: _cancel, child: const Text('Cancelar')),
        ];
      case _Stage.code:
        body = [
          Text('Compara este código con el que se ve en el otro dispositivo.', style: t.bodyLarge),
          const SizedBox(height: 14),
          Center(
            child: Semantics(
              label: 'Código de confirmación: ${_code!.split('').join(' ')}',
              excludeSemantics: true,
              child: Text(
                _code!,
                style: t.displayMedium!.copyWith(letterSpacing: 8),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text('Si los números son distintos, toca "No coincide": alguien más podría estar conectándose.', style: muted),
        ];
        actions = [
          TextButton(onPressed: () => _answerCode(false), child: const Text('No coincide')),
          FilledButton(onPressed: () => _answerCode(true), child: const Text('Confirmar')),
        ];
      case _Stage.done:
        body = [
          Text('Emparejado con ${_device!.name}.', style: t.bodyLarge),
          const SizedBox(height: 8),
          Text(
            widget.controller.isHost
                ? 'Ya puedes tocar "Sincronizar ahora" en el celular.'
                : 'Ya puedes tocar "Sincronizar ahora".',
            style: muted,
          ),
        ];
        actions = [FilledButton(onPressed: () => Navigator.of(context).pop(_device), child: const Text('Listo'))];
      case _Stage.expired:
        body = [
          Text('El código QR venció.', style: t.bodyLarge),
          const SizedBox(height: 8),
          Text('Por seguridad dura 2 minutos. Genera uno nuevo.', style: muted),
        ];
        actions = [
          TextButton(onPressed: _cancel, child: const Text('Cerrar')),
          FilledButton(onPressed: _another, child: const Text('Generar otro')),
        ];
      case _Stage.error:
        body = [Text(_error ?? 'No se pudo emparejar.', style: t.bodyLarge.copyWithRed())];
        actions = [
          TextButton(onPressed: _cancel, child: const Text('Cerrar')),
          if (_host) FilledButton(onPressed: _another, child: const Text('Generar otro')),
        ];
    }
    return PopScope(
      canPop: _stage == _Stage.done,
      child: AlertDialog(
        scrollable: true,
        title: Semantics(header: true, child: Text(_host ? 'Emparejar celular' : 'Emparejar con la PC', style: t.headlineSmall)),
        content: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: body)),
        actions: actions,
      ),
    );
  }
}

extension on TextStyle? {
  TextStyle? copyWithRed() => this?.copyWith(color: RemiColors.redText);
}
