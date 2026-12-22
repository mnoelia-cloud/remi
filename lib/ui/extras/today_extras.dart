// En Hoy: la racha y una sugerencia a la vez (discreta). Aceptar siempre se
// puede deshacer; "No, gracias" no vuelve. Los vencidos viejos se posponen o se
// ven, nunca se borran desde aquí.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/suggestions.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/glyphs.dart';
import '../format.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';

/// "Racha: 5 días sin nada vencido".
class StreakLine extends StatelessWidget {
  const StreakLine({super.key});

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final days = c.streakLength;
    if (days == null) return const SizedBox.shrink();
    final best = c.bestStreak;
    final now = days == 0
        ? 'Sin racha: hay algo vencido'
        : 'Racha: ${days == 1 ? '1 día' : '$days días'} sin nada vencido';
    final record = best > days ? ' · mejor: $best' : '';
    return Text(
      '$now$record',
      style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: RemiColors.muted),
    );
  }
}

class SuggestionCard extends StatelessWidget {
  const SuggestionCard({super.key, required this.onOpen});

  /// "Ver" el recordatorio.
  final ValueChanged<Reminder> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    Suggestion? s;
    Reminder? r;
    for (final candidate in c.suggestions) {
      r = c.find(candidate.reminderIds.first);
      if (r != null) {
        s = candidate;
        break;
      }
    }
    if (s == null || r == null) return const SizedBox.shrink();
    final suggestion = s;
    final target = r;
    final t = Theme.of(context).textTheme;
    final monthly = suggestion.kind == SuggestionKind.mensual;
    final days = dayDiff(target.due, c.clock());
    final cents = c.amountFor(target);
    final amount = cents == null ? '' : ' (${c.moneyLabel(cents, target.currency)})';
    final text = monthly
        ? '«${target.title}» se repitió tres meses seguidos. ¿Hacerlo mensual?'
        : '«${target.title}»$amount está vencido hace $days días.';
    final button = OutlinedButton.styleFrom(minimumSize: const Size(48, 48));
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: InfoCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: RemiIcon(monthly ? RemiGlyph.repeat : RemiGlyph.clock, size: 18, color: RemiColors.muted),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(text, style: t.bodyLarge)),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => _dismiss(context, suggestion.key),
                  child: const Text('No, gracias'),
                ),
                if (monthly)
                  OutlinedButton(
                    style: button,
                    onPressed: () => _makeMonthly(context, target),
                    child: const Text('Hacerlo mensual'),
                  )
                else ...[
                  OutlinedButton(style: button, onPressed: () => onOpen(target), child: const Text('Ver')),
                  OutlinedButton(
                    style: button,
                    onPressed: () => postponeReminder(context, target),
                    child: const Text('Posponer'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

void _dismiss(BuildContext context, String key) {
  final c = RemiScope.read(context);
  final m = ScaffoldMessenger.of(context);
  c.dismissSuggestion(key);
  showRemiSnack(
    m,
    'No se sugerirá de nuevo',
    wide: isWideLayout(context),
    onUndo: () => c.restoreSuggestion(key),
  );
}

Future<void> _makeMonthly(BuildContext context, Reminder r) async {
  final c = RemiScope.read(context);
  final m = ScaffoldMessenger.of(context);
  final wide = isWideLayout(context);
  if (c.isDisposed) return;
  try {
    final saved = await c.save(applyMonthly(r, c.clock(), newId: newReminderId));
    if (remiGone(c, m)) return;
    showRemiSnack(
      m,
      'Ahora se repite cada mes',
      wide: wide,
      // Si se creó uno nuevo, se borra; si era el mismo, vuelve como estaba.
      onUndo: () => remiGuard(c, m, saved.id == r.id ? c.save(r) : c.delete(saved), wide: wide),
    );
  } catch (_) {
    if (!remiGone(c, m)) showRemiSnack(m, 'No se pudo cambiar. Intenta de nuevo.', wide: wide);
  }
}
