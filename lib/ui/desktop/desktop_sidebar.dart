// Barra lateral de la PC (`.side` de la maqueta): tarjetas inteligentes, dos
// imágenes, "Mis listas", Personas y el estado de seguridad. Todo se desplaza junto: con
// poca altura el estado queda al final, sin tapar nada.
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../art/scenes.dart';
import '../format.dart';
import '../remi_controller.dart';
import '../views.dart';
import 'desktop_tone.dart';

class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({
    super.key,
    required this.view,
    required this.now,
    required this.onView,
    this.compact = false,
    this.pictureHeight = 88,
    this.onPeople,
    this.onSync,
    this.onReview,
    this.onCalendar,
    this.calendarSelected = false,
  });

  /// Abre el calendario. Null = sin el botón.
  final VoidCallback? onCalendar;

  /// Se está viendo el calendario: ninguna tarjeta ni lista queda marcada.
  final bool calendarSelected;

  /// Abre la Revisión. Null = sin el botón.
  final VoidCallback? onReview;

  final HomeView view;
  final DateTime now;
  final ValueChanged<HomeView> onView;

  /// Ventana mediana: tarjetas en una columna, sin imágenes.
  final bool compact;

  /// Alto de las dos imágenes (0 = sin imágenes, en pantallas bajas).
  final double pictureHeight;

  /// Abre Personas. Null = sin el botón (no hay Dinero).
  final VoidCallback? onPeople;

  /// Abre Sincronización y respaldo. Null = sin el botón.
  final VoidCallback? onSync;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final smart = SmartView.values;

    Widget tile(SmartView v) {
      final count = tileCount(v, c.all, now, payments: c.payments, fmt: c.moneyLabel);
      // Con el ojito cerrado tampoco se dice si hay dólares.
      final extra = c.hideAmounts ? null : tileExtra(v, c.all, now, payments: c.payments);
      final selected = !calendarSelected && view.smart == v;
      void tap() => onView(HomeView.smart(v));
      return compact
          ? _CompactTile(view: v, count: count, extra: extra, selected: selected, onTap: tap)
          : _Tile(view: v, count: count, extra: extra, selected: selected, onTap: tap);
    }

    final top = <Widget>[
      if (compact) ...[
        for (final v in smart) Padding(padding: const EdgeInsets.only(bottom: 6), child: tile(v)),
        if (onCalendar != null)
          _PeopleButton(
            onTap: onCalendar!,
            label: 'Calendario',
            glyph: RemiGlyph.calendar,
            selected: calendarSelected,
          ),
      ] else ...[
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
        // El calendario ocupa el lugar de la segunda imagen: así la barra no
        // crece y el estado de seguridad sigue a la vista.
        if (pictureHeight > 0) ...[
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(child: _SmallPicture(RemiScene.wall, height: pictureHeight)),
              const SizedBox(width: 8),
              Expanded(
                child: onCalendar == null
                    ? _SmallPicture(RemiScene.alley, height: pictureHeight)
                    : _CalendarPicture(height: pictureHeight, selected: calendarSelected, onTap: onCalendar!),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ] else if (onCalendar != null) ...[
          _PeopleButton(
            onTap: onCalendar!,
            label: 'Calendario',
            glyph: RemiGlyph.calendar,
            selected: calendarSelected,
          ),
          const SizedBox(height: 8),
        ],
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
        child: Semantics(
          header: true,
          child: Text(
            'Mis listas',
            style: t.labelMedium!.copyWith(fontSize: 14, color: RemiColors.muted, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      for (final l in listsFor(c.all))
        _ListButton(info: l, selected: !calendarSelected && view.list == l.name,onTap: () => onView(HomeView.list(l.name))),
      if (onPeople != null) ...[
        const SizedBox(height: 6),
        _PeopleButton(onTap: onPeople!),
      ],
      if (onSync != null) ...[
        const SizedBox(height: 6),
        _PeopleButton(onTap: onSync!, label: 'Sincronización y respaldo', glyph: RemiGlyph.wifi),
      ],
      if (onReview != null) ...[
        const SizedBox(height: 6),
        _PeopleButton(onTap: onReview!, label: 'Revisión', glyph: RemiGlyph.task),
      ],
    ];

    return DecoratedBox(
      decoration: const BoxDecoration(gradient: kPanelGradient),
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            // Sin lista perezosa: son pocas piezas y siempre existen todas.
            sliver: SliverToBoxAdapter(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: top),
            ),
          ),
          // Abajo si sobra lugar; al final de la lista si no (nunca encima).
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Align(alignment: Alignment.bottomCenter, child: _SecurityStatus()),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta inteligente (`.tile`): icono arriba a la izquierda, número arriba a
/// la derecha y la etiqueta abajo, en una línea (se achica si no entra).
class _Tile extends StatelessWidget {
  const _Tile({required this.view, required this.count, this.extra, required this.selected, required this.onTap});

  final SmartView view;
  final String count;
  final String? extra;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final fg = selected ? RemiColors.onRed : RemiColors.bone;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: _tileLabel(view, count, extra),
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
                            child: _CountText(count, extra, style: t.displaySmall!.copyWith(fontSize: 28, height: 1, color: fg)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      view.label,
                      maxLines: 1,
                      softWrap: false,
                      style: t.labelMedium!.copyWith(fontSize: 14, color: fg),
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

/// Tarjeta inteligente en una fila (ventana mediana): icono, etiqueta y número.
class _CompactTile extends StatelessWidget {
  const _CompactTile({required this.view, required this.count, this.extra, required this.selected, required this.onTap});

  final SmartView view;
  final String count;
  final String? extra;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final fg = selected ? RemiColors.onRed : RemiColors.bone;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: _tileLabel(view, count, extra),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? RemiColors.red : RemiColors.panel2,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  RemiIcon(view.glyph, size: 18, color: selected ? RemiColors.onRed : RemiColors.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        view.label,
                        maxLines: 1,
                        softWrap: false,
                        style: t.labelMedium!.copyWith(fontSize: 14, color: fg),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _CountText(count, extra, style: t.displaySmall!.copyWith(fontSize: 22, height: 1, color: fg)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _tileLabel(SmartView v, String count, String? extra) {
  final value = count == kHiddenAmount ? 'monto oculto' : count;
  return '${v.label}: $value${extra == null ? '' : ', más dólares'}';
}

/// El número de la tarjeta y, si hace falta, "+ US$" más chico.
class _CountText extends StatelessWidget {
  const _CountText(this.count, this.extra, {required this.style});

  final String count;
  final String? extra;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: count,
        children: [
          if (extra != null) TextSpan(text: ' $extra', style: TextStyle(fontSize: style.fontSize! * 0.6)),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      style: style,
    );
  }
}

/// Botón de la barra lateral ("Personas", "Sincronización y respaldo").
class _PeopleButton extends StatelessWidget {
  const _PeopleButton({
    required this.onTap,
    this.label = 'Personas',
    this.glyph = RemiGlyph.person,
    this.selected = false,
  });

  final bool selected;

  final VoidCallback onTap;
  final String label;
  final RemiGlyph glyph;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? RemiColors.panel2 : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: RemiColors.panelHigh,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  RemiIcon(glyph, size: 18, color: RemiColors.muted),
                  const SizedBox(width: 10),
                  Expanded(child: Text(label, style: t.bodyLarge!.copyWith(fontWeight: FontWeight.w500))),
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
  const _SmallPicture(this.scene, {required this.height});

  final RemiScene scene;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: RemiColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: SceneArt(scene),
    );
  }
}

/// Entrada al calendario sobre una escena, del tamaño de las imágenes.
class _CalendarPicture extends StatelessWidget {
  const _CalendarPicture({required this.height, required this.selected, required this.onTap});

  final double height;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: 'Calendario',
      excludeSemantics: true,
      onTap: onTap,
      child: Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8)),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? RemiColors.red : RemiColors.line, width: selected ? 2 : 1),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const SceneArt(RemiScene.alley),
            Material(
              color: RemiColors.bg.withValues(alpha: 0.55),
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const RemiIcon(RemiGlyph.calendar, size: 18, color: RemiColors.bone),
                          const SizedBox(width: 6),
                          Text('Calendario', style: Theme.of(context).textTheme.labelLarge),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Una lista (`.li`): cuadradito de color, nombre y cuántos pendientes.
class _ListButton extends StatelessWidget {
  const _ListButton({required this.info, required this.selected, required this.onTap});

  final ListInfo info;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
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
            hoverColor: RemiColors.panelHigh,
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
                    Expanded(
                      child: Text(
                        info.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodyLarge!.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text('${info.pending}', style: t.bodyMedium!.copyWith(fontSize: 14, color: RemiColors.muted)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Estado de seguridad (`.stat`), con una línea arriba.
class _SecurityStatus extends StatelessWidget {
  const _SecurityStatus();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall!.copyWith(color: RemiColors.muted);
    // Dos renglones fijos (qué y cómo), así no se parte en cualquier palabra.
    Widget line(RemiGlyph g, String title, String detail) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: RemiIcon(g, size: 16, color: RemiColors.bone),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: title, style: const TextStyle(color: RemiColors.bone)),
                  TextSpan(text: '\n$detail'),
                ],
              ),
              style: style,
            ),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: RemiColors.line))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line(RemiGlyph.lock, 'Cifrado AES-256', 'Se bloquea solo al no usarlo'),
          line(RemiGlyph.wifi, 'Sincronización con el S25', 'A mano, por el Wi-Fi de casa'),
        ],
      ),
    );
  }
}
