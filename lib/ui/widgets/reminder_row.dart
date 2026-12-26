// Fila de un recordatorio (círculo para marcar hecho, icono del tipo, título,
// monto y fecha relativa) y la lista agrupada con sus encabezados de cadena.
import 'package:material_ui/material_ui.dart';

import '../../domain/doses.dart';
import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../format.dart';
import '../remi_controller.dart';
import '../views.dart';
import 'common.dart';

/// Círculo para marcar como hecho (o volver a pendiente). Objetivo de 48 dp.
class CheckButton extends StatelessWidget {
  const CheckButton({super.key, required this.done, required this.label, required this.onPressed});

  final bool done;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // Nodo propio: sin esto se une al encabezado de Hoy en la PC y tocar la
      // fecha o la cita con el lector de pantalla marcaba el recordatorio.
      container: true,
      button: true,
      checked: done,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: InkResponse(
        onTap: onPressed,
        radius: 24,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 26,
              height: 26,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? RemiColors.red : null,
                border: Border.all(color: done ? RemiColors.red : RemiColors.checkBorder, width: 2),
              ),
              child: done ? const RemiIcon(RemiGlyph.check, size: 14, color: RemiColors.onRed) : null,
            ),
          ),
        ),
      ),
    );
  }
}

class ReminderRow extends StatelessWidget {
  const ReminderRow({
    super.key,
    required this.reminder,
    required this.now,
    required this.onToggleDone,
    this.onTap,
    this.selected = false,
  });

  final Reminder reminder;
  final DateTime now;
  final VoidCallback onToggleDone;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final r = reminder;
    final t = Theme.of(context).textTheme;
    final done = r.status == ReminderStatus.hecho;
    final late = isOverdue(r, now);
    final due = relativeDue(r, now);
    // Con el controlador: saldo de las deudas y el ojito.
    final c = RemiScope.maybeOf(context);
    final amount = c == null ? displayAmount(r) : c.amountFor(r);
    final amountText = amount == null
        ? null
        : (c?.moneyLabel(amount, r.currency) ?? formatMoney(amount, currency: r.currency));
    final hidden = c?.hideAmounts ?? false;
    final restock = c != null && r.type == ReminderType.medicina && needsRestock(r, c.dosesFor(r.id));
    final semantic = [
      r.title,
      r.type.label,
      if (amountText != null) hidden ? 'Monto oculto' : amountText,
      '${late ? 'Venció' : 'Vence'} $due',
      if (done) 'Hecho',
      if (restock) 'Hay que comprar',
    ].join('. ');

    return Material(
      color: selected ? RemiColors.panelHigh : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: selected ? const BorderSide(color: RemiColors.selectedLine) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          CheckButton(
            done: done,
            label: done ? 'Volver a pendiente: ${r.title}' : 'Marcar como hecho: ${r.title}',
            onPressed: onToggleDone,
          ),
          Expanded(
            child: Semantics(
              container: true,
              button: onTap != null,
              selected: selected,
              label: semantic,
              excludeSemantics: true,
              onTap: onTap,
              child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(2, 6, 10, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              RemiIcon(glyphForType(r.type), size: 17, color: RemiColors.muted),
                              Text(
                                r.title,
                                style: t.titleMedium!.copyWith(
                                  color: done ? RemiColors.muted : RemiColors.bone,
                                  decoration: done ? TextDecoration.lineThrough : null,
                                  decorationColor: RemiColors.muted,
                                ),
                              ),
                              if (amountText != null) AmountTag(amountText),
                              if (restock)
                                Text(
                                  'Comprar',
                                  style: t.labelMedium!.copyWith(
                                    color: RemiColors.redText,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          due,
                          style: t.labelMedium!.copyWith(
                            fontWeight: late ? FontWeight.w700 : FontWeight.w500,
                            color: late ? RemiColors.redText : RemiColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Grupos con su encabezado y sus filas.
class ReminderGroups extends StatelessWidget {
  const ReminderGroups({
    super.key,
    required this.groups,
    required this.now,
    required this.onToggleDone,
    required this.onOpen,
    this.selectedId,
    this.countAtEnd = false,
  });

  final List<ReminderGroup> groups;
  final DateTime now;
  final void Function(Reminder r) onToggleDone;
  final void Function(Reminder r) onOpen;
  final String? selectedId;

  /// Cantidad de cada grupo pegada a la derecha (PC, ver [GroupHeader.countAtEnd]).
  final bool countAtEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in groups) ...[
          GroupHeader(g.title, count: g.items.length, late: g.late, countAtEnd: countAtEnd, trailing: g.trailing),
          for (final r in g.items)
            ReminderRow(
              key: ValueKey('fila-${g.title}-${r.id}'),
              reminder: r,
              now: now,
              selected: r.id == selectedId,
              onToggleDone: () => onToggleDone(r),
              onTap: () => onOpen(r),
            ),
        ],
      ],
    );
  }
}
