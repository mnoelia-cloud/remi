// PC (ancho ≥ 1000): tres paneles como la maqueta `#win` del plan.
// Izquierda: tarjetas, "Mis listas" y estado de seguridad. Centro: portada,
// título, cita y lista agrupada. Derecha: detalle.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/chains.dart';
import '../art/glyphs.dart';
import '../art/scenes.dart';
import '../art/skull.dart';
import '../format.dart';
import '../remi_controller.dart';
import '../views.dart';
import '../widgets/common.dart';
import '../widgets/reminder_detail.dart';
import '../widgets/reminder_row.dart';

class DesktopHome extends StatefulWidget {
  const DesktopHome({super.key});

  @override
  State<DesktopHome> createState() => _DesktopHomeState();
}

class _DesktopHomeState extends State<DesktopHome> {
  HomeView _view = HomeView.hoy;
  String? _selectedId;
  bool _userChose = false;

  void _select(String? id) {
    // Puede llegar después de cerrar el editor: si esta pantalla ya no está
    // (se achicó la ventana o se bloqueó), no hay nada que elegir.
    if (!mounted) return;
    setState(() {
      _selectedId = id;
      _userChose = true;
    });
  }

  void _toggle(Reminder r) {
    final c = RemiScope.read(context);
    final m = ScaffoldMessenger.of(context);
    if (r.status == ReminderStatus.hecho) {
      reopenReminder(c, m, r, wide: true);
    } else {
      completeReminder(c, m, r, wide: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final now = c.clock();
    final content = buildView(_view, c.all, now);
    final selectedId = _userChose
        ? _selectedId
        : (content.items.isEmpty ? null : content.items.first.id);
    final selected = c.find(selectedId);

    Widget body;
    if (!c.loaded) {
      body = const Center(child: CircularProgressIndicator());
    } else if (c.failed) {
      body = const Center(child: EmptyNote('No se pudieron leer los recordatorios.'));
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 250,
            child: _Sidebar(
              view: _view,
              now: now,
              onView: (v) => setState(() => _view = v),
            ),
          ),
          Expanded(
            child: _ListPanel(
              content: content,
              now: now,
              selectedId: selectedId,
              onOpen: (r) => _select(r.id),
              onToggleDone: _toggle,
              onNew: () => openEditor(context, onSaved: (r) => _select(r.id)),
            ),
          ),
          SizedBox(width: 320, child: _DetailPanel(reminder: selected)),
        ],
      );
    }

    return Scaffold(
      backgroundColor: RemiColors.panelLow,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TopBar(now: now, onLock: c.onLock),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.now, this.onLock});

  final DateTime now;
  final VoidCallback? onLock;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: const BoxDecoration(
        color: RemiColors.panelLow,
        border: Border(bottom: BorderSide(color: RemiColors.line)),
      ),
      child: Row(
        children: [
          const SkullMark(width: 24),
          const SizedBox(width: 8),
          Semantics(
            header: true,
            label: 'Remi',
            excludeSemantics: true,
            child: Text('REMI', style: t.displaySmall!.copyWith(fontSize: 27, letterSpacing: 1.35)),
          ),
          Expanded(
            child: Text(
              capitalize(longDate(now)),
              textAlign: TextAlign.center,
              style: t.titleSmall!.copyWith(color: RemiColors.muted),
            ),
          ),
          if (onLock != null)
            IconButton(
              tooltip: 'Bloquear Remi',
              onPressed: onLock,
              icon: const RemiIcon(RemiGlyph.lock),
              style: IconButton.styleFrom(
                backgroundColor: RemiColors.panelHigh,
                side: const BorderSide(color: RemiColors.line),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.view, required this.now, required this.onView});

  final HomeView view;
  final DateTime now;
  final ValueChanged<HomeView> onView;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final smart = SmartView.values;

    Widget tile(SmartView v) => _Tile(
      view: v,
      count: tileCount(v, c.all, now),
      selected: view.smart == v,
      onTap: () => onView(HomeView.smart(v)),
    );

    return Container(
      decoration: const BoxDecoration(
        color: RemiColors.panel,
        border: Border(right: BorderSide(color: RemiColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                for (var i = 0; i < smart.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: tile(smart[i])),
                          const SizedBox(width: 8),
                          Expanded(child: i + 1 < smart.length ? tile(smart[i + 1]) : const SizedBox()),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 2),
                const Row(
                  children: [
                    Expanded(child: _SmallPicture(RemiScene.wall)),
                    SizedBox(width: 8),
                    Expanded(child: _SmallPicture(RemiScene.alley)),
                  ],
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Mis listas',
                      style: t.labelMedium!.copyWith(color: RemiColors.muted, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                for (final l in listsFor(c.all))
                  _ListButton(
                    info: l,
                    selected: view.list == l.name,
                    onTap: () => onView(HomeView.list(l.name)),
                  ),
              ],
            ),
          ),
          const _SecurityStatus(),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.view, required this.count, required this.selected, required this.onTap});

  final SmartView view;
  final String count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final fg = selected ? RemiColors.onRed : RemiColors.bone;
    return Semantics(
      button: true,
      selected: selected,
      label: '${view.label}: $count',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? RemiColors.red : RemiColors.panel2,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 66),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      RemiIcon(view.glyph, size: 20, color: selected ? RemiColors.onRed : RemiColors.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(count, style: t.displaySmall!.copyWith(fontSize: 28, color: fg)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(view.label, style: t.labelMedium!.copyWith(fontSize: 14, color: fg)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallPicture extends StatelessWidget {
  const _SmallPicture(this.scene);

  final RemiScene scene;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 88,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: RemiColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: SceneArt(scene),
    );
  }
}

class _ListButton extends StatelessWidget {
  const _ListButton({required this.info, required this.selected, required this.onTap});

  final ListInfo info;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Lista ${info.name}: ${info.pending} pendientes',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? RemiColors.panel2 : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: selected ? const BorderSide(color: RemiColors.red) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(color: info.color, borderRadius: BorderRadius.circular(3)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(info.name, style: t.bodyLarge!.copyWith(fontWeight: FontWeight.w500))),
                  Text('${info.pending}', style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SecurityStatus extends StatelessWidget {
  const _SecurityStatus();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    Widget line(RemiGlyph g, String text) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          RemiIcon(g, size: 16, color: RemiColors.bone),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: RemiColors.line))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line(RemiGlyph.lock, 'Cifrado AES-256 · se bloquea solo al no usarlo'),
          line(RemiGlyph.wifi, 'Sincronización con el S25: llega en la fase 3'),
        ],
      ),
    );
  }
}

class _ListPanel extends StatelessWidget {
  const _ListPanel({
    required this.content,
    required this.now,
    required this.selectedId,
    required this.onOpen,
    required this.onToggleDone,
    required this.onNew,
  });

  final ViewContent content;
  final DateTime now;
  final String? selectedId;
  final void Function(Reminder) onOpen;
  final void Function(Reminder) onToggleDone;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      decoration: const BoxDecoration(
        color: RemiColors.panelLow,
        border: Border(right: BorderSide(color: RemiColors.line)),
      ),
      child: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              CoverHeader(scene: content.scene, height: 132),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 40, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        SectionTitle(content.title),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text(content.subtitle, style: t.bodyLarge!.copyWith(color: RemiColors.muted)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    QuoteText(content.quote),
                    if (content.isEmpty)
                      const EmptyNote('Nada por aquí. Todo al día.')
                    else
                      ReminderGroups(
                        groups: content.groups,
                        now: now,
                        selectedId: selectedId,
                        onToggleDone: onToggleDone,
                        onOpen: onOpen,
                      ),
                    const SizedBox(height: 26),
                    const ChainOrnament(),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            right: 20,
            bottom: 20,
            child: FloatingActionButton(
              heroTag: null,
              tooltip: 'Nuevo recordatorio',
              onPressed: onNew,
              child: const RemiIcon(RemiGlyph.plus, size: 24, color: RemiColors.onRed),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailPanel extends StatelessWidget {
  const _DetailPanel({required this.reminder});

  final Reminder? reminder;

  @override
  Widget build(BuildContext context) {
    final r = reminder;
    return Container(
      color: RemiColors.panel,
      child: r == null
          ? const Padding(
              padding: EdgeInsets.all(18),
              child: EmptyNote('Elige un recordatorio para ver su detalle.'),
            )
          : ListView(
              padding: EdgeInsets.zero,
              children: [ReminderDetailView(key: ValueKey('detalle-${r.id}'), reminder: r)],
            ),
    );
  }
}
