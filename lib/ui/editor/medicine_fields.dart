// Campos de medicina del editor: cuándo se toma (una vez, horarios fijos o cada
// N horas), unidades por toma, stock (opcional) y días de aviso para comprar.
import 'package:material_ui/material_ui.dart';

import '../../domain/doses.dart';
import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../medicine/medicine_section.dart' show minuteText;

enum DoseMode {
  once('Una vez al día'),
  fixed('Horarios fijos'),
  every('Cada N horas');

  const DoseMode(this.label);

  final String label;
}

/// Elegir el modo y, según él, los horarios.
class DoseScheduleFields extends StatelessWidget {
  const DoseScheduleFields({
    super.key,
    required this.mode,
    required this.times,
    required this.everyHours,
    required this.onMode,
    required this.onAddTime,
    required this.onRemoveTime,
    required this.onEvery,
    required this.onFirstTime,
  });

  final DoseMode mode;
  final List<int> times;
  final int everyHours;
  final ValueChanged<DoseMode> onMode;
  final VoidCallback onAddTime;
  final ValueChanged<int> onRemoveTime;
  final ValueChanged<int> onEvery;

  /// Elegir la primera toma de "cada N horas".
  final VoidCallback onFirstTime;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget choice(String label, bool selected, VoidCallback onTap) => ChoiceChip(
      label: Text(label),
      selected: selected,
      labelStyle: t.labelLarge!.copyWith(color: selected ? RemiColors.onRed : RemiColors.bone),
      onSelected: (_) => onTap(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final m in DoseMode.values) choice(m.label, m == mode, () => onMode(m))],
        ),
        if (mode == DoseMode.every) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final h in const [4, 6, 8, 12]) choice('Cada $h h', h == everyHours, () => onEvery(h)),
              ActionChip(
                avatar: const RemiIcon(RemiGlyph.clock, size: 16, color: RemiColors.muted),
                label: Text('Primera toma: ${times.isEmpty ? '08:00' : minuteText(_first(times))}'),
                onPressed: onFirstTime,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Tomas: ${times.map(minuteText).join(' · ')}',
            style: t.bodyMedium!.copyWith(color: RemiColors.muted),
          ),
        ],
        if (mode == DoseMode.fixed) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in times)
                InputChip(
                  label: Text(minuteText(m)),
                  deleteButtonTooltipMessage: 'Quitar ${minuteText(m)}',
                  onDeleted: times.length > 1 ? () => onRemoveTime(m) : null,
                ),
              ActionChip(
                avatar: const RemiIcon(RemiGlyph.plus, size: 16, color: RemiColors.muted),
                label: const Text('Agregar hora'),
                onPressed: onAddTime,
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// Con "cada N horas" la primera del día es la que se eligió si es la menor.
  static int _first(List<int> times) => normalizeDoseTimes(times).first;
}

/// Número con botones de menos y más (48 dp).
class StepperField extends StatelessWidget {
  const StepperField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 999,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(child: Text(label, style: t.bodyLarge)),
        IconButton(
          tooltip: 'Menos: $label',
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: Text('−', style: t.headlineSmall),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 36),
          child: Semantics(
            label: '$label: $value',
            excludeSemantics: true,
            child: Text('$value', textAlign: TextAlign.center, style: t.titleMedium),
          ),
        ),
        IconButton(
          tooltip: 'Más: $label',
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const RemiIcon(RemiGlyph.plus, size: 18),
        ),
      ],
    );
  }
}
