// Acciones de medicinas con aviso y "Deshacer": tomada, salteada, posponer 10
// minutos y stock. Los avisos no nombran la medicina.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../actions.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';

/// Anota la toma pendiente, o la programada a las [at].
Future<void> recordDose(
  RemiController c,
  ScaffoldMessengerState m,
  Reminder r, {
  bool skip = false,
  DateTime? at,
  bool wide = false,
}) async {
  if (c.isDisposed) return;
  try {
    final entry = await (skip ? c.skipDose(r.id, at: at) : c.takeDose(r.id, at: at));
    if (remiGone(c, m)) return;
    if (entry == null) {
      showRemiSnack(m, 'Esa toma ya estaba anotada', wide: wide);
      return;
    }
    final after = await c.byId(r.id);
    if (remiGone(c, m)) return;
    var text = skip ? 'Toma salteada' : 'Toma anotada';
    if (after != null && after.isActive && after.due != r.due) {
      text = '$text. La próxima: ${whenText(after.due, c.clock())}';
    }
    showRemiSnack(m, text, wide: wide, onUndo: () => remiGuard(c, m, c.undoDose(entry.id), wide: wide));
  } catch (_) {
    if (!remiGone(c, m)) showRemiSnack(m, 'No se pudo anotar. Intenta de nuevo.', wide: wide);
  }
}

/// "Posponer 10 min": desde ahora, o desde la toma si todavía no llegó.
Future<void> snoozeDose(RemiController c, ScaffoldMessengerState m, Reminder r, {bool wide = false}) async {
  if (c.isDisposed) return;
  final now = c.clock();
  final from = r.due.isAfter(now) ? r.due : now;
  final to = DateTime(from.year, from.month, from.day, from.hour, from.minute + 10);
  try {
    await c.postpone(r, to);
    if (remiGone(c, m)) return;
    showRemiSnack(
      m,
      'Pospuesto para ${whenText(to, c.clock())}',
      wide: wide,
      onUndo: () => remiGuard(c, m, c.save(r), wide: wide),
    );
  } catch (_) {
    if (!remiGone(c, m)) showRemiSnack(m, 'No se pudo posponer. Intenta de nuevo.', wide: wide);
  }
}

/// "Cargar stock" ([correct] false) o "Corregir cantidad" (true).
Future<void> changeStock(BuildContext context, Reminder r, {bool correct = false, int? current}) async {
  final c = RemiScope.read(context);
  final m = ScaffoldMessenger.of(context);
  final wide = isWideLayout(context);
  final units = await showDialog<int>(
    context: context,
    builder: (_) => _StockDialog(correct: correct, current: current),
  );
  if (units == null || remiGone(c, m)) return;
  try {
    final entry = await (correct ? c.setStock(r.id, units) : c.addStock(r.id, units));
    if (remiGone(c, m) || entry == null) return;
    showRemiSnack(m, 'Stock actualizado', wide: wide, onUndo: () => remiGuard(c, m, c.undoDose(entry.id), wide: wide));
  } catch (_) {
    if (!remiGone(c, m)) showRemiSnack(m, 'No se pudo guardar el stock.', wide: wide);
  }
}

/// Número de unidades válido para un campo de stock, o null.
int? parseUnits(String text) {
  final t = text.trim();
  if (!RegExp(r'^\d{1,5}$').hasMatch(t)) return null;
  return int.parse(t);
}

class _StockDialog extends StatefulWidget {
  const _StockDialog({required this.correct, this.current});

  final bool correct;
  final int? current;

  @override
  State<_StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<_StockDialog> {
  late final _text = TextEditingController(
    text: widget.correct && widget.current != null ? '${widget.current}' : '',
  );
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _ok() {
    final n = parseUnits(_text.text);
    if (n == null || (!widget.correct && n == 0)) {
      setState(() => _error = widget.correct ? 'Escribe un número (0 o más)' : 'Escribe un número mayor que 0');
      return;
    }
    Navigator.of(context).pop(n);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.correct ? 'Corregir cantidad' : 'Cargar stock', style: t.headlineSmall),
      content: SizedBox(
        width: 340,
        child: TextField(
          controller: _text,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _ok(),
          decoration: InputDecoration(
            labelText: widget.correct ? 'Unidades que quedan' : 'Unidades que compraste',
            errorText: _error,
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(onPressed: _ok, child: const Text('Guardar')),
      ],
    );
  }
}
