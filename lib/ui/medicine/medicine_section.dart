// Parte de medicinas del detalle: aviso de compra, horarios, stock e historial
// (tomadas, salteadas, sin anotar y cargas).
import 'package:material_ui/material_ui.dart';

import '../../domain/doses.dart';
import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/glyphs.dart';
import '../format.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';
import 'dose_actions.dart';

/// "08:00".
String minuteText(int minute) => hm(DateTime(2000, 1, 1, minute ~/ 60, minute % 60));

String unitsText(int n) => n == 1 ? '1 unidad' : '$n unidades';

/// "Quedan 6 (para 2 días)".
String stockText(Reminder r, Iterable<DoseEntry> doses) {
  final left = stockRemaining(r.id, doses) ?? 0;
  final days = daysOfStockLeft(r, doses);
  final base = left == 1 ? 'Queda 1' : 'Quedan $left';
  if (days == null) return base;
  return '$base (para ${days == 1 ? '1 día' : '$days días'})';
}

/// Cuántas filas del historial se muestran antes de "Ver más".
const int _historyPage = 8;

class MedicineSection extends StatefulWidget {
  const MedicineSection({super.key, required this.reminder});

  final Reminder reminder;

  @override
  State<MedicineSection> createState() => _MedicineSectionState();
}

class _Row {
  const _Row(this.at, this.title, {this.entry, this.slot});

  final DateTime at;
  final String title;
  final DoseEntry? entry;

  /// Toma sin anotar.
  final DateTime? slot;
}

class _MedicineSectionState extends State<MedicineSection> {
  int _shown = _historyPage;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    if (!c.hasMedicines) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium!.copyWith(color: RemiColors.muted);
    final now = c.clock();
    final r = widget.reminder;
    final doses = c.dosesFor(r.id);
    final left = stockRemaining(r.id, doses);
    final restock = needsRestock(r, doses);

    final rows = <_Row>[
      for (final d in doses)
        _Row(
          d.at,
          switch (d.kind) {
            DoseKind.tomada => 'Tomada',
            DoseKind.salteada => 'Salteada',
            DoseKind.carga => 'Carga de ${unitsText(d.units)}',
            DoseKind.ajuste => 'Corrección: ${d.units > 0 ? '+' : ''}${d.units}',
          },
          entry: d,
        ),
      for (final slot in unloggedDoseSlots(r, doses, now)) _Row(slot, 'Sin anotar', slot: slot),
    ]..sort((a, b) => b.at.compareTo(a.at));

    bool recent(DoseEntry d) {
      final at = d.updatedAt;
      return at != null && now.difference(at).abs() <= const Duration(hours: 24);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (restock) ...[
          const SizedBox(height: 12),
          Semantics(
            container: true,
            child: InfoCard(
              color: RemiColors.redDark,
              child: Row(
                children: [
                  const RemiIcon(RemiGlyph.urgent, size: 18, color: RemiColors.redText),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Hay que comprar. ${stockText(r, doses)}.', style: t.bodyLarge)),
                ],
              ),
            ),
          ),
        ],
        const GroupHeader('Tomas y stock'),
        Text(
          r.doseTimes.isEmpty
              ? 'Una toma a las ${hm(r.seriesDue)} · ${unitsText(r.doseUnits)}'
              : '${r.doseTimes.map(minuteText).join(' · ')} · ${unitsText(r.doseUnits)} por toma',
          style: t.bodyLarge,
        ),
        const SizedBox(height: 4),
        Text(left == null ? 'No llevas la cuenta del stock.' : stockText(r, doses), style: muted),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => changeStock(context, r),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text('Cargar stock'),
            ),
            if (left != null)
              OutlinedButton(
                onPressed: () => changeStock(context, r, correct: true, current: left),
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Corregir cantidad'),
              ),
          ],
        ),
        const GroupHeader('Historial'),
        if (rows.isEmpty) Text('Todavía no hay tomas anotadas.', style: muted),
        for (final row in rows.take(_shown)) _historyRow(context, c, r, row, now, recent),
        if (rows.length > _shown)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _shown += 20),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text('Ver más'),
            ),
          ),
      ],
    );
  }

  Widget _historyRow(
    BuildContext context,
    RemiController c,
    Reminder r,
    _Row row,
    DateTime now,
    bool Function(DoseEntry) recent,
  ) {
    final t = Theme.of(context).textTheme;
    final when = whenText(row.at, now);
    final entry = row.entry;
    final slot = row.slot;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(row.title, style: t.bodyLarge!.copyWith(color: slot == null ? RemiColors.bone : RemiColors.muted)),
        Text(when, style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
      ],
    );
    void record({required bool skip}) => recordDose(
      c,
      ScaffoldMessenger.of(context),
      r,
      at: slot,
      skip: skip,
      wide: isWideLayout(context),
    );
    Widget action(String label, String semantic, VoidCallback onTap) => Semantics(
      container: true,
      button: true,
      label: semantic,
      excludeSemantics: true,
      onTap: onTap,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        child: Text(label),
      ),
    );
    final actions = <Widget>[
      if (slot != null) ...[
        action('La tomé', 'La tomé, $when', () => record(skip: false)),
        action('Salteada', 'Marcar salteada, $when', () => record(skip: true)),
      ] else if (entry != null && recent(entry))
        action('Deshacer', 'Deshacer ${row.title.toLowerCase()}, $when', () {
          final m = ScaffoldMessenger.of(context);
          remiGuard(c, m, c.undoDose(entry.id), wide: isWideLayout(context));
        }),
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        // Si no entran al lado, los botones bajan al renglón siguiente.
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            text,
            if (actions.isNotEmpty) Wrap(children: actions),
          ],
        ),
      ),
    );
  }
}
