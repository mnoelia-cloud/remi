// Piezas de Dinero que se repiten en la PC y en el celular: totales por
// moneda, progreso de una deuda (`.bar` de la maqueta) e historial de pagos
// (`.hist`).
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/money.dart';
import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../format.dart';
import '../remi_controller.dart';
import 'money_actions.dart';

/// Totales como etiquetas (`.kv` de la maqueta): "Te deben $ 350 + US$ 200".
class TotalsStrip extends StatelessWidget {
  const TotalsStrip(this.totals, {super.key});

  /// (etiqueta, valor) — cada moneda por separado dentro del valor.
  final List<(String, String)> totals;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final style = t.bodyMedium!.copyWith(fontSize: 15);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (label, value) in totals)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: RemiColors.panel2, borderRadius: BorderRadius.circular(6)),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label ',
                    style: const TextStyle(color: RemiColors.muted, fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
              style: style,
            ),
          ),
      ],
    );
  }
}

/// "Te debe, de $ 300 · 33 % pagado" y la barra roja de lo pagado.
class DebtProgress extends StatelessWidget {
  const DebtProgress({super.key, required this.reminder});

  final Reminder reminder;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final r = reminder;
    final total = r.amountCents ?? 0;
    final fraction = paidFraction(r, c.payments);
    final percent = (fraction * 100).round();
    final who = r.type == ReminderType.meDeben ? 'Te debe' : 'Debes';
    final text = '$who, de ${c.moneyLabel(total, r.currency)} · $percent % pagado';
    return Semantics(
      label: c.hideAmounts ? '$who. $percent % pagado' : text,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(text, style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: RemiColors.panel2),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: fraction,
                    child: const ColoredBox(color: RemiColors.red),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// Historial de pagos de una deuda, del más nuevo al más viejo. Cada pago se
/// puede borrar (con "Deshacer").
class PaymentHistory extends StatelessWidget {
  const PaymentHistory({super.key, required this.reminder, this.fontSize = 15});

  final Reminder reminder;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final r = reminder;
    final now = c.clock();
    final style = t.bodyMedium!.copyWith(fontSize: fontSize);
    final payments = c.paymentsFor(r.id).reversed.toList();
    final verb = r.type == ReminderType.meDeben ? 'Pagó' : 'Pagué';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in payments)
          Container(
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: RemiColors.line))),
            child: Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Text(dayMonth(p.date, now: now), style: style.copyWith(color: RemiColors.muted)),
                ),
                Expanded(
                  child: Text(p.note.trim().isEmpty ? verb : p.note.trim(), style: style),
                ),
                const SizedBox(width: 8),
                Text(
                  c.hideAmounts ? kHiddenAmount : '−${c.moneyLabel(p.amountCents, r.currency)}',
                  style: style.copyWith(fontWeight: FontWeight.w600),
                ),
                IconButton(
                  tooltip: 'Borrar pago del ${dayMonth(p.date, now: now)}',
                  onPressed: () => deletePaymentWithUndo(context, r, p),
                  icon: const RemiIcon(RemiGlyph.trash, size: 18, color: RemiColors.muted),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
