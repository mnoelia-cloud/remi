// Sección "Sincronización" de Ajustes (celular) y del cuadro de la PC.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../format.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';
import 'pairing_dialog.dart';
import 'sync_controller.dart';
import 'sync_io.dart';

String _plural(int n, String one, String many) => n == 1 ? '1 $one' : '$n $many';

/// "Sincronizado: 3 cambios enviados, 5 recibidos".
String syncOutcomeText(SyncOutcome o) =>
    'Sincronizado: ${_plural(o.sent, 'cambio enviado', 'cambios enviados')}, ${o.received} recibidos';

/// Null si no quedó ninguna foto sin viajar.
String? pendingPhotosText(int n) => switch (n) {
  <= 0 => null,
  1 => 'Queda 1 foto: vuelve a sincronizar',
  _ => 'Quedan $n fotos: vuelve a sincronizar',
};

class SyncSection extends StatefulWidget {
  const SyncSection({super.key});

  @override
  State<SyncSection> createState() => _SyncSectionState();
}

class _SyncSectionState extends State<SyncSection> {
  String? _note;
  bool _scanning = false;

  Future<void> _pairHost(RemiController c, SyncController s) async {
    setState(() => _note = null);
    final d = await showDialog<SyncDevice>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PairingDialog(controller: s, now: c.clock, isGone: () => c.isDisposed),
    );
    if (mounted && !c.isDisposed && d != null) setState(() => _note = 'Emparejado con ${d.name}.');
  }

  Future<void> _pairClient(RemiController c, SyncController s) async {
    if (_scanning) return;
    setState(() {
      _note = null;
      _scanning = true;
    });
    QrScanResult r;
    try {
      r = await c.scanner(context);
    } catch (_) {
      r = const QrScanResult(QrScanStatus.unavailable);
    }
    if (!mounted || c.isDisposed) return;
    setState(() => _scanning = false);
    switch (r.status) {
      case QrScanStatus.cancelled:
        return;
      case QrScanStatus.permissionDenied:
        setState(
          () => _note =
              'Remi necesita la cámara para leer el código QR. Permítela en Ajustes del teléfono, en Aplicaciones, Remi, Permisos, y vuelve a intentar.',
        );
        return;
      case QrScanStatus.unavailable:
        setState(() => _note = 'No se pudo usar la cámara de este dispositivo.');
        return;
      case QrScanStatus.scanned:
        break;
    }
    final d = await showDialog<SyncDevice>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PairingDialog(controller: s, now: c.clock, qr: r.value, isGone: () => c.isDisposed),
    );
    if (mounted && !c.isDisposed && d != null) setState(() => _note = 'Emparejado con ${d.name}.');
  }

  Future<void> _unpair(RemiController c, SyncController s, SyncDevice d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('Desemparejar', style: Theme.of(ctx).textTheme.headlineSmall),
        content: Text(
          '¿Quieres desemparejar "${d.name}"? Este dispositivo dejará de sincronizar con él.\n\n'
          'Importante: desempareja también en el otro dispositivo. Si no, queda guardada la clave de este.',
          style: Theme.of(ctx).textTheme.bodyLarge,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Desemparejar')),
        ],
      ),
    );
    if (ok != true || !mounted || c.isDisposed) return;
    try {
      await s.unpair(d.id);
      if (mounted && !c.isDisposed) setState(() => _note = 'Desemparejado. Recuerda hacer lo mismo en el otro dispositivo.');
    } catch (e) {
      if (mounted && !c.isDisposed) setState(() => _note = e is UserMessageException ? e.message : 'No se pudo desemparejar.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final s = c.sync;
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium!.copyWith(color: RemiColors.muted);
    if (s == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GroupHeader('Sincronización'),
          InfoCard(child: Text('La sincronización todavía no está disponible en este dispositivo.', style: t.bodyLarge)),
        ],
      );
    }
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final st = s.state;
        final status = st.syncing
            ? 'Sincronizando…'
            : st.pairing
            ? 'Emparejando…'
            : s.isHost
            ? (st.listening ? 'Listo para recibir del celular' : 'No recibe: "Aceptar sincronización" está apagado')
            : 'Se sincroniza cuando tú lo pides';
        final busy = st.syncing || st.pairing;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const GroupHeader('Sincronización'),
            Semantics(
              liveRegion: true,
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(status, style: t.bodyLarge),
                  if (st.lastResult != null && st.lastError == null) ...[
                    const SizedBox(height: 4),
                    Text(syncOutcomeText(st.lastResult!), style: muted),
                    if (pendingPhotosText(st.lastResult!.pendingPhotos) case final pending?)
                      Text(pending, style: t.bodyMedium!.copyWith(color: RemiColors.bone)),
                  ],
                  if (st.lastError != null) ...[
                    const SizedBox(height: 4),
                    Text(st.lastError!, style: t.bodyMedium!.copyWith(color: RemiColors.redText)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Solo el celular inicia: la PC nunca puede conectarse al celular,
            // que no escucha conexiones.
            if (!s.isHost)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: busy || st.devices.isEmpty ? null : () => unawaited(s.syncNow()),
                  style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                  icon: const RemiIcon(RemiGlyph.repeat, size: 18, color: RemiColors.onRed),
                  label: const Text('Sincronizar ahora'),
                ),
              )
            else if (st.devices.isNotEmpty)
              Text('Para sincronizar, toca "Sincronizar ahora" en el celular.', style: t.bodyLarge),
            if (st.devices.isEmpty) ...[
              const SizedBox(height: 6),
              Text('Primero empareja un dispositivo.', style: muted),
            ],
            if (s.isHost)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Aceptar sincronización', style: t.bodyLarge),
                subtitle: Text(
                  'Deja Remi abierto y desbloqueado para recibir los cambios del celular, solo en tu Wi-Fi.',
                  style: muted,
                ),
                value: st.listening,
                onChanged: (v) => unawaited(s.setListening(v)),
              ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: st.syncing || _scanning ? null : () => unawaited(s.isHost ? _pairHost(c, s) : _pairClient(c, s)),
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                icon: const RemiIcon(RemiGlyph.wifi, size: 18),
                label: Text(s.isHost ? 'Emparejar celular' : 'Emparejar con la PC'),
              ),
            ),
            if (_note != null) ...[
              const SizedBox(height: 10),
              Semantics(liveRegion: true, container: true, child: InfoCard(child: Text(_note!, style: t.bodyMedium))),
            ],
            if (st.devices.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Dispositivos emparejados', style: t.labelMedium!.copyWith(color: RemiColors.muted)),
              for (final d in st.devices) _DeviceTile(device: d, now: c.clock(), onUnpair: () => unawaited(_unpair(c, s, d))),
            ],
          ],
        );
      },
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device, required this.now, required this.onUnpair});

  final SyncDevice device;
  final DateTime now;
  final VoidCallback onUnpair;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final last = device.lastSync;
    final when = last == null ? 'Todavía no se sincronizó' : 'Última sincronización: ${dayMonth(last, now: now)}, ${hm(last)}';
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(device.name, style: t.bodyLarge),
                  Text('${device.platform} · $when', style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Desemparejar ${device.name}',
              excludeSemantics: true,
              onTap: onUnpair,
              child: TextButton(
                onPressed: onUnpair,
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Desemparejar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
