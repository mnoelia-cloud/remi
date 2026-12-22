// Revisión: lo vencido, lo de hoy y la próxima semana. Se abre desde el aviso
// del domingo, desde Ajustes (celular) y desde la barra lateral (PC).
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/today.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/chains.dart';
import '../art/glyphs.dart';
import '../art/scenes.dart';
import '../extras/today_extras.dart';
import '../money/money_tab.dart' show HideAmountsButton;
import '../remi_controller.dart';
import '../views.dart';
import '../widgets/common.dart';
import '../widgets/reminder_row.dart';
import 'weekly_review_switch.dart';

/// [onOpen] abre un recordatorio; recibe el contexto de la Revisión.
Future<void> openReview(BuildContext context, void Function(BuildContext, Reminder) onOpen) {
  final c = RemiScope.read(context);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RemiScope(controller: c, child: ReviewScreen(onOpen: onOpen)),
    ),
  );
}

class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key, required this.onOpen});

  final void Function(BuildContext, Reminder) onOpen;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final now = c.clock();
    final s = summarize(c.all, now, proximosDias: 7);
    final groups = [
      if (s.vencidos.isNotEmpty) ReminderGroup('Vencidos', s.vencidos, late: true),
      if (s.hoy.isNotEmpty) ReminderGroup('Hoy', s.hoy),
      if (s.proximos.isNotEmpty) ReminderGroup('Próxima semana', s.proximos),
    ];
    void toggle(Reminder r) {
      final m = ScaffoldMessenger.of(context);
      final wide = isWideLayout(context);
      if (r.status == ReminderStatus.hecho) {
        reopenReminder(c, m, r, wide: wide);
      } else {
        completeReminder(c, m, r, wide: wide);
      }
    }

    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: RemiColors.panelLow,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Stack(
                children: [
                  CoverHeader(
                    scene: RemiScene.roof,
                    height: 150 + top,
                    badgeLeft: 16,
                    trailing: c.hasMoney ? const HideAmountsButton(overlay: true) : null,
                  ),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 40, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionTitle('Revisión', style: t.headlineLarge!.copyWith(fontSize: 34)),
                    Text('Lo vencido y los próximos 7 días', style: t.bodyLarge!.copyWith(color: RemiColors.muted)),
                    const SizedBox(height: 4),
                    const QuoteText(Quote('Ninguna gran cosa se hace de repente.', 'Epicteto')),
                    const SizedBox(height: 10),
                    const StreakLine(),
                    if (!c.loaded)
                      const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                    else if (groups.isEmpty)
                      const EmptyNote('Nada vencido ni para esta semana.')
                    else
                      ReminderGroups(
                        groups: groups,
                        now: now,
                        onToggleDone: toggle,
                        onOpen: (r) => onOpen(context, r),
                      ),
                    const SizedBox(height: 16),
                    const WeeklyReviewSwitch(),
                    const SizedBox(height: 26),
                    const ChainOrnament(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
