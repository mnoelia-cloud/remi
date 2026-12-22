// Barra superior de la PC (`.wbar` de la maqueta): la calavera roja y "Remi" a
// la izquierda, el campo para un recordatorio nuevo en el centro y, a la
// derecha, el ojito de los montos y el candado. En una ventana muy angosta, además, el botón del menú.
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../art/skull.dart';
import '../widgets/quick_add_field.dart';

export '../widgets/quick_add_field.dart';

class DesktopTopBar extends StatelessWidget {
  const DesktopTopBar({
    super.key,
    required this.onQuickAdd,
    this.onLock,
    this.onMenu,
    this.amountsHidden,
    this.onToggleAmounts,
  });

  /// Enter en el campo (o tocar "Enter"): la frase escrita, o null si está vacío.
  final ValueChanged<String?> onQuickAdd;

  /// Bloquear ahora. Null = sin candado.
  final VoidCallback? onLock;

  /// Abre la barra lateral (solo en ventanas muy angostas).
  final VoidCallback? onMenu;

  /// Ojito: si los montos están ocultos. Null = sin botón (no hay Dinero).
  final bool? amountsHidden;
  final VoidCallback? onToggleAmounts;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // En ventanas muy angostas solo queda la calavera.
        final showName = box.maxWidth >= 560;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [RemiColors.barTop, RemiColors.barBottom],
            ),
            border: Border(bottom: BorderSide(color: RemiColors.line)),
          ),
          child: Row(
            children: [
              if (onMenu != null) ...[
                _BarButton(tooltip: 'Menú', glyph: RemiGlyph.list, onPressed: onMenu!),
                const SizedBox(width: 10),
              ],
              _Brand(showName: showName),
              const SizedBox(width: 12),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: QuickAddField(onSubmit: onQuickAdd),
                  ),
                ),
              ),
              if (amountsHidden != null && onToggleAmounts != null) ...[
                const SizedBox(width: 12),
                _BarButton(
                  tooltip: amountsHidden! ? 'Mostrar montos' : 'Ocultar montos',
                  glyph: amountsHidden! ? RemiGlyph.eyeOff : RemiGlyph.eye,
                  onPressed: onToggleAmounts!,
                ),
              ],
              if (onLock != null) ...[
                const SizedBox(width: 8),
                _BarButton(tooltip: 'Bloquear Remi', glyph: RemiGlyph.lock, onPressed: onLock!),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.showName});

  final bool showName;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      header: true,
      label: 'Remi',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SkullMark(width: 24),
          if (showName) ...[
            const SizedBox(width: 8),
            Text('Remi', style: t.displaySmall!.copyWith(fontSize: 27, height: 1, letterSpacing: 1.35)),
          ],
        ],
      ),
    );
  }
}

/// Botón cuadrado de la barra (`.ib` de la maqueta): 48 dp para tocarlo bien.
class _BarButton extends StatelessWidget {
  const _BarButton({required this.tooltip, required this.glyph, required this.onPressed});

  final String tooltip;
  final RemiGlyph glyph;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: RemiIcon(glyph),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: RemiColors.panelHigh,
        foregroundColor: RemiColors.bone,
        side: const BorderSide(color: RemiColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}
