// Avisos a medida de un documento: cuántos días antes (varios). Sin tocarlos se
// usan los del tipo (30 y 7 días antes).
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../format.dart';

const int _day = 24 * 60;
const List<int> _presets = [0, 1, 7, 15, 30, 60, 90];

String _daysLabel(int days) => switch (days) {
  0 => 'El mismo día',
  1 => '1 día antes',
  _ => '$days días antes',
};

class CustomAlertsField extends StatelessWidget {
  const CustomAlertsField({super.key, required this.offsets, required this.onChanged});

  /// Minutos antes del vencimiento (no null: ya son propios).
  final List<int> offsets;
  final ValueChanged<List<int>> onChanged;

  void _toggle(int minutes, bool on) {
    final next = {...offsets};
    on ? next.add(minutes) : next.remove(minutes);
    onChanged(next.toList()..sort((a, b) => b.compareTo(a)));
  }

  Future<void> _other(BuildContext context) async {
    final days = await showDialog<int>(context: context, builder: (_) => const _DaysDialog());
    if (days != null && context.mounted) _toggle(days * _day, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final all = {for (final d in _presets) d * _day, ...offsets}.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in all)
              FilterChip(
                label: Text(m >= 0 && m % _day == 0 ? _daysLabel(m ~/ _day) : describeOffset(m)),
                selected: offsets.contains(m),
                onSelected: (on) => _toggle(m, on),
              ),
            ActionChip(
              avatar: const RemiIcon(RemiGlyph.plus, size: 16, color: RemiColors.muted),
              label: const Text('Otro'),
              onPressed: () => _other(context),
            ),
          ],
        ),
        if (offsets.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Sin avisos', style: t.bodyMedium!.copyWith(color: RemiColors.redText)),
          ),
      ],
    );
  }
}

class _DaysDialog extends StatefulWidget {
  const _DaysDialog();

  @override
  State<_DaysDialog> createState() => _DaysDialogState();
}

class _DaysDialogState extends State<_DaysDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _ok() {
    final n = int.tryParse(_text.text.trim());
    if (n == null || n < 0 || n > 730) {
      setState(() => _error = 'Escribe un número de 0 a 730');
      return;
    }
    Navigator.of(context).pop(n);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('Avisar antes', style: Theme.of(context).textTheme.headlineSmall),
      content: SizedBox(
        width: 340,
        child: TextField(
          controller: _text,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _ok(),
          decoration: InputDecoration(labelText: 'Días antes', errorText: _error),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(onPressed: _ok, child: const Text('Agregar')),
      ],
    );
  }
}
