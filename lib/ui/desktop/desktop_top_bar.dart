// Barra superior de la PC (`.wbar` de la maqueta): la calavera roja y "Remi" a
// la izquierda, el campo para un recordatorio nuevo en el centro y, a la
// derecha, el ojito de los montos y el candado. En una ventana muy angosta, además, el botón del menú.
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../art/skull.dart';

class DesktopTopBar extends StatelessWidget {
  const DesktopTopBar({
    super.key,
    required this.onQuickAdd,
    this.onLock,
    this.onMenu,
    this.amountsHidden,
    this.onToggleAmounts,
  });

  /// Enter en el campo (o tocar "Enter"): el título escrito, o null si está vacío.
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

/// Campo de la barra (`.qa` de la maqueta). Enter o "Enter" abre el editor de
/// siempre con el título escrito; no interpreta nada más.
class QuickAddField extends StatefulWidget {
  const QuickAddField({super.key, required this.onSubmit});

  final ValueChanged<String?> onSubmit;

  @override
  State<QuickAddField> createState() => _QuickAddFieldState();
}

class _QuickAddFieldState extends State<QuickAddField> {
  final _text = TextEditingController();
  final _focus = FocusNode(debugLabel: 'nuevo recordatorio');

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _text.text.trim();
    _text.clear();
    _focus.unfocus();
    widget.onSubmit(title.isEmpty ? null : title);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, box) {
        final hint = box.maxWidth >= 470
            ? 'Nuevo recordatorio: escribe el título y pulsa Enter'
            : 'Nuevo recordatorio: título y Enter';
        return Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            color: RemiColors.bg,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: _focus.hasFocus ? RemiColors.red : RemiColors.line),
          ),
          child: Row(
            children: [
              const RemiIcon(RemiGlyph.search, size: 18, color: RemiColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 1,
                  style: t.bodyLarge!.copyWith(fontSize: 16),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintMaxLines: 1,
                    hintStyle: t.bodyLarge!.copyWith(fontSize: 16, color: RemiColors.hint),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isCollapsed: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ),
              _EnterKey(onPressed: _submit),
            ],
          ),
        );
      },
    );
  }
}

/// La tecla "Enter" del campo (`.kbd`): se ve chica, pero se toca en 48 dp.
class _EnterKey extends StatelessWidget {
  const _EnterKey({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Crear con este título',
      excludeSemantics: true,
      onTap: onPressed,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: RemiColors.panelHigh,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: RemiColors.line),
                ),
                child: Text(
                  'Enter',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: RemiColors.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
