// Acciones de Dinero: registrar y borrar pagos (con "Deshacer") y el mensaje
// para cobrar en tres tonos, que se manda por WhatsApp o SMS o se copia.
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/money.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/glyphs.dart';
import '../format.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';
import 'contact_links.dart';

/// Pide el monto, la fecha y una nota, y registra el pago con "Deshacer".
/// Si el pago deja el saldo en cero, la deuda se completa sola.
Future<void> registerPayment(BuildContext context, Reminder r) async {
  final c = RemiScope.read(context);
  final m = ScaffoldMessenger.of(context);
  final wide = isWideLayout(context);
  final payment = await showDialog<Payment>(
    context: context,
    builder: (_) => PaymentDialog(reminder: r, balanceCents: c.amountFor(r) ?? 0, controller: c),
  );
  if (payment == null || remiGone(c, m)) return;
  try {
    final result = await c.addPayment(payment);
    if (result == null || remiGone(c, m)) return;
    // El monto se vuelve a escribir si cambia el ojito con el aviso a la vista.
    String text() => result.completed
        ? (r.type == ReminderType.meDeben ? 'Pago registrado. Ya no te debe nada' : 'Pago registrado. Deuda saldada')
        : 'Pago de ${c.moneyLabel(payment.amountCents, r.currency)} registrado';
    showRemiSnack(
      m,
      text(),
      controller: c,
      live: text,
      wide: wide,
      onUndo: () => remiGuard(c, m, c.deletePayment(result.payment.id), wide: wide),
    );
  } catch (_) {
    if (!remiGone(c, m)) showRemiSnack(m, 'No se pudo registrar el pago. Intenta de nuevo.', wide: wide);
  }
}

/// Borra un pago del historial; "Deshacer" lo vuelve a registrar igual.
Future<void> deletePaymentWithUndo(BuildContext context, Reminder r, Payment p) async {
  final c = RemiScope.read(context);
  final m = ScaffoldMessenger.of(context);
  final wide = isWideLayout(context);
  try {
    await c.deletePayment(p.id);
    if (remiGone(c, m)) return;
    showRemiSnack(
      m,
      'Pago borrado',
      wide: wide,
      onUndo: () => remiGuard(
        c,
        m,
        c.addPayment(Payment(
          id: newReminderId(),
          reminderId: p.reminderId,
          amountCents: p.amountCents,
          date: p.date,
          note: p.note,
        )),
        wide: wide,
      ),
    );
  } catch (_) {
    if (!remiGone(c, m)) showRemiSnack(m, 'No se pudo borrar el pago. Intenta de nuevo.', wide: wide);
  }
}

/// Cuadro para registrar un pago: monto (con el saldo como sugerencia), fecha
/// (hoy) y nota opcional. Devuelve el pago, o null si se cancela.
class PaymentDialog extends StatefulWidget {
  const PaymentDialog({super.key, required this.reminder, required this.balanceCents, required this.controller});

  final Reminder reminder;
  final int balanceCents;
  final RemiController controller;

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late DateTime _day;
  String? _error;

  @override
  void initState() {
    super.initState();
    _day = startOfDay(widget.controller.clock());
    // Con el ojito cerrado no se escribe el saldo (sería mostrarlo).
    if (widget.balanceCents > 0 && !widget.controller.hideAmounts) {
      _amount.text = moneyInputText(widget.balanceCents);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Fecha del pago',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (picked != null && mounted) setState(() => _day = startOfDay(picked));
  }

  void _save() {
    final cents = parseMoneyCents(_amount.text);
    if (cents == null) {
      setState(() => _error = 'Escribe un monto válido, por ejemplo 1.234,50');
      return;
    }
    final now = widget.controller.clock();
    final date = dayDiff(now, _day) == 0 ? now : _day;
    Navigator.of(context).pop(Payment(
      id: newReminderId(),
      reminderId: widget.reminder.id,
      amountCents: cents,
      date: date,
      note: _note.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = widget.reminder;
    final now = widget.controller.clock();
    final balance = widget.controller.moneyLabel(widget.balanceCents, r.currency);
    return AlertDialog(
      title: Text('Registrar pago', style: t.headlineSmall),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${r.title} · saldo $balance', style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
              const SizedBox(height: 14),
              TextField(
                controller: _amount,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Monto del pago',
                  prefixText: '${currencySymbol(r.currency)} ',
                  hintText: '0,00',
                  errorText: _error,
                ),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 8),
              Semantics(
                container: true,
                button: true,
                label: 'Fecha: ${longDate(_day, now: now)}. Cambiar',
                excludeSemantics: true,
                onTap: _pickDay,
                child: InkWell(
                  onTap: _pickDay,
                  borderRadius: BorderRadius.circular(8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        const RemiIcon(RemiGlyph.calendar, size: 20, color: RemiColors.muted),
                        const SizedBox(width: 12),
                        Text('Fecha', style: t.bodyLarge!.copyWith(color: RemiColors.muted)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            dayDiff(now, _day) == 0 ? 'Hoy' : capitalize(longDate(_day, now: now)),
                            textAlign: TextAlign.end,
                            style: t.titleMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Nota (opcional)', hintText: 'Transferencia'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}

/// Abre el mensaje para cobrar una deuda ("Me deben"): cuadro en la PC, hoja
/// inferior en el celular.
Future<void> showDebtMessage(BuildContext context, Reminder r) {
  final c = RemiScope.read(context);
  Widget sheet(BuildContext ctx) => RemiScope(controller: c, child: DebtMessageSheet(reminder: r));
  if (isWideLayout(context)) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: sheet(ctx)),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SafeArea(child: sheet(ctx)),
    ),
  );
}

/// Nombre para el saludo: el de la persona, o "" si no tiene (el dominio usa
/// entonces "che" o "señoría"). El título no sirve: "Me deben la cena".
String greetingName(Person? person) => person?.name.trim() ?? '';

String toneLabel(MessageTone tone) => switch (tone) {
  MessageTone.amable => 'Amable',
  MessageTone.furioso => 'Furioso (de juego)',
  MessageTone.aristocratico => 'Aristocrático',
};

/// Tres tonos, vista previa que se puede cambiar y los botones para mandarlo.
class DebtMessageSheet extends StatefulWidget {
  const DebtMessageSheet({super.key, required this.reminder});

  final Reminder reminder;

  @override
  State<DebtMessageSheet> createState() => _DebtMessageSheetState();
}

class _DebtMessageSheetState extends State<DebtMessageSheet> {
  MessageTone _tone = MessageTone.amable;

  /// Variante elegida con "Otra versión"; null = la del día.
  int? _variant;
  final _text = TextEditingController();
  String? _note;
  bool _started = false;

  /// Con el ojito cerrado la vista previa (que lleva el monto) va tapada
  /// hasta tocar "Mostrar mensaje".
  bool _revealed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _text.text = _message(RemiScope.read(context));
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String _message(RemiController c, {int? variant}) {
    final r = widget.reminder;
    return debtMessage(
      tone: _tone,
      personName: greetingName(c.personById(r.personId)),
      balanceCents: c.amountFor(r) ?? 0,
      currency: r.currency,
      due: r.due,
      now: c.clock(),
      variant: variant,
    );
  }

  void _setTone(MessageTone tone) {
    final c = RemiScope.read(context);
    setState(() {
      _tone = tone;
      _variant = null;
      _text.text = _message(c);
      _note = null;
    });
  }

  /// Otra de las variantes del tono (distinta de la que se ve).
  void _another() {
    final c = RemiScope.read(context);
    final n = debtMessageVariants(_tone);
    var v = _variant ?? 0;
    for (var i = 0; i < n; i++) {
      v = (v + 1) % n;
      final text = _message(c, variant: v);
      if (text != _text.text) {
        setState(() {
          _variant = v;
          _text.text = text;
          _note = null;
        });
        return;
      }
    }
  }

  String get _phone => normalizePhone(RemiScope.read(context).personById(widget.reminder.personId)?.phone ?? '');

  Future<void> _send(String app, Uri Function(String phone, String text) link) async {
    final c = RemiScope.read(context);
    final phone = _phone;
    if (phone.isEmpty) {
      setState(() => _note = 'No hay un teléfono guardado. Copia el mensaje o agrega el teléfono en Personas.');
      return;
    }
    final open = c.openUrl;
    final uri = link(phone, _text.text);
    // Aunque el abridor venga de afuera, solo WhatsApp o SMS: nunca la web.
    final ok = open != null && isContactLink(uri) && await open(uri);
    if (!mounted || c.isDisposed) return;
    setState(() {
      _note = ok
          ? 'Se abrió $app con el mensaje. Tú decides si lo envías.'
          : 'No se pudo abrir $app. Copia el mensaje y pégalo en el chat.';
    });
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: _text.text));
      if (mounted) setState(() => _note = 'Mensaje copiado.');
    } catch (_) {
      if (mounted) setState(() => _note = 'No se pudo copiar. Selecciona el texto y cópialo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final name = greetingName(c.personById(widget.reminder.personId));
    final covered = c.hideAmounts && !_revealed;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: SectionTitle(name.isEmpty ? 'Mensaje' : 'Mensaje para $name', style: t.headlineSmall),
              ),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.of(context).pop(),
                icon: const RemiIcon(RemiGlyph.close),
              ),
            ],
          ),
          if (name.isEmpty)
            Text(widget.reminder.title, style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tone in MessageTone.values)
                ChoiceChip(
                  label: Text(toneLabel(tone)),
                  selected: tone == _tone,
                  labelStyle: t.labelLarge!.copyWith(color: tone == _tone ? RemiColors.onRed : RemiColors.bone),
                  onSelected: (_) => _setTone(tone),
                ),
              TextButton.icon(
                onPressed: _another,
                icon: const RemiIcon(RemiGlyph.repeat, size: 18),
                label: const Text('Otra versión'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (covered)
            _CoveredMessage(onReveal: () => setState(() => _revealed = true))
          else
            TextField(
              controller: _text,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Mensaje',
                helperText: 'Puedes cambiarlo antes de mandarlo.',
                alignLabelWithHint: true,
              ),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _send('WhatsApp', whatsappUri),
                icon: const RemiIcon(RemiGlyph.chat, size: 18, color: RemiColors.onRed),
                label: const Text('WhatsApp'),
              ),
              if (smsAvailable())
                OutlinedButton(onPressed: () => _send('los mensajes', smsUri), child: const Text('SMS')),
              OutlinedButton.icon(
                onPressed: _copy,
                icon: const RemiIcon(RemiGlyph.copy, size: 18),
                label: const Text('Copiar'),
              ),
            ],
          ),
          if (_note != null) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(_note!, style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
            ),
          ],
        ],
      ),
    );
  }
}

/// La vista previa tapada (ojito cerrado): no se ve el texto ni el monto, pero
/// WhatsApp, SMS y Copiar mandan el mensaje de verdad.
class _CoveredMessage extends StatelessWidget {
  const _CoveredMessage({required this.onReveal});

  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 104),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: RemiColors.panel2,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: RemiColors.line),
      ),
      child: Row(
        children: [
          const RemiIcon(RemiGlyph.eyeOff, size: 20, color: RemiColors.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Mensaje oculto', style: t.titleMedium),
                Text(
                  'Lleva el monto y los montos están ocultos.',
                  style: t.bodyMedium!.copyWith(color: RemiColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(onPressed: onReveal, child: const Text('Mostrar mensaje')),
        ],
      ),
    );
  }
}
