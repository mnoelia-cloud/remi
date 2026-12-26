// Calendario del mes (fase 5): una marca por tipo en cada día, y la lista del
// día elegido. Las repeticiones futuras son de solo lectura (abren el
// recordatorio original). Sirve para el celular y para la PC.
import 'package:material_ui/material_ui.dart';

import '../../domain/calendar.dart';
import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../format.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';
import '../widgets/reminder_row.dart';
import 'type_mark.dart';

/// Marcas que entran en un día; las demás se resumen con "+".
const int _maxMarks = 4;

class CalendarMonth extends StatefulWidget {
  const CalendarMonth({
    super.key,
    required this.onOpen,
    required this.onToggleDone,
    required this.onNewOn,
    this.selectedId,
  });

  final void Function(Reminder original) onOpen;
  final void Function(Reminder r) onToggleDone;

  /// "Anotar en este día".
  final void Function(DateTime day) onNewOn;
  final String? selectedId;

  @override
  State<CalendarMonth> createState() => _CalendarMonthState();
}

class _CalendarMonthState extends State<CalendarMonth> {
  /// Null = sigue a "hoy" (al pasar la medianoche no queda en el día viejo).
  DateTime? _month;
  DateTime? _selected;

  void _move(int months, DateTime today) {
    final current = _month ?? DateTime(today.year, today.month);
    final next = DateTime(current.year, current.month + months);
    setState(() {
      _month = next;
      _selected = next.year == today.year && next.month == today.month ? null : next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final now = c.clock();
    final today = startOfDay(now);
    final month = _month ?? DateTime(today.year, today.month);
    final selected = _selected ?? today;
    final last = DateTime(month.year, month.month + 1, 0);
    final days = occurrencesInRange(c.all, month, last, now: now);
    final items = occurrencesInRange(c.all, selected, selected, now: now)[selected] ?? const <Reminder>[];
    final title = '${capitalize(monthName(month.month))} ${month.year}';
    final blanks = month.weekday - 1;
    final cells = <DateTime?>[
      for (var i = 0; i < blanks; i++) null,
      for (var d = 1; d <= last.day; d++) DateTime(month.year, month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    // El alto crece con el texto; nunca baja de 52 (objetivo táctil).
    final height = (MediaQuery.textScalerOf(context).scale(15) * 1.5 + 30).clamp(52.0, 90.0);
    final muted = t.bodyMedium!.copyWith(color: RemiColors.muted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Mes anterior',
              onPressed: () => _move(-1, today),
              icon: const RemiIcon(RemiGlyph.back),
            ),
            Expanded(
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Text(title, textAlign: TextAlign.center, style: t.headlineSmall),
              ),
            ),
            IconButton(
              tooltip: 'Mes siguiente',
              onPressed: () => _move(1, today),
              icon: const RotatedBox(quarterTurns: 2, child: RemiIcon(RemiGlyph.back)),
            ),
            TextButton(
              onPressed: () => setState(() {
                _month = null;
                _selected = null;
              }),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text('Hoy'),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final d in const ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'])
                Expanded(
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(d, style: muted)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        for (var week = 0; week < cells.length; week += 7)
          Row(
            children: [
              for (final day in cells.sublist(week, week + 7))
                Expanded(
                  child: day == null
                      ? SizedBox(height: height)
                      : _DayCell(
                          day: day,
                          height: height,
                          items: days[day] ?? const [],
                          today: day == today,
                          selected: day == selected,
                          late: day.isBefore(today) && (days[day]?.isNotEmpty ?? false),
                          onTap: () => setState(() {
                            _month = DateTime(day.year, day.month);
                            _selected = day;
                          }),
                        ),
                ),
            ],
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final type in ReminderType.values)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TypeMark(type, size: 10),
                  const SizedBox(width: 5),
                  Text(type.label, style: muted),
                ],
              ),
          ],
        ),
        GroupHeader(capitalize(longDate(selected, now: now)), count: items.length),
        if (items.isEmpty) const EmptyNote('Nada para este día.'),
        for (final r in items) _item(c, r, now),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => widget.onNewOn(selected),
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            icon: const RemiIcon(RemiGlyph.plus, size: 18),
            label: const Text('Anotar en este día'),
          ),
        ),
      ],
    );
  }

  Widget _item(RemiController c, Reminder r, DateTime now) {
    final original = c.find(r.id);
    if (original != null && original.due == r.due) {
      return ReminderRow(
        key: ValueKey('cal-${r.id}'),
        reminder: original,
        now: now,
        selected: r.id == widget.selectedId,
        onToggleDone: () => widget.onToggleDone(original),
        onTap: () => widget.onOpen(original),
      );
    }
    return _RepeatRow(
      key: ValueKey('cal-rep-${r.id}'),
      reminder: r,
      onTap: original == null ? null : () => widget.onOpen(original),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.height,
    required this.items,
    required this.today,
    required this.selected,
    required this.late,
    required this.onTap,
  });

  final DateTime day;
  final double height;
  final List<Reminder> items;
  final bool today;
  final bool selected;

  /// Día pasado con algo sin hacer.
  final bool late;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final types = [
      for (final type in ReminderType.values)
        if (items.any((r) => r.type == type)) type,
    ];
    final label = [
      longDate(day),
      if (today) 'hoy',
      items.isEmpty ? 'sin recordatorios' : (items.length == 1 ? '1 recordatorio' : '${items.length} recordatorios'),
      if (types.isNotEmpty) types.map((x) => x.label).join(', '),
      if (late) 'vencido',
    ].join(', ');
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: Material(
          color: selected ? RemiColors.panel2 : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: today ? RemiColors.bone : (selected ? RemiColors.selectedLine : Colors.transparent),
              width: today ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: height - 2,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${day.day}',
                      style: t.bodyLarge!.copyWith(
                        fontWeight: today ? FontWeight.w700 : FontWeight.w500,
                        color: late ? RemiColors.redText : RemiColors.bone,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    height: 10,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final type in types.take(_maxMarks))
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 1),
                              child: TypeMark(type),
                            ),
                          if (types.length > _maxMarks)
                            Text('+', style: t.labelSmall!.copyWith(height: 1, color: RemiColors.muted)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Una repetición futura: se ve, pero no se marca ni se cambia desde acá.
class _RepeatRow extends StatelessWidget {
  const _RepeatRow({super.key, required this.reminder, this.onTap});

  final Reminder reminder;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final r = reminder;
    final t = Theme.of(context).textTheme;
    final detail = r.allDay ? 'Repetición futura' : 'Repetición futura · ${hm(r.due)}';
    return Semantics(
      container: true,
      button: onTap != null,
      label: '${r.title}. ${r.type.label}. $detail. Solo lectura',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(width: 48, child: Center(child: TypeMark(r.type, size: 10))),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.title, style: t.titleMedium!.copyWith(color: RemiColors.muted)),
                      Text(detail, style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
