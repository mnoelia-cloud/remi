// Escritura rápida: una frase se convierte en un borrador y se abre el editor
// para revisarlo. Nunca guarda solo.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/quick_parse.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../remi_controller.dart';

/// Ejemplo que se muestra en los campos.
const String kQuickExample = 'luz 4000 el 19';

/// Abre el editor con lo que se entendió de [text] (vacío = formulario en blanco).
Future<void> openQuickText(BuildContext context, String text, {ValueChanged<Reminder>? onSaved}) {
  final c = RemiScope.read(context);
  final phrase = text.trim();
  if (phrase.isEmpty) return openEditor(context, onSaved: onSaved);
  return openEditor(context, draft: parseQuick(phrase, c.clock(), people: c.people), onSaved: onSaved);
}

/// Cuadro para anotar (botón (+) del widget): escribir una frase o ir al
/// formulario completo.
Future<void> showQuickEntry(BuildContext context, {ValueChanged<Reminder>? onSaved}) async {
  final c = RemiScope.read(context);
  final text = await showDialog<String>(context: context, builder: (_) => const _QuickEntryDialog());
  // Al bloquear, el cuadro se quita: no se sigue.
  if (text == null || c.isDisposed || !context.mounted) return;
  await openQuickText(context, text, onSaved: onSaved);
}

class _QuickEntryDialog extends StatefulWidget {
  const _QuickEntryDialog();

  @override
  State<_QuickEntryDialog> createState() => _QuickEntryDialogState();
}

class _QuickEntryDialogState extends State<_QuickEntryDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    void go() => Navigator.of(context).pop(_text.text);
    return AlertDialog(
      scrollable: true,
      title: Text('Anotar', style: t.headlineSmall),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _text,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(labelText: 'Escribe una frase', hintText: kQuickExample),
              onSubmitted: (_) => go(),
            ),
            const SizedBox(height: 8),
            Text(
              'Antes de guardar puedes revisarlo.',
              style: t.bodyMedium!.copyWith(color: RemiColors.muted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        TextButton(onPressed: () => Navigator.of(context).pop(''), child: const Text('Formulario completo')),
        FilledButton(onPressed: go, child: const Text('Continuar')),
      ],
    );
  }
}
