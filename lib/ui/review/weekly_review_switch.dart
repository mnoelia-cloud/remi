// Interruptor "Revisión del domingo" (en Ajustes y en la pantalla de Revisión).
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../remi_controller.dart';

class WeeklyReviewSwitch extends StatefulWidget {
  const WeeklyReviewSwitch({super.key});

  @override
  State<WeeklyReviewSwitch> createState() => _WeeklyReviewSwitchState();
}

class _WeeklyReviewSwitchState extends State<WeeklyReviewSwitch> {
  bool? _value;
  bool _busy = false;
  bool _asked = false;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    final load = RemiScope.of(context).loadWeeklyReview;
    if (load == null) return;
    _asked = true;
    Future<bool>.sync(load).then(
      (v) {
        if (mounted) setState(() => _value = v);
      },
      onError: (Object _) {
        if (mounted) setState(() => _failed = true);
      },
    );
  }

  Future<void> _set(bool on) async {
    final save = RemiScope.read(context).setWeeklyReview;
    if (save == null || _busy) return;
    final before = _value;
    setState(() {
      _busy = true;
      _failed = false;
      _value = on;
    });
    try {
      await save(on);
    } catch (_) {
      _value = before;
      _failed = true;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    if (!c.hasWeeklyReview) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('Revisión del domingo', style: t.bodyLarge),
      subtitle: Text(
        _failed ? 'No se pudo cambiar. Intenta de nuevo.' : 'Un aviso los domingos a las 19:00',
        style: t.bodyMedium!.copyWith(color: _failed ? RemiColors.redText : RemiColors.muted),
      ),
      value: _value ?? false,
      onChanged: _value == null || _busy ? null : _set,
    );
  }
}
