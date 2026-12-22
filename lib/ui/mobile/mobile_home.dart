// Celular (ancho < 1000): pestañas Hoy · Calendario · (+) · Dinero · Ajustes.
// Calendario (fase 5) solo muestra un aviso por ahora.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/today.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/chains.dart';
import '../art/glyphs.dart';
import '../art/scenes.dart';
import '../extras/today_extras.dart';
import '../format.dart';
import '../money/money_tab.dart';
import '../money/people_screen.dart';
import '../quick/quick_actions.dart';
import '../remi_controller.dart';
import '../requests.dart';
import '../review/review_screen.dart';
import '../review/weekly_review_switch.dart';
import '../sync/backup_section.dart';
import '../sync/sync_section.dart';
import '../views.dart';
import '../widgets/common.dart';
import '../widgets/quick_add_field.dart';
import '../widgets/reminder_detail.dart';
import '../widgets/reminder_row.dart';

class MobileHome extends StatefulWidget {
  const MobileHome({super.key});

  @override
  State<MobileHome> createState() => _MobileHomeState();
}

class _MobileHomeState extends State<MobileHome> {
  int _tab = 0;
  bool _openScheduled = false;

  /// Abrir un recordatorio desde afuera (por ejemplo, al tocar un aviso): se
  /// abre su detalle.
  void _openRequested(RemiController c) {
    if (c.pendingOpen == null || _openScheduled) return;
    _openScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openScheduled = false;
      if (!mounted || c.isDisposed) return;
      final r = c.takeOpenRequest();
      if (r != null) openReminderPage(context, r);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    _openRequested(c);
    handleHomeRequest(context, c, onOpen: openReminderPage);
    final body = switch (_tab) {
      0 => const TodayTab(),
      1 => const ComingSoonTab(
        title: 'Calendario',
        scene: RemiScene.roof,
        quote: Quote('Ninguna gran cosa se hace de repente.', 'Epicteto'),
        message: 'El mes con un punto por cada tipo de recordatorio. Llega en la fase 5.',
      ),
      2 => const MoneyTab(),
      _ => const SettingsTab(),
    };
    return Scaffold(
      backgroundColor: RemiColors.panelLow,
      body: body,
      bottomNavigationBar: RemiTabBar(
        index: _tab,
        onSelect: (i) => setState(() => _tab = i),
        onNew: () => openEditor(context),
      ),
    );
  }
}

/// Barra de pestañas de abajo, con el botón rojo de "nuevo" en el centro.
class RemiTabBar extends StatelessWidget {
  const RemiTabBar({super.key, required this.index, required this.onSelect, required this.onNew});

  /// 0 Hoy, 1 Calendario, 2 Dinero, 3 Ajustes.
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i, RemiGlyph g, String label) => Expanded(
      child: _TabButton(glyph: g, label: label, selected: index == i, onTap: () => onSelect(i)),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: RemiColors.panelLow,
        border: Border(top: BorderSide(color: RemiColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: [
              tab(0, RemiGlyph.today, 'Hoy'),
              tab(1, RemiGlyph.calendar, 'Calendario'),
              Expanded(child: _NewButton(onTap: onNew)),
              tab(2, RemiGlyph.money, 'Dinero'),
              tab(3, RemiGlyph.gear, 'Ajustes'),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.glyph, required this.label, required this.selected, required this.onTap});

  final RemiGlyph glyph;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? RemiColors.redText : RemiColors.muted;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Column(
            // min: si no, la barra de abajo ocupa toda la pantalla.
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              RemiIcon(glyph, size: 22, color: color),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewButton extends StatelessWidget {
  const _NewButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Nuevo recordatorio',
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: 30,
        child: SizedBox(
          height: 56,
          child: Center(
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: RemiColors.red,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: RemiColors.red.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6)),
                ],
              ),
              child: const Center(child: RemiIcon(RemiGlyph.plus, size: 24, color: RemiColors.onRed)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pantalla Hoy del celular: vencidos, hoy y próximos 30 días con [summarize].
class TodayTab extends StatelessWidget {
  const TodayTab({super.key});

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final now = c.clock();
    if (!c.loaded) return const Center(child: CircularProgressIndicator());
    final DaySummary summary = summarize(c.all, now);
    final content = buildView(HomeView.hoy, c.all, now, payments: c.payments, fmt: c.moneyLabel);

    void toggle(Reminder r) {
      final m = ScaffoldMessenger.of(context);
      if (r.status == ReminderStatus.hecho) {
        reopenReminder(c, m, r);
      } else {
        completeReminder(c, m, r);
      }
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        CoverHeader(
          scene: content.scene,
          height: 150,
          badgeLeft: 16,
          trailing: c.onLock == null
              ? null
              : OverlayIconButton(
                  tooltip: 'Bloquear Remi',
                  onPressed: c.onLock!,
                  icon: const RemiIcon(RemiGlyph.lock),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 40, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle('Hoy', style: t.headlineLarge!.copyWith(fontSize: 34)),
              Text(capitalize(longDate(now)), style: t.bodyLarge!.copyWith(color: RemiColors.muted)),
              const SizedBox(height: 4),
              QuoteText(content.quote),
              const SizedBox(height: 10),
              QuickAddField(onSubmit: (text) => openQuickText(context, text ?? '')),
              const SizedBox(height: 10),
              if (c.failed)
                const EmptyNote('No se pudieron leer los recordatorios.')
              else ...[
                InfoCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.discreetLine,
                        style: t.titleMedium!.copyWith(
                          color: summary.vencidos.isEmpty ? RemiColors.bone : RemiColors.redText,
                        ),
                      ),
                      Text(
                        summary.proximos.length == 1
                            ? '1 en los próximos 30 días'
                            : '${summary.proximos.length} en los próximos 30 días',
                        style: t.bodyMedium!.copyWith(color: RemiColors.muted),
                      ),
                      const StreakLine(),
                    ],
                  ),
                ),
                SuggestionCard(onOpen: (r) => openReminderPage(context, r)),
                if (content.isEmpty)
                  const EmptyNote('Nada por aquí. Todo al día.')
                else
                  ReminderGroups(
                    groups: content.groups,
                    now: now,
                    onToggleDone: toggle,
                    onOpen: (r) => openReminderPage(context, r),
                  ),
              ],
              const SizedBox(height: 26),
              const ChainOrnament(),
            ],
          ),
        ),
      ],
    );
  }
}

/// Abre el detalle a pantalla completa (celular).
void openReminderPage(BuildContext context, Reminder r) {
  final c = RemiScope.read(context);
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RemiScope(controller: c, child: ReminderDetailPage(id: r.id)),
    ),
  );
}

class ReminderDetailPage extends StatelessWidget {
  const ReminderDetailPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final r = c.find(id);
    final top = MediaQuery.paddingOf(context).top;
    if (r == null) {
      // Se borró (por ejemplo desde el editor): vuelve a la lista.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Primero ver si sigue montada (al bloquear se quita sin animación).
        if (!context.mounted || c.isDisposed) return;
        final nav = Navigator.maybeOf(context);
        if (nav != null && nav.canPop()) nav.pop();
      });
      return const Scaffold(body: SizedBox.shrink());
    }
    return Scaffold(
      backgroundColor: RemiColors.panel,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Stack(
            children: [
              ReminderDetailView(
                key: ValueKey('detalle-${r.id}'),
                reminder: r,
                coverHeight: 170 + top,
                onLeave: () => Navigator.of(context).pop(),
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
        ],
      ),
    );
  }
}

/// Pestaña que todavía no existe: portada, título y en qué fase llega.
class ComingSoonTab extends StatelessWidget {
  const ComingSoonTab({
    super.key,
    required this.title,
    required this.scene,
    required this.quote,
    required this.message,
  });

  final String title;
  final RemiScene scene;
  final Quote quote;
  final String message;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        CoverHeader(scene: scene, height: 150, badgeLeft: 16),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 40, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(title, style: t.headlineLarge!.copyWith(fontSize: 34)),
              const SizedBox(height: 4),
              QuoteText(quote),
              const SizedBox(height: 18),
              InfoCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: RemiIcon(RemiGlyph.clock, size: 18, color: RemiColors.muted),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(message, style: t.bodyLarge)),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              const ChainOrnament(),
            ],
          ),
        ),
      ],
    );
  }
}

/// Ajustes de la fase 1: estado de seguridad y "Bloquear ahora".
class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    Widget row(String label, String value) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(label, style: t.bodyLarge)),
            const SizedBox(width: 12),
            Flexible(
              child: Text(value, textAlign: TextAlign.end, style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
            ),
          ],
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const CoverHeader(scene: RemiScene.wall, height: 150, badgeLeft: 16),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 40, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle('Ajustes', style: t.headlineLarge!.copyWith(fontSize: 34)),
              const SizedBox(height: 4),
              const QuoteText(Quote('Lo que se interpone en el camino se convierte en el camino.', 'Marco Aurelio')),
              const GroupHeader('Seguridad'),
              row('Base de datos', 'Cifrada con AES-256'),
              row('Bloqueo', 'Al salir de Remi y tras unos minutos sin uso'),
              if (c.onLock != null) ...[
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: c.onLock,
                  icon: const RemiIcon(RemiGlyph.lock, size: 18, color: RemiColors.onRed),
                  label: const Text('Bloquear ahora'),
                ),
              ],
              const GroupHeader('Avisos'),
              row('Notificaciones', 'Discretas: solo cantidades, sin nombres ni montos'),
              const WeeklyReviewSwitch(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 48,
                leading: const RemiIcon(RemiGlyph.task, size: 20, color: RemiColors.muted),
                title: Text('Revisión', style: t.bodyLarge),
                subtitle: Text(
                  'Lo vencido y la próxima semana',
                  style: t.bodyMedium!.copyWith(color: RemiColors.muted),
                ),
                onTap: () => openReview(context, openReminderPage),
              ),
              if (c.hasMoney) ...[
                const GroupHeader('Dinero'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Ocultar montos', style: t.bodyLarge),
                  subtitle: Text(
                    'Muestra •••• en lugar de cada monto',
                    style: t.bodyMedium!.copyWith(color: RemiColors.muted),
                  ),
                  value: c.hideAmounts,
                  onChanged: (v) => c.setHideAmounts(v),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 48,
                  leading: const RemiIcon(RemiGlyph.person, size: 20, color: RemiColors.muted),
                  title: Text('Personas', style: t.bodyLarge),
                  subtitle: Text(
                    'Nombre, teléfono y notas de a quién le prestas',
                    style: t.bodyMedium!.copyWith(color: RemiColors.muted),
                  ),
                  onTap: () => openPeople(context),
                ),
              ],
              const SyncSection(),
              const BackupSection(),
              const GroupHeader('Próximamente'),
              row('Calendario', 'Fase 5'),
              const SizedBox(height: 26),
              const ChainOrnament(),
            ],
          ),
        ),
      ],
    );
  }
}
