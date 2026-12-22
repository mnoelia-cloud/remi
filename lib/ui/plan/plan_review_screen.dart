// Revisar y corregir la tabla leída antes de crear una deuda (o factura sin
// repetición) por cuota. Devuelve los recordatorios creados.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/payment_plan.dart';
import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../format.dart';
import '../money/money_tab.dart' show HideAmountsButton;
import '../money/person_picker.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';
import 'photo_reader.dart';
import 'plan_dialogs.dart';

class PlanReviewScreen extends StatefulWidget {
  const PlanReviewScreen({super.key, required this.photo});

  final PickedPhoto photo;

  @override
  State<PlanReviewScreen> createState() => _PlanReviewScreenState();
}

class _PlanReviewScreenState extends State<PlanReviewScreen> {
  PaymentPlan? _plan;
  String? _readError;
  String? _saveError;
  String? _titleError;
  String? _dayError;
  final _title = TextEditingController(text: 'Préstamo');
  final _day = TextEditingController();
  bool _dayTouched = false;
  ReminderType _type = ReminderType.debo;
  String _currency = 'ARS';
  String? _personId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  /// El lector borra la foto temporal, aunque esta pantalla ya no esté.
  Future<void> _read() async {
    final c = RemiScope.read(context);
    try {
      final plan = await c.photos!.read(widget.photo, now: c.clock());
      if (!mounted || c.isDisposed) return;
      setState(() {
        _plan = plan;
        _day.text = '${plan.proposedDay}';
      });
    } on PhotoReadException catch (e) {
      if (mounted && !c.isDisposed) setState(() => _readError = e.message);
    } catch (_) {
      if (mounted && !c.isDisposed) setState(() => _readError = 'No se pudo leer la foto.');
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _day.dispose();
    super.dispose();
  }

  /// Las filas en orden de cuota, comprobadas de nuevo.
  PaymentPlan _checked(PaymentPlan plan, List<PlanRow> rows) =>
      validatePlan(plan.copyWith(rows: [...rows]..sort((a, b) => a.number.compareTo(b.number))));

  Future<void> _editRow(int? index) async {
    final c = RemiScope.read(context);
    final plan = _plan!;
    final result = await showDialog<RowEdit>(
      context: context,
      builder: (_) => PlanRowDialog(
        row: index == null ? null : plan.rows[index],
        number: plan.rows.isEmpty ? 1 : plan.rows.last.number + 1,
      ),
    );
    if (result == null || !mounted || c.isDisposed) return;
    final rows = [...plan.rows];
    var row = result.row;
    // Sin fecha del préstamo ni año en ninguna fila, se parte de hoy.
    if (row != null && row.month != null && plan.loanDate == null && rows.every((r) => r.year == null)) {
      final now = c.clock();
      row = row.copyWith(year: row.month! >= now.month - 1 ? now.year : now.year + 1);
    }
    if (index != null) rows.removeAt(index);
    if (row != null) rows.add(row);
    setState(() => _plan = _checked(plan, rows));
  }

  Future<void> _editLoan() async {
    final c = RemiScope.read(context);
    final plan = _plan!;
    final result = await showDialog<PaymentPlan>(
      context: context,
      builder: (_) => PlanLoanDialog(plan: plan, now: c.clock()),
    );
    if (result == null || !mounted || c.isDisposed) return;
    setState(() {
      _plan = validatePlan(result);
      if (!_dayTouched && result.loanDate != null) _day.text = '${result.loanDate!.day}';
    });
  }

  List<Reminder> _reminders(int day) {
    final c = RemiScope.read(context);
    return planReminders(
      _plan!,
      type: _type,
      currency: _currency,
      personId: _type.isDebt ? _personId : null,
      title: _title.text,
      day: day,
      newId: newReminderId,
      now: c.clock(),
    );
  }

  Future<void> _create() async {
    final plan = _plan;
    if (plan == null || _saving) return;
    final day = int.tryParse(_day.text.trim());
    setState(() {
      _titleError = _title.text.trim().isEmpty ? 'Escribe un título' : null;
      _dayError = day == null || day < 1 || day > 31 ? 'Un día del 1 al 31' : null;
      _saveError = null;
    });
    if (_titleError != null || _dayError != null) return;
    final c = RemiScope.read(context);
    var reminders = _reminders(day!);
    if (reminders.isEmpty) return;
    final left = plan.rows.length - reminders.length;

    if (plan.hasProblems || left > 0) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('Hay cosas que no cuadran'),
          content: Text([
            if (left > 0) _leftOut(left),
            'Revisa lo marcado en rojo. ¿Crear ${_cuotas(reminders.length)} igual?',
          ].join(' ')),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Seguir revisando')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Crear igual')),
          ],
        ),
      );
      if (sure != true || !mounted || c.isDisposed) return;
    }

    // Cuotas que ya vencieron: se pueden omitir.
    final today = startOfDay(c.clock());
    final upcoming = [for (final r in reminders) if (!r.due.isBefore(today)) r];
    final past = reminders.length - upcoming.length;
    if (past > 0) {
      final omit = await _askPast(past, canOmit: upcoming.isNotEmpty);
      if (omit == null || !mounted || c.isDisposed) return;
      if (omit) reminders = upcoming;
    }

    setState(() => _saving = true);
    try {
      // Todas o ninguna.
      final saved = await c.saveAll(reminders);
      if (!mounted || c.isDisposed) return;
      Navigator.of(context).pop(saved);
    } catch (_) {
      if (!mounted || c.isDisposed) return;
      setState(() {
        _saving = false;
        _saveError = 'No se pudo guardar. Intenta de nuevo.';
      });
    }
  }

  /// true = omitir las vencidas, false = crear todas, null = seguir revisando.
  Future<bool?> _askPast(int past, {required bool canOmit}) => showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Cuotas ya vencidas'),
      content: Text(
        '${past == 1 ? '1 cuota ya venció' : '$past cuotas ya vencieron'} (antes de hoy). '
        '${canOmit ? 'Puedes omitir las vencidas o crearlas todas igual.' : '¿Crear igual?'}',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Seguir revisando')),
        if (canOmit) TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Omitir vencidas')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Crear todas')),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final plan = _plan;
    final ready = plan == null ? 0 : plan.rows.where((r) => r.isComplete).length;

    final Widget body;
    if (_readError != null) {
      body = Padding(padding: const EdgeInsets.all(20), child: Text(_readError!, style: t.bodyLarge));
    } else if (plan == null) {
      body = const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [CircularProgressIndicator(), SizedBox(height: 14), Text('Leyendo la tabla…')],
        ),
      );
    } else {
      body = SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        child: _form(c, t, plan),
      );
    }

    return Scaffold(
      backgroundColor: RemiColors.panel,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Cerrar sin crear',
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    icon: const RemiIcon(RemiGlyph.close),
                  ),
                  const SizedBox(width: 4),
                  Expanded(child: SectionTitle('Revisar el plan', style: t.headlineSmall)),
                  const HideAmountsButton(),
                ],
              ),
            ),
            const Divider(),
            if (_saveError != null)
              Semantics(
                liveRegion: true,
                child: Container(
                  color: RemiColors.redDark,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  child: Text(_saveError!, style: t.bodyMedium),
                ),
              ),
            Expanded(child: body),
            if (plan != null && plan.rows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: _saving || ready == 0 ? null : _create,
                  child: Text('Crear ${_cuotas(ready)}'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _form(RemiController c, TextTheme t, PaymentPlan plan) {
    final muted = t.bodyMedium!.copyWith(color: RemiColors.muted);
    final red = t.bodyMedium!.copyWith(color: RemiColors.redText);
    String money(int? cents) => cents == null ? 'sin leer' : c.moneyLabel(cents, _currency);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Semantics(header: true, child: Text(text, style: muted)),
    );
    Widget choice(String text, bool selected, VoidCallback onTap) => ChoiceChip(
      label: Text(text),
      selected: selected,
      labelStyle: t.labelLarge!.copyWith(color: selected ? RemiColors.onRed : RemiColors.bone),
      onSelected: (_) => onTap(),
    );
    final left = plan.rows.where((r) => !r.isComplete).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (plan.problems.isNotEmpty)
          InfoCard(
            color: RemiColors.redDark,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final p in plan.problems) Text(p, style: t.bodyMedium)],
            ),
          ),
        if (plan.rows.isEmpty)
          const EmptyNote('Prueba con otra foto, con la tabla entera y buena luz.')
        else ...[
          label('Qué es'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final type in const [ReminderType.debo, ReminderType.meDeben, ReminderType.factura])
                choice(type.label, type == _type, () => setState(() => _type = type)),
            ],
          ),
          label('Moneda'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              choice('Pesos (\$)', _currency == 'ARS', () => setState(() => _currency = 'ARS')),
              choice('Dólares (US\$)', _currency == 'USD', () => setState(() => _currency = 'USD')),
            ],
          ),
          if (_type.isDebt) ...[
            label('Persona'),
            PersonPicker(controller: c, selectedId: _personId, onChanged: (id) => setState(() => _personId = id)),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 100,
            decoration: InputDecoration(labelText: 'Título', errorText: _titleError, counterText: ''),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _day,
            keyboardType: TextInputType.number,
            onChanged: (_) => _dayTouched = true,
            decoration: InputDecoration(labelText: 'Día del mes de todas las cuotas', errorText: _dayError),
          ),
          label('Préstamo'),
          InfoCard(
            color: RemiColors.panelHigh,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Monto: ${money(plan.loanCents)}', style: t.bodyLarge),
                Text(
                  'Fecha: ${plan.loanDate == null ? 'sin leer' : shortDate(plan.loanDate!, now: c.clock())}',
                  style: t.bodyLarge,
                ),
                Text('Total de las cuotas: ${money(plan.totalCents)}', style: t.bodyLarge),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: _editLoan,
                    child: const Text('Corregir datos'),
                  ),
                ),
              ],
            ),
          ),
          label('Cuotas (toca una para corregirla)'),
          if (left > 0)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_leftOut(left), style: red)),
        ],
        for (var i = 0; i < plan.rows.length; i++) _rowTile(t, plan.rows[i], i, money),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _editRow(null),
            icon: const RemiIcon(RemiGlyph.plus, size: 18),
            label: const Text('Agregar cuota'),
          ),
        ),
      ],
    );
  }

  Widget _rowTile(TextTheme t, PlanRow r, int index, String Function(int?) money) {
    final bad = r.problems.isNotEmpty;
    final when = r.month == null
        ? 'sin mes'
        : '${monthName(r.month!)}${r.year == null ? '' : ' ${r.year}'}';
    final head = 'Cuota ${r.number} · $when';
    final amount = money(r.installmentCents);
    final detail = 'Capital ${money(r.capitalCents)} · Interés ${money(r.interestCents)}';
    final spoken = amount == kHiddenAmount ? 'monto oculto' : amount;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        container: true,
        button: true,
        label: '$head, $spoken.${bad ? ' Con problemas: ${r.problems.join(', ')}.' : ''} Corregir',
        excludeSemantics: true,
        onTap: () => _editRow(index),
        child: Material(
          color: bad ? RemiColors.redDark : RemiColors.panel2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: bad ? const BorderSide(color: RemiColors.red) : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _editRow(index),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      children: [Text(head, style: t.titleMedium), Text(amount, style: t.titleMedium)],
                    ),
                    Text(detail, style: t.bodyMedium!.copyWith(color: bad ? RemiColors.bone : RemiColors.muted)),
                    for (final p in r.problems)
                      Text(p, style: t.bodyMedium!.copyWith(color: RemiColors.redText, fontWeight: FontWeight.w700)),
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

String _cuotas(int n) => n == 1 ? '1 cuota' : '$n cuotas';

String _leftOut(int n) => n == 1
    ? '1 fila queda fuera: le falta la cuota o el mes.'
    : '$n filas quedan fuera: les falta la cuota o el mes.';
