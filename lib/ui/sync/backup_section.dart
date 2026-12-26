// Sección "Respaldo": crear un archivo .remibak cifrado y restaurarlo.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';
import 'sync_controller.dart';
import 'sync_io.dart';

String _two(int n) => n.toString().padLeft(2, '0');

/// remi-AAAA-MM-DD.remibak
String backupFileName(DateTime d) => 'remi-${d.year}-${_two(d.month)}-${_two(d.day)}.remibak';

String _messageOf(Object e, String fallback) => e is UserMessageException ? e.message : fallback;

class BackupSection extends StatefulWidget {
  const BackupSection({super.key});

  @override
  State<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends State<BackupSection> {
  String? _note;

  Future<void> _create(RemiController c) async {
    final r = await showDialog<String>(
      context: context,
      builder: (_) => _CreateBackupDialog(controller: c),
    );
    if (!mounted || c.isDisposed || r == null) return;
    setState(() => _note = r);
  }

  Future<void> _restore(RemiController c) async {
    final r = await showDialog<String>(
      context: context,
      builder: (_) => _RestoreDialog(controller: c),
    );
    if (!mounted || c.isDisposed || r == null) return;
    setState(() => _note = r);
  }

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium!.copyWith(color: RemiColors.muted);
    if (c.backup == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GroupHeader('Respaldo'),
          InfoCard(child: Text('El respaldo todavía no está disponible en este dispositivo.', style: t.bodyLarge)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupHeader('Respaldo'),
        Text(
          'Un archivo .remibak con tus recordatorios, personas, pagos, tomas y fotos, cifrado con una contraseña que tú eliges. Guárdalo donde quieras.',
          style: muted,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: () => unawaited(_create(c)),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              icon: const RemiIcon(RemiGlyph.outbox, size: 18, color: RemiColors.onRed),
              label: const Text('Crear respaldo'),
            ),
            OutlinedButton.icon(
              onPressed: () => unawaited(_restore(c)),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              icon: const RemiIcon(RemiGlyph.inbox, size: 18),
              label: const Text('Restaurar'),
            ),
          ],
        ),
        if (_note != null) ...[
          const SizedBox(height: 10),
          Semantics(liveRegion: true, container: true, child: InfoCard(child: Text(_note!, style: t.bodyMedium))),
        ],
      ],
    );
  }
}

/// Barra de progreso con lo que se está haciendo.
class _Progress extends StatelessWidget {
  const _Progress(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Semantics(
      liveRegion: true,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('$label Con fotos puede tardar.', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 6),
          const LinearProgressIndicator(),
        ],
      ),
    ),
  );
}

/// Campo de contraseña: sin sugerencias, autocorrección ni autocompletar.
Widget _passwordField({
  required TextEditingController controller,
  required String label,
  required bool obscure,
  required ValueChanged<String> onChanged,
  String? error,
  bool autofocus = false,
}) => TextField(
  controller: controller,
  obscureText: obscure,
  enableSuggestions: false,
  autocorrect: false,
  autofocus: autofocus,
  autofillHints: null,
  keyboardType: TextInputType.visiblePassword,
  onChanged: onChanged,
  decoration: InputDecoration(labelText: label, errorText: error, errorMaxLines: 3),
);

class _CreateBackupDialog extends StatefulWidget {
  const _CreateBackupDialog({required this.controller});

  final RemiController controller;

  @override
  State<_CreateBackupDialog> createState() => _CreateBackupDialogState();
}

class _CreateBackupDialogState extends State<_CreateBackupDialog> {
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  bool _show = false;
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  String? get _pwError {
    if (_pw.text.isEmpty) return null;
    if (_pw.text.runes.length < kMinBackupPassword) return 'Usa al menos $kMinBackupPassword caracteres.';
    return null;
  }

  String? get _matchError {
    if (_pw2.text.isEmpty || _pw2.text == _pw.text) return null;
    return 'No coincide con la contraseña de arriba.';
  }

  bool get _valid => _pw.text.runes.length >= kMinBackupPassword && _pw.text == _pw2.text;

  Future<void> _go() async {
    final c = widget.controller;
    final backup = c.backup;
    if (backup == null || !_valid || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final bytes = await backup.create(_pw.text);
      // Bloqueado: ni se abre el selector de archivos.
      if (!mounted || c.isDisposed) return;
      final name = backupFileName(c.clock());
      // El selector de archivos abre otra app: sin pausa, Remi se bloquea.
      final saved = await c.unlocked(() => c.files.save(name, bytes));
      if (!mounted || c.isDisposed) return;
      Navigator.of(context).pop(saved ? 'Respaldo guardado. Guarda también la contraseña: sin ella no se puede abrir.' : 'No se guardó el respaldo.');
    } catch (e) {
      if (!mounted || c.isDisposed) return;
      setState(() {
        _working = false;
        _error = _messageOf(e, 'No se pudo crear el respaldo.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // No se cierra a mitad del trabajo (ni tocando afuera ni con Atrás).
    return PopScope(canPop: !_working, child: _dialog(context, t));
  }

  Widget _dialog(BuildContext context, TextTheme t) {
    return AlertDialog(
      scrollable: true,
      title: Text('Crear respaldo', style: t.headlineSmall),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InfoCard(
              color: RemiColors.redDark,
              child: Semantics(
                container: true,
                child: Text(
                  'Si pierdes esta contraseña, no hay forma de recuperar el respaldo: ni Remi ni nadie puede abrirlo. Anótala en un lugar seguro. No es tu PIN.',
                  style: t.bodyMedium,
                ),
              ),
            ),
            const SizedBox(height: 14),
            _passwordField(
              controller: _pw,
              label: 'Contraseña del respaldo (mínimo $kMinBackupPassword caracteres)',
              obscure: !_show,
              error: _pwError,
              autofocus: true,
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 10),
            _passwordField(
              controller: _pw2,
              label: 'Repite la contraseña',
              obscure: !_show,
              error: _matchError,
              onChanged: (_) => setState(() => _error = null),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text('Mostrar la contraseña', style: t.bodyMedium),
              value: _show,
              onChanged: (v) => setState(() => _show = v ?? false),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: t.bodyMedium!.copyWith(color: RemiColors.redText)),
              ),
            ],
            if (_working) const _Progress('Preparando el respaldo…'),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(onPressed: _valid && !_working ? _go : null, child: const Text('Crear y guardar')),
      ],
    );
  }
}

class _RestoreDialog extends StatefulWidget {
  const _RestoreDialog({required this.controller});

  final RemiController controller;

  @override
  State<_RestoreDialog> createState() => _RestoreDialogState();
}

class _RestoreDialogState extends State<_RestoreDialog> {
  final _pw = TextEditingController();
  PickedBackup? _file;
  bool _show = false;
  bool _working = false;
  String? _error;
  RestoreSummary? _done;

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final c = widget.controller;
    try {
      final f = await c.unlocked(c.files.pick);
      if (!mounted || c.isDisposed || f == null) return;
      setState(() {
        if (f.name.toLowerCase().endsWith('.remibak')) {
          _file = f;
          _error = null;
        } else {
          _error = 'Ese archivo no es un respaldo de Remi (.remibak).';
        }
      });
    } catch (_) {
      if (mounted && !c.isDisposed) setState(() => _error = 'No se pudo abrir el archivo.');
    }
  }

  Future<void> _go() async {
    final c = widget.controller;
    final backup = c.backup;
    final f = _file;
    if (backup == null || f == null || _pw.text.isEmpty || _working || c.isDisposed) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final r = await backup.restore(f.bytes, _pw.text);
      if (!mounted || c.isDisposed) return;
      setState(() {
        _working = false;
        _done = r;
      });
    } catch (e) {
      if (!mounted || c.isDisposed) return;
      setState(() {
        _working = false;
        _error = _messageOf(e, 'No se pudo restaurar el respaldo.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final done = _done;
    if (done != null) {
      final same = done.rows - done.applied;
      return AlertDialog(
        scrollable: true,
        title: Text('Respaldo restaurado', style: t.headlineSmall),
        content: SizedBox(
          width: 380,
          child: Text(
            'El respaldo traía ${done.rows} elementos. ${done.applied} se agregaron o actualizaron aquí y $same ya estaban iguales o más nuevos.',
            style: t.bodyLarge,
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop('Respaldo restaurado: ${done.applied} de ${done.rows} elementos agregados o actualizados.'),
            child: const Text('Listo'),
          ),
        ],
      );
    }
    return PopScope(canPop: !_working, child: _form(context, t));
  }

  Widget _form(BuildContext context, TextTheme t) {
    final muted = t.bodyMedium!.copyWith(color: RemiColors.muted);
    return AlertDialog(
      scrollable: true,
      title: Text('Restaurar respaldo', style: t.headlineSmall),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Se une con lo que ya tienes: no borra nada y lo más nuevo de este dispositivo se queda como está.',
              style: t.bodyLarge,
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _working ? null : () => unawaited(_pick()),
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                icon: const RemiIcon(RemiGlyph.doc, size: 18),
                label: Text(_file == null ? 'Elegir archivo .remibak' : 'Elegir otro archivo'),
              ),
            ),
            if (_file != null) ...[
              const SizedBox(height: 6),
              Text('Archivo: ${_file!.name}', style: muted),
            ],
            const SizedBox(height: 12),
            _passwordField(
              controller: _pw,
              label: 'Contraseña del respaldo',
              obscure: !_show,
              onChanged: (_) => setState(() => _error = null),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text('Mostrar la contraseña', style: t.bodyMedium),
              value: _show,
              onChanged: (v) => setState(() => _show = v ?? false),
            ),
            if (_error != null)
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: t.bodyMedium!.copyWith(color: RemiColors.redText)),
              ),
            if (_working) const _Progress('Restaurando el respaldo…'),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _file != null && _pw.text.isNotEmpty && !_working ? _go : null,
          child: const Text('Restaurar'),
        ),
      ],
    );
  }
}
