// Elegir la persona de una deuda: la lista propia, "Nueva persona" y, si se
// escribió un nombre que todavía no existe, ofrecer crearlo.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../remi_controller.dart';
import 'people_screen.dart';

class PersonPicker extends StatefulWidget {
  const PersonPicker({
    super.key,
    required this.controller,
    required this.selectedId,
    required this.onChanged,
    this.suggestedName,
  });

  final RemiController controller;
  final String? selectedId;
  final ValueChanged<String?> onChanged;

  /// Nombre escrito (escritura rápida) que todavía no está en la lista.
  final String? suggestedName;

  @override
  State<PersonPicker> createState() => _PersonPickerState();
}

class _PersonPickerState extends State<PersonPicker> {
  /// Personas creadas aquí que todavía no llegaron por el repositorio.
  final List<Person> _newPeople = [];

  Future<void> _newPerson([String name = '']) async {
    final p = await showPersonEditor(context, widget.controller, initialName: name);
    if (p == null || !mounted || widget.controller.isDisposed) return;
    setState(() => _newPeople.add(p));
    widget.onChanged(p.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final people = [
          ...widget.controller.people,
          for (final p in _newPeople)
            if (!widget.controller.people.any((x) => x.id == p.id)) p,
        ];
        final suggested = widget.suggestedName?.trim();
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in people)
              ChoiceChip(
                label: Text(p.name),
                avatar: RemiIcon(
                  RemiGlyph.person,
                  size: 16,
                  color: p.id == widget.selectedId ? RemiColors.onRed : RemiColors.muted,
                ),
                selected: p.id == widget.selectedId,
                labelStyle: t.labelLarge!.copyWith(
                  color: p.id == widget.selectedId ? RemiColors.onRed : RemiColors.bone,
                ),
                onSelected: (on) => widget.onChanged(on ? p.id : null),
              ),
            if (suggested != null && suggested.isNotEmpty && widget.selectedId == null)
              ActionChip(
                avatar: const RemiIcon(RemiGlyph.plus, size: 16, color: RemiColors.redText),
                label: Text('Crear «$suggested»'),
                onPressed: () => _newPerson(suggested),
              ),
            ActionChip(
              avatar: const RemiIcon(RemiGlyph.plus, size: 16, color: RemiColors.muted),
              label: const Text('Nueva persona'),
              onPressed: _newPerson,
            ),
          ],
        );
      },
    );
  }
}
