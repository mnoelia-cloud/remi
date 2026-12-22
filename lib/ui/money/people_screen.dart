// Personas: la lista propia de Remi (nombre, teléfono y notas). Remi no lee
// los contactos del teléfono. En el celular se abre desde Ajustes; en la PC,
// desde la barra lateral o el menú.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/glyphs.dart';
import '../art/scenes.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';

/// Abre la pantalla de Personas: cuadro en la PC, página en el celular.
Future<void> openPeople(BuildContext context) {
  final c = RemiScope.read(context);
  if (isWideLayout(context)) {
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
          child: RemiScope(controller: c, child: const PeopleScreen(inDialog: true)),
        ),
      ),
    );
  }
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => RemiScope(controller: c, child: const PeopleScreen())),
  );
}

class PeopleScreen extends StatelessWidget {
  const PeopleScreen({super.key, this.inDialog = false});

  /// En la PC va dentro de un cuadro (sin portada).
  final bool inDialog;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final people = c.people;
    final debts = <String, int>{};
    for (final r in c.all) {
      final id = r.personId;
      if (id != null && r.isActive && r.type.isDebt) debts[id] = (debts[id] ?? 0) + 1;
    }

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SectionTitle('Personas', style: inDialog ? t.headlineSmall : t.headlineLarge!.copyWith(fontSize: 34)),
            ),
            if (inDialog)
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.of(context).pop(),
                icon: const RemiIcon(RemiGlyph.close),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Tu lista propia: Remi no lee los contactos del teléfono.',
          style: t.bodyMedium!.copyWith(color: RemiColors.muted),
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () => showPersonEditor(context, c),
            icon: const RemiIcon(RemiGlyph.plus, size: 18, color: RemiColors.onRed),
            label: const Text('Nueva persona'),
          ),
        ),
        const SizedBox(height: 8),
        if (people.isEmpty)
          const EmptyNote('Todavía no hay personas. Agrégalas aquí o al anotar una deuda.')
        else
          for (final p in people)
            _PersonTile(person: p, debts: debts[p.id] ?? 0, onTap: () => showPersonEditor(context, c, existing: p)),
      ],
    );

    if (inDialog) {
      return Material(
        color: RemiColors.panel,
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 20), child: body),
      );
    }
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: RemiColors.panelLow,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Stack(
            children: [
              CoverHeader(scene: RemiScene.alley, height: 150 + top, badgeLeft: 16),
              Positioned(
                top: top + 6,
                left: 8,
                child: OverlayIconButton(
                  tooltip: 'Volver',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const RemiIcon(RemiGlyph.back),
                ),
              ),
            ],
          ),
          Padding(padding: const EdgeInsets.fromLTRB(16, 40, 16, 0), child: body),
        ],
      ),
    );
  }
}

class _PersonTile extends StatelessWidget {
  const _PersonTile({required this.person, required this.debts, required this.onTap});

  final Person person;
  final int debts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final details = [
      if (person.phone.trim().isNotEmpty) person.phone.trim(),
      if (debts > 0) debts == 1 ? '1 deuda activa' : '$debts deudas activas',
    ].join(' · ');
    return Semantics(
      container: true,
      button: true,
      label: '${person.name}${details.isEmpty ? '' : '. $details'}. Editar',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(
              children: [
                const RemiIcon(RemiGlyph.person, size: 20, color: RemiColors.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(person.name, style: t.titleMedium),
                      if (details.isNotEmpty)
                        Text(details, style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
                    ],
                  ),
                ),
                const RemiIcon(RemiGlyph.edit, size: 18, color: RemiColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Crea o edita una persona. Devuelve la guardada, o null si se cancela o se
/// borra.
Future<Person?> showPersonEditor(
  BuildContext context,
  RemiController c, {
  Person? existing,
  String initialName = '',
}) {
  return showDialog<Person>(
    context: context,
    builder: (_) => _PersonDialog(controller: c, existing: existing, initialName: initialName),
  );
}

class _PersonDialog extends StatefulWidget {
  const _PersonDialog({required this.controller, this.existing, this.initialName = ''});

  final RemiController controller;
  final Person? existing;
  final String initialName;

  @override
  State<_PersonDialog> createState() => _PersonDialogState();
}

class _PersonDialogState extends State<_PersonDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? widget.initialName);
  late final _phone = TextEditingController(text: widget.existing?.phone ?? '');
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');
  String? _nameError;
  String? _saveError;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Escribe el nombre');
      return;
    }
    setState(() {
      _busy = true;
      _nameError = null;
      _saveError = null;
    });
    try {
      final e = widget.existing;
      final person = e == null
          ? Person(id: newReminderId(), name: name, phone: _phone.text.trim(), notes: _notes.text.trim())
          : e.copyWith(name: name, phone: _phone.text.trim(), notes: _notes.text.trim());
      final saved = await widget.controller.savePerson(person);
      if (mounted && !widget.controller.isDisposed) Navigator.of(context).pop(saved);
    } catch (_) {
      if (mounted && !widget.controller.isDisposed) {
        setState(() {
          _busy = false;
          _saveError = 'No se pudo guardar. Intenta de nuevo.';
        });
      }
    }
  }

  Future<void> _delete() async {
    final p = widget.existing!;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Borrar a ${p.name}?'),
        content: const Text('Sus deudas quedan sin persona. No se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Borrar')),
        ],
      ),
    );
    final c = widget.controller;
    if (sure != true || !mounted || c.isDisposed) return;
    final m = ScaffoldMessenger.maybeOf(context);
    try {
      await c.deletePerson(p.id);
      if (!mounted || c.isDisposed) return;
      Navigator.of(context).pop();
      if (m != null && !remiGone(c, m)) showRemiSnack(m, '${p.name} se borró', wide: isWideLayout(context));
    } catch (_) {
      if (mounted && !c.isDisposed) setState(() => _saveError = 'No se pudo borrar. Intenta de nuevo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final editing = widget.existing != null;
    return AlertDialog(
      title: Text(editing ? 'Editar persona' : 'Nueva persona', style: t.headlineSmall),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_saveError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(_saveError!, style: t.bodyMedium!.copyWith(color: RemiColors.redText)),
                ),
              TextField(
                controller: _name,
                autofocus: !editing,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: 'Nombre', errorText: _nameError),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Teléfono (opcional)',
                  hintText: '11 2345 6789',
                  helperText: 'Para abrir WhatsApp con el mensaje.',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notes,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Notas (opcional)'),
              ),
              if (editing) ...[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _delete,
                    icon: const RemiIcon(RemiGlyph.trash, size: 18, color: RemiColors.redText),
                    label: const Text('Borrar persona', style: TextStyle(color: RemiColors.redText)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Guardar')),
      ],
    );
  }
}

/// Todas las deudas activas con [personId] (en cualquier moneda y sentido).
List<Reminder> debtsWith(List<Reminder> all, String? personId) =>
    [for (final r in all) if (r.isActive && r.type.isDebt && r.personId == personId) r];
