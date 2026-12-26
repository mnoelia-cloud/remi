// Detalle de un recordatorio: portada según el tipo, título, monto, datos y
// acciones (hecho, posponer, editar, borrar). Panel en la PC (`.det` de la
// maqueta) y página propia en el celular.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/glyphs.dart';
import '../art/scenes.dart';
import '../documents/document_photos.dart';
import '../format.dart';
import '../medicine/dose_actions.dart';
import '../medicine/medicine_section.dart';
import '../money/money_actions.dart';
import '../money/money_widgets.dart';
import '../remi_controller.dart';
import '../views.dart';
import 'common.dart';

class ReminderDetailView extends StatelessWidget {
  const ReminderDetailView({
    super.key,
    required this.reminder,
    this.coverHeight = 116,
    this.onLeave,
    this.panel = false,
  });

  final Reminder reminder;
  final double coverHeight;

  /// Se llama antes de marcar hecho, volver a pendiente o borrar (el celular
  /// cierra la página del detalle; la PC angosta cierra el panel).
  final VoidCallback? onLeave;

  /// Estilo del panel de la PC: botones como los de la maqueta (`.acts`), que
  /// se acomodan según el ancho. El celular usa el estilo de siempre.
  final bool panel;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final now = c.clock();
    final r = reminder;
    final done = r.status == ReminderStatus.hecho;
    final late = isOverdue(r, now);
    final amount = c.amountFor(r);
    final repeat = describeRepeat(r.repeat, r.due);
    final personId = r.personId;
    final person = c.personNameFor(personId);

    final med = r.type == ReminderType.medicina && c.hasMedicines;
    final lent = r.lentOn;
    // "Posponer 10 min" solo tiene sentido con una toma de hoy (o atrasada).
    final doseToday = r.due.isBefore(DateTime(now.year, now.month, now.day + 1));

    final facts = <(String, String, bool)>[
      (med && !done ? 'Próxima toma' : (late ? 'Venció' : 'Vence'), dueLine(r, now), late),
      if (r.type == ReminderType.prestado && lent != null) ('Prestado el', shortDate(lent, now: now), false),
      if (done) ('Estado', 'Hecho', false),
      if (repeat != null) ('Repite', repeat, false),
      ('Avisos', describeAlerts(r), false),
      if (person != null) ('Persona', person, false),
      ('Lista', r.listName, false),
      if (r.notes.trim().isNotEmpty) ('Notas', r.notes.trim(), false),
    ];

    void run(Future<void> Function(RemiController, ScaffoldMessengerState, Reminder, {bool wide}) action) {
      final m = ScaffoldMessenger.of(context);
      final wide = isWideLayout(context);
      onLeave?.call();
      action(c, m, r, wide: wide);
    }

    // Deudas con monto (fase 2): pagos parciales y mensaje para cobrar.
    final money = c.hasMoney && r.type.isDebt && (r.amountCents ?? 0) > 0;
    final hasPayments = money && c.paymentsFor(r.id).isNotEmpty;

    final buttons = <Widget>[
      if (!done && med) ...[
        // La toma no cierra el detalle: la medicina sigue ahí.
        FilledButton(
          onPressed: () => recordDose(c, ScaffoldMessenger.of(context), r, wide: isWideLayout(context)),
          child: const Text('Tomada'),
        ),
        OutlinedButton(
          onPressed: () => recordDose(c, ScaffoldMessenger.of(context), r, skip: true, wide: isWideLayout(context)),
          child: const Text('Saltear'),
        ),
        if (doseToday)
          OutlinedButton(
            onPressed: () => snoozeDose(c, ScaffoldMessenger.of(context), r, wide: isWideLayout(context)),
            child: const Text('Posponer 10 min'),
          ),
        OutlinedButton(onPressed: () => postponeReminder(context, r), child: const Text('Posponer')),
      ] else if (!done) ...[
        FilledButton(onPressed: () => run(completeReminder), child: Text(primaryActionLabel(r.type))),
        if (money) OutlinedButton(onPressed: () => registerPayment(context, r), child: const Text('Registrar pago')),
        if (money && r.type == ReminderType.meDeben && (amount ?? 0) > 0)
          OutlinedButton(onPressed: () => showDebtMessage(context, r), child: const Text('Mensaje')),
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

    final valueStyle = panel ? t.bodyMedium!.copyWith(fontSize: 15) : t.bodyMedium!;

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
                Semantics(
                  label: c.hideAmounts ? 'Monto oculto' : null,
                  excludeSemantics: c.hideAmounts,
                  child: Text(c.moneyLabel(amount, r.currency), style: t.displayMedium),
                ),
                if (money)
                  DebtProgress(reminder: r)
                else if (r.type.isDebt)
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
                          child: Text(label, style: valueStyle.copyWith(color: RemiColors.muted)),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            panel ? _keepPhrases(value) : value,
                            style: valueStyle.copyWith(
                              color: red ? RemiColors.redText : RemiColors.bone,
                              fontWeight: red ? FontWeight.w700 : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              if (hasPayments) ...[
                const SizedBox(height: 8),
                // `.dk` de la maqueta: "Historial".
                Row(
                  children: [
                    const RemiIcon(RemiGlyph.list, size: 16, color: RemiColors.muted),
                    const SizedBox(width: 6),
                    Semantics(
                      header: true,
                      child: Text(
                        'Historial',
                        style: t.labelMedium!.copyWith(color: RemiColors.muted, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                PaymentHistory(reminder: r, fontSize: panel ? 15 : 14),
              ],
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, box) {
                  if (panel) {
                    return _ButtonGrid(perRow: _buttonsPerRow(box.maxWidth, buttons.length), children: buttons);
                  }
                  // Celular: de a dos, a media columna (como en la fase 1).
                  final half = (box.maxWidth - 8) / 2;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final b in buttons) SizedBox(width: half, child: b)],
                  );
                },
              ),
              // Debajo de los botones, que así quedan siempre a mano.
              if (med) MedicineSection(key: ValueKey('tomas-${r.id}'), reminder: r),
              if (c.hasAttachments) DocumentPhotos(key: ValueKey('fotos-${r.id}'), reminder: r),
            ],
          ),
        ),
      ],
    );
  }
}

/// Cuántos botones por fila en el panel de la PC: como `flex: 1 1 120px` de la
/// maqueta, pero sin dejar uno solo abajo (4 botones van de a 2).
int _buttonsPerRow(double width, int count) {
  const minWidth = 120.0, gap = 8.0;
  var n = ((width + gap) / (minWidth + gap)).floor().clamp(1, count);
  if (count == 4 && n == 3) n = 2;
  return n;
}

/// Botones en filas de [perRow]; la última fila se estira para llenar el ancho.
class _ButtonGrid extends StatelessWidget {
  const _ButtonGrid({required this.perRow, required this.children});

  final int perRow;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    const gap = 8.0;
    final rows = <List<Widget>>[
      for (var i = 0; i < children.length; i += perRow)
        children.sublist(i, (i + perRow).clamp(0, children.length)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: gap),
          Row(
            children: [
              for (var i = 0; i < rows[r].length; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                Expanded(child: rows[r][i]),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// En el panel de la PC, una línea como "jue 10 dic · todo el día · hace 2 días"
/// solo se parte en los "·": cada trozo queda entero en su renglón.
String _keepPhrases(String value) {
  if (!value.contains(' · ')) return value;
  return value.split(' · ').map((part) => part.replaceAll(' ', '\u00A0')).join(' · ');
}
