// Cuadros para corregir una fila del plan de pagos o los datos del préstamo.
// Son los campos que se están escribiendo: se ven aunque el ojito esté cerrado.
import 'package:material_ui/material_ui.dart';

import '../../domain/payment_plan.dart';
import '../../theme/tokens.dart';
import '../format.dart';

/// [row] null = quitar la fila.
class RowEdit {
  const RowEdit(this.row);

  final PlanRow? row;
}

final RegExp _zero = RegExp(r'^0+([.,]0{1,2})?$');

/// Vacío = sin dato; "0" vale; null en [ok] = no es un número.
({bool ok, int? cents}) _amount(String text) {
  final s = text.trim();
  if (s.isEmpty) return (ok: true, cents: null);
  if (_zero.hasMatch(s)) return (ok: true, cents: 0);
  final cents = parseMoneyCents(s);
  return (ok: cents != null, cents: cents);
}

TextEditingController _moneyController(int? cents) =>
    TextEditingController(text: cents == null ? '' : moneyInputText(cents));

Widget _moneyField(TextEditingController controller, String label, String? error) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: TextField(
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label, errorText: error),
  ),
);

const String _badAmount = 'Escribe un monto, como 1.234,50';

class PlanRowDialog extends StatefulWidget {
  const PlanRowDialog({super.key, required this.row, required this.number});

  /// Null = cuota nueva, con [number] propuesto.
  final PlanRow? row;
  final int number;

  @override
  State<PlanRowDialog> createState() => _PlanRowDialogState();
}

class _PlanRowDialogState extends State<PlanRowDialog> {
  late final _number = TextEditingController(text: '${widget.row?.number ?? widget.number}');
  late final _capital = _moneyController(widget.row?.capitalCents);
  late final _interest = _moneyController(widget.row?.interestCents);
  late final _installment = _moneyController(widget.row?.installmentCents);
  late int? _month = widget.row?.month;
  final Map<TextEditingController, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_number, _capital, _interest, _installment]) {
      c.dispose();
    }
    super.dispose();
  }

  void _accept() {
    final number = int.tryParse(_number.text.trim());
    final capital = _amount(_capital.text);
    final interest = _amount(_interest.text);
    final installment = _amount(_installment.text);
    setState(() {
      _errors
        ..clear()
        ..addAll({
          if (number == null || number < 1 || number > 600) _number: 'Un número de cuota',
          if (!capital.ok) _capital: _badAmount,
          if (!interest.ok) _interest: _badAmount,
          if (!installment.ok) _installment: _badAmount,
        });
    });
    if (_errors.isNotEmpty) return;
    Navigator.of(context).pop(RowEdit(PlanRow(
      number: number!,
      capitalCents: capital.cents,
      interestCents: interest.cents,
      installmentCents: installment.cents,
      month: _month,
      year: widget.row?.year,
    )));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.row == null ? 'Agregar cuota' : 'Corregir cuota', style: t.headlineSmall),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _number,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: 'Número de cuota', errorText: _errors[_number]),
            ),
            const SizedBox(height: 10),
            _moneyField(_capital, 'Capital', _errors[_capital]),
            _moneyField(_interest, 'Interés', _errors[_interest]),
            _moneyField(_installment, 'Cuota', _errors[_installment]),
            Text('Mes', style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var m = 1; m <= 12; m++)
                  ChoiceChip(
                    label: Text(capitalize(monthName(m))),
                    selected: m == _month,
                    labelStyle: t.labelLarge!.copyWith(color: m == _month ? RemiColors.onRed : RemiColors.bone),
                    onSelected: (_) => setState(() => _month = m),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        if (widget.row != null)
          TextButton(
            onPressed: () => Navigator.of(context).pop(const RowEdit(null)),
            child: const Text('Quitar fila', style: TextStyle(color: RemiColors.redText)),
          ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(onPressed: _accept, child: const Text('Aceptar')),
      ],
    );
  }
}

class PlanLoanDialog extends StatefulWidget {
  const PlanLoanDialog({super.key, required this.plan, required this.now});

  final PaymentPlan plan;
  final DateTime now;

  @override
  State<PlanLoanDialog> createState() => _PlanLoanDialogState();
}

class _PlanLoanDialogState extends State<PlanLoanDialog> {
  late final _loan = _moneyController(widget.plan.loanCents);
  late final _total = _moneyController(widget.plan.totalCents);
  late DateTime? _date = widget.plan.loanDate;
  bool _loanBad = false;
  bool _totalBad = false;

  @override
  void dispose() {
    _loan.dispose();
    _total.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final current = _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: current == null || current.year < 2000 || current.year > 2100 ? widget.now : current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Fecha del préstamo',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  void _accept() {
    final loan = _amount(_loan.text);
    final total = _amount(_total.text);
    setState(() {
      _loanBad = !loan.ok;
      _totalBad = !total.ok;
    });
    if (_loanBad || _totalBad) return;
    Navigator.of(context).pop(
      widget.plan.copyWith(loanCents: loan.cents, totalCents: total.cents, loanDate: _date),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      scrollable: true,
      title: Text('Datos del préstamo', style: t.headlineSmall),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _moneyField(_loan, 'Monto del préstamo', _loanBad ? _badAmount : null),
            _moneyField(_total, 'Total de las cuotas', _totalBad ? _badAmount : null),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: _pickDate,
              child: Text(_date == null ? 'Elegir la fecha del préstamo' : 'Fecha: ${shortDate(_date!, now: widget.now)}'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(onPressed: _accept, child: const Text('Aceptar')),
      ],
    );
  }
}
