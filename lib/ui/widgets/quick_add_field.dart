// Campo de escritura rápida (`.qa` de la maqueta): en la barra de la PC y en
// la pantalla Hoy del celular. Enter o "Enter" entrega la frase; quien lo usa
// la interpreta y abre el editor para revisarla.
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../quick/quick_actions.dart' show kQuickExample;
/// El campo. Entrega la frase escrita, o null si está vacío.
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
            ? 'Escribe una frase, como "$kQuickExample", y pulsa Enter'
            : 'Anota: "$kQuickExample"';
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
      label: 'Crear con esta frase',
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
