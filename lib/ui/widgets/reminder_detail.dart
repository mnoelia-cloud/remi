// Detalle de un recordatorio: portada según el tipo, título, monto, datos y
// acciones (hecho, posponer, editar, borrar). Panel derecho en la PC y página
// propia en el celular.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/glyphs.dart';
import '../art/scenes.dart';
import '../format.dart';
import '../remi_controller.dart';
import '../views.dart';
import 'common.dart';

class ReminderDetailView extends StatelessWidget {
  const ReminderDetailView({
    super.key,
    required this.reminder,
    this.coverHeight = 116,
    this.onLeave,
  });

  final Reminder reminder;
  final double coverHeight;

  /// Se llama antes de marcar hecho, volver a pendiente o borrar (el celular
  /// cierra la página del detalle).
  final VoidCallback? onLeave;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final now = c.clock();
    final r = reminder;
    final done = r.status == ReminderStatus.hecho;
    final late = isOverdue(r, now);
    final amount = displayAmount(r);
    final repeat = describeRepeat(r.repeat, r.due);

    final facts = <(String, String, bool)>[
      (late ? 'Venció' : 'Vence', dueLine(r, now), late),
      if (done) ('Estado', 'Hecho', false),
      if (repeat != null) ('Repite', repeat, false),
      ('Avisos', describeAlerts(r), false),
      ('Lista', r.listName, false),
      if (r.notes.trim().isNotEmpty) ('Notas', r.notes.trim(), false),
    ];

    void run(Future<void> Function(RemiController, ScaffoldMessengerState, Reminder, {bool wide}) action) {
      final m = ScaffoldMessenger.of(context);
      final wide = isWideLayout(context);
      onLeave?.call();
      action(c, m, r, wide: wide);
    }

    final buttons = <Widget>[
      if (!done) ...[
        FilledButton(onPressed: () => run(completeReminder), child: Text(primaryActionLabel(r.type))),
        OutlinedButton(onPressed: () => postponeReminder(context, r), child: const Text('Posponer')),
      ] else
        FilledButton(onPressed: () => run(reopenReminder), child: const Text('Volver a pendiente')),
      OutlinedButton(onPressed: () => openEditor(context, existing: r), child: const Text('Editar')),
      OutlinedButton(
        onPressed: () => run(deleteReminder),
        style: OutlinedButton.styleFrom(foregroundColor: RemiColors.redText),
        child: const Text('Borrar'),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: coverHeight,
          child: Container(
            foregroundDecoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: RemiColors.line)),
            ),
            child: SceneArt(sceneForType(r.type)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  RemiIcon(glyphForType(r.type), size: 16, color: RemiColors.muted),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      r.type.label,
                      style: t.labelMedium!.copyWith(color: RemiColors.muted, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Semantics(header: true, child: Text(r.title, style: t.headlineMedium)),
              if (amount != null) ...[
                const SizedBox(height: 8),
                Text(formatMoney(amount, currency: r.currency), style: t.displayMedium),
                if (r.type.isDebt)
                  Text(
                    r.type == ReminderType.meDeben ? 'te debe' : 'debes',
                    style: t.bodyMedium!.copyWith(color: RemiColors.muted),
                  ),
              ],
              const SizedBox(height: 14),
              Table(
                columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
                defaultVerticalAlignment: TableCellVerticalAlignment.top,
                children: [
                  for (final (label, value, red) in facts)
                    TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 12, bottom: 6),
                          child: Text(label, style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            value,
                            style: t.bodyMedium!.copyWith(
                              color: red ? RemiColors.redText : RemiColors.bone,
                              fontWeight: red ? FontWeight.w700 : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, box) {
                  final half = (box.maxWidth - 8) / 2;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final b in buttons) SizedBox(width: half, child: b)],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
