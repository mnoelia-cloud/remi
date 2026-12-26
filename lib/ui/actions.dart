// Acciones sobre un recordatorio con su aviso y "Deshacer": hecho, volver a
// pendiente, borrar, posponer y abrir el editor.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../domain/quick_parse.dart';
import '../theme/tokens.dart';
import 'editor/reminder_editor.dart';
import 'format.dart';
import 'medicine/dose_actions.dart';
import 'remi_controller.dart';
import 'widgets/common.dart';

/// Texto del botón principal del detalle según el tipo.
String primaryActionLabel(ReminderType t) => switch (t) {
  ReminderType.factura || ReminderType.debo => 'Marcar pagado',
  ReminderType.meDeben => 'Me pagó',
  ReminderType.medicina => 'Tomada',
  ReminderType.prestado => 'Me lo devolvieron',
  _ => 'Hecho',
};

enum PostponeOption {
  unaHora('1 hora'),
  estaNoche('Esta noche'),
  manana('Mañana'),
  proximaSemana('La próxima semana');

  const PostponeOption(this.label);

  final String label;
}

/// Nueva fecha al posponer: en 1 hora, hoy a las 20:00, mañana a las 9:00 o el
/// lunes que viene a las 9:00.
DateTime postponeTarget(PostponeOption o, DateTime now) => switch (o) {
  PostponeOption.unaHora => DateTime(now.year, now.month, now.day, now.hour, now.minute + 60),
  PostponeOption.estaNoche => DateTime(now.year, now.month, now.day, 20),
  PostponeOption.manana => DateTime(now.year, now.month, now.day + 1, 9),
  PostponeOption.proximaSemana => DateTime(now.year, now.month, now.day + (8 - now.weekday), 9),
};

/// Opciones que tienen sentido ahora ("Esta noche" solo antes de las 20:00).
List<PostponeOption> postponeOptions(DateTime now) => [
  for (final o in PostponeOption.values)
    if (o != PostponeOption.estaNoche || now.hour < 20) o,
];

/// "hoy 10:15", "dom 13 dic · 09:00".
String whenText(DateTime t, DateTime now) =>
    dayDiff(now, t) == 0 ? 'hoy ${hm(t)}' : '${shortDate(t, now: now)} · ${hm(t)}';

/// Aviso abajo con "Deshacer" opcional; se va solo a los 5 segundos.
///
/// Si el texto lleva un monto, se pasa [controller] y [live], que lo vuelve a
/// escribir cada vez que cambia el controlador: si se cierra el ojito con el
/// aviso a la vista, el monto pasa a "••••".
void showRemiSnack(
  ScaffoldMessengerState m,
  String text, {
  VoidCallback? onUndo,
  bool wide = false,
  RemiController? controller,
  String Function()? live,
}) {
  m.hideCurrentSnackBar();
  final c = controller;
  var last = text;
  final Widget content = c == null || live == null
      ? Text(text)
      : ListenableBuilder(
          listenable: c,
          // Tras bloquear (controlador desmontado) queda el último texto.
          builder: (context, _) {
            if (!c.isDisposed) last = live();
            return Text(last);
          },
        );
  m.showSnackBar(
    SnackBar(
      content: content,
      duration: const Duration(seconds: 5),
      persist: false,
      width: wide ? 460 : null,
      action: onUndo == null ? null : SnackBarAction(label: 'Deshacer', onPressed: onUndo),
    ),
  );
}

/// Después de un `await`: si se bloqueó Remi (el controlador se desmontó) o ya
/// no hay dónde mostrar avisos, no se sigue (ni avisos, ni más escrituras).
bool _gone(RemiController c, ScaffoldMessengerState m) => c.isDisposed || !m.mounted;

/// Para otras acciones (pagos, personas): ver [_gone].
bool remiGone(RemiController c, ScaffoldMessengerState m) => _gone(c, m);

/// Para el "Deshacer" de otras acciones: si falla, avisa sin romper nada.
void remiGuard(RemiController c, ScaffoldMessengerState m, Future<Object?> f, {bool wide = false}) =>
    _guard(c, m, f, wide: wide);

void _guard(RemiController c, ScaffoldMessengerState m, Future<Object?> f, {bool wide = false}) {
  unawaited(
    f.then<void>(
      (_) {},
      onError: (Object _) {
        if (!_gone(c, m)) showRemiSnack(m, 'No se pudo deshacer. Intenta de nuevo.', wide: wide);
      },
    ),
  );
}

/// Marca como hecho. Si se repite, avisa del siguiente. "Deshacer" lo revierte.
Future<void> completeReminder(RemiController c, ScaffoldMessengerState m, Reminder r, {bool wide = false}) async {
  if (c.isDisposed) return;
  // En una medicina "Hecho" es "Tomada": se deshace esa toma, no otra.
  if (r.type == ReminderType.medicina && c.hasMedicines) return recordDose(c, m, r, wide: wide);
  try {
    final next = await c.complete(r);
    if (_gone(c, m)) return;
    final String text;
    if (next == null) {
      text = r.type == ReminderType.factura ? 'Pagado' : 'Marcado como hecho';
    } else if (r.type == ReminderType.factura) {
      text = 'Pagado. Ya creé la de ${monthName(next.due.month)}';
    } else {
      text = 'Hecho. El siguiente: ${shortDate(next.due, now: c.clock())}';
    }
    showRemiSnack(
      m,
      text,
      wide: wide,
      onUndo: () => _guard(c, m, c.undoComplete(r.id, createdNextId: next?.id), wide: wide),
    );
  } catch (_) {
    if (!_gone(c, m)) showRemiSnack(m, 'No se pudo marcar. Intenta de nuevo.', wide: wide);
  }
}

/// Vuelve a pendiente algo hecho.
Future<void> reopenReminder(RemiController c, ScaffoldMessengerState m, Reminder r, {bool wide = false}) async {
  if (c.isDisposed) return;
  try {
    await c.undoComplete(r.id);
    if (_gone(c, m)) return;
    showRemiSnack(m, 'Vuelve a estar pendiente', wide: wide);
  } catch (_) {
    if (!_gone(c, m)) showRemiSnack(m, 'No se pudo cambiar. Intenta de nuevo.', wide: wide);
  }
}

/// Borra (borrado lógico) con "Deshacer".
Future<void> deleteReminder(RemiController c, ScaffoldMessengerState m, Reminder r, {bool wide = false}) async {
  if (c.isDisposed) return;
  try {
    await c.delete(r);
    if (_gone(c, m)) return;
    showRemiSnack(m, 'Borrado', wide: wide, onUndo: () => _guard(c, m, c.restore(r), wide: wide));
  } catch (_) {
    if (!_gone(c, m)) showRemiSnack(m, 'No se pudo borrar. Intenta de nuevo.', wide: wide);
  }
}

/// Pregunta a cuándo posponer y lo guarda, con "Deshacer".
///
/// Solo se mueve esta repetición (el dominio guarda el ancla de la serie).
/// "Deshacer" vuelve a guardar [r] tal como estaba, con su ancla si tenía.
Future<void> postponeReminder(BuildContext context, Reminder r) async {
  final c = RemiScope.read(context);
  final m = ScaffoldMessenger.of(context);
  final wide = isWideLayout(context);
  final option = await choosePostpone(context, c.clock());
  // null = se cerró sin elegir (o se quitó la hoja al bloquear): no se hace nada.
  if (option == null || _gone(c, m)) return;
  final to = postponeTarget(option, c.clock());
  try {
    await c.postpone(r, to);
    if (_gone(c, m)) return;
    showRemiSnack(
      m,
      'Pospuesto para ${whenText(to, c.clock())}',
      wide: wide,
      onUndo: () => _guard(c, m, c.save(r), wide: wide),
    );
  } catch (_) {
    if (!_gone(c, m)) showRemiSnack(m, 'No se pudo posponer. Intenta de nuevo.', wide: wide);
  }
}

/// Menú de "Posponer": hoja inferior en el celular, cuadro de diálogo en la PC.
Future<PostponeOption?> choosePostpone(BuildContext context, DateTime now) {
  Widget list(BuildContext ctx) => _PostponeList(now: now, onPick: (o) => Navigator.of(ctx).pop(o));
  if (isWideLayout(context)) {
    return showDialog<PostponeOption>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: list(ctx),
        ),
      ),
    );
  }
  return showModalBottomSheet<PostponeOption>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(child: list(ctx)),
  );
}

class _PostponeList extends StatelessWidget {
  const _PostponeList({required this.now, required this.onPick});

  final DateTime now;
  final ValueChanged<PostponeOption> onPick;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SectionTitle('Posponer', style: t.headlineSmall),
          ),
          for (final o in postponeOptions(now))
            ListTile(
              minTileHeight: 56,
              title: Text(o.label, style: t.titleMedium),
              trailing: Text(
                whenText(postponeTarget(o, now), now),
                style: t.bodyMedium!.copyWith(color: RemiColors.muted),
              ),
              onTap: () => onPick(o),
            ),
        ],
      ),
    );
  }
}

/// Abre el editor (nuevo o existente) y muestra el aviso que corresponde.
Future<void> openEditor(
  BuildContext context, {
  Reminder? existing,
  ReminderType? initialType,
  String? initialTitle,
  QuickEntry? draft,
  DateTime? initialDay,
  ValueChanged<Reminder>? onSaved,
}) async {
  final c = RemiScope.read(context);
  final m = ScaffoldMessenger.of(context);
  final wide = isWideLayout(context);
  final outcome = await showReminderEditor(
    context,
    c,
    existing: existing,
    initialType: initialType,
    initialTitle: initialTitle,
    draft: draft,
    initialDay: initialDay,
  );
  // null = se cerró sin guardar (o se quitó al bloquear). Si se bloqueó, nada más.
  if (outcome == null || _gone(c, m)) return;
  switch (outcome) {
    case EditorSaved(:final reminder, :final created):
      onSaved?.call(reminder);
      final now = c.clock();
      final when = reminder.allDay ? shortDate(reminder.due, now: now) : whenText(reminder.due, now);
      showRemiSnack(m, created ? 'Guardado para $when' : 'Cambios guardados', wide: wide);
    case EditorDeleteRequested(:final reminder):
      await deleteReminder(c, m, reminder, wide: wide);
  }
}
