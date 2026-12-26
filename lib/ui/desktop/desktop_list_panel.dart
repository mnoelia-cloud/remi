// Panel central de la PC (`.lst` de la maqueta): portada a lo ancho con la
// calavera, título "† | …", cita, grupos con cadenas y el botón rojo (+).
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../art/chains.dart';
import '../art/glyphs.dart';
import '../art/scenes.dart';
import '../views.dart';
import '../widgets/common.dart';
import '../widgets/reminder_row.dart';
import '../money/money_widgets.dart';
import 'desktop_tone.dart';

/// Ancho máximo del contenido de la lista, solo para pantallas ultra anchas.
/// Si sobra lugar, el contenido sigue pegado a la izquierda (nunca centrado);
/// la portada sí va a lo ancho.
const double kListContentMaxWidth = 1700;

/// Margen izquierdo de la lista (`padding: 18px 20px` de la maqueta).
const double _sidePad = 20;

/// Carril de la derecha para el botón (+): ninguna fila pasa por debajo.
const double _fabLane = 84;

class DesktopListPanel extends StatelessWidget {
  const DesktopListPanel({
    super.key,
    required this.content,
    required this.now,
    required this.selectedId,
    required this.onOpen,
    required this.onToggleDone,
    required this.onNew,
    this.coverHeight = 132,
    this.header,
  });

  /// Debajo de la cita (en Hoy: racha y sugerencia).
  final Widget? header;

  final ViewContent content;
  final DateTime now;
  final String? selectedId;
  final void Function(Reminder) onOpen;
  final void Function(Reminder) onToggleDone;
  final VoidCallback onNew;
  final double coverHeight;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: kListGradient),
      child: LayoutBuilder(
        builder: (context, box) {
          // 20 a la izquierda, junto a la separación, y el carril del (+) a la
          // derecha. Solo si el contenido pasa de 1700 se limita, alineado a
          // la izquierda.
          final width = box.maxWidth;
          final room = width - _sidePad - _fabLane;
          const left = _sidePad;
          final right = room > kListContentMaxWidth ? width - _sidePad - kListContentMaxWidth : _fabLane;
          return Stack(
            children: [
              ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  CoverHeader(
                    scene: content.scene,
                    height: coverHeight,
                    badgeLeft: left,
                    fadeTo: RemiColors.listTop,
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(left, 40, right, 0),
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
                        ?header,
                        if (content.totals.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          TotalsStrip(content.totals),
                        ],
                        if (content.isEmpty)
                          const EmptyNote('Nada por aquí. Todo al día.')
                        else
                          ReminderGroups(
                            groups: content.groups,
                            now: now,
                            selectedId: selectedId,
                            onToggleDone: onToggleDone,
                            onOpen: onOpen,
                            countAtEnd: true,
                          ),
                        const SizedBox(height: 26),
                        const ChainOrnament(),
                      ],
                    ),
                  ),
                ],
              ),
              Positioned(
                right: math.max(16, right - _fabLane + 16),
                bottom: 18,
                child: NewReminderFab(onPressed: onNew),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// El calendario en el panel del medio, en lugar de la lista.
class DesktopCalendarPanel extends StatelessWidget {
  const DesktopCalendarPanel({super.key, required this.child, this.coverHeight = 132});

  final Widget child;
  final double coverHeight;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: kListGradient),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          CoverHeader(scene: RemiScene.roof, height: coverHeight, badgeLeft: _sidePad, fadeTo: RemiColors.listTop),
          Padding(
            padding: const EdgeInsets.fromLTRB(_sidePad, 40, _sidePad, 0),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionTitle('Calendario'),
                    const SizedBox(height: 4),
                    QuoteText(viewQuotes[SmartView.programados]!),
                    const SizedBox(height: 10),
                    child,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Botón rojo redondo (`.fab`) con el brillo rojo de la maqueta.
class NewReminderFab extends StatelessWidget {
  const NewReminderFab({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: RemiColors.red.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: FloatingActionButton(
        heroTag: null,
        tooltip: 'Nuevo recordatorio',
        onPressed: onPressed,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        backgroundColor: RemiColors.red,
        foregroundColor: RemiColors.onRed,
        shape: const CircleBorder(),
        child: const RemiIcon(RemiGlyph.plus, size: 24, color: RemiColors.onRed),
      ),
    );
  }
}
