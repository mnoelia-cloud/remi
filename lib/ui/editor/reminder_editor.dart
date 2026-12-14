// Crear y editar: tipo, título, fecha, hora o todo el día, repetición, lista,
// monto y moneda (facturas y deudas), persona (deudas), avisos por defecto del
// tipo y notas.
// En la PC se abre como cuadro de diálogo; en el celular, a pantalla completa.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/postpone.dart';
import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../format.dart';
import '../money/people_screen.dart';
import '../remi_controller.dart';
import '../views.dart';
import '../widgets/common.dart';

/// Resultado del editor.
sealed class EditorOutcome {
  const EditorOutcome(this.reminder);

  final Reminder reminder;
}

/// Se guardó (lo devuelto por el repositorio).
final class EditorSaved extends EditorOutcome {
  const EditorSaved(super.reminder, {required this.created});

  final bool created;
}

/// La persona pidió borrarlo; quien abrió el editor lo borra con "Deshacer".
final class EditorDeleteRequested extends EditorOutcome {
  const EditorDeleteRequested(super.reminder);
}

/// Abre el editor. Devuelve null si se cerró sin guardar.
Future<EditorOutcome?> showReminderEditor(
  BuildContext context,
  RemiController controller, {
  Reminder? existing,
  ReminderType? initialType,
  String? initialTitle,
}) {
  if (isWideLayout(context)) {
    return showDialog<EditorOutcome>(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 800),
          child: ReminderEditor(
            controller: controller,
            existing: existing,
            initialType: initialType,
            initialTitle: initialTitle,
          ),
        ),
      ),
    );
  }
  return Navigator.of(context).push<EditorOutcome>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: RemiColors.panel,
        body: ReminderEditor(
          controller: controller,
          existing: existing,
          initialType: initialType,
          initialTitle: initialTitle,
        ),
      ),
    ),
  );
}

class ReminderEditor extends StatefulWidget {
  const ReminderEditor({
    super.key,
    required this.controller,
    this.existing,
    this.initialType,
    this.initialTitle,
  });

  final RemiController controller;
  final Reminder? existing;
  final ReminderType? initialType;

  /// Título ya escrito para uno nuevo (por ejemplo, desde el campo de la barra de la PC).
  final String? initialTitle;

  @override
  State<ReminderEditor> createState() => _ReminderEditorState();
}

class _ReminderEditorState extends State<ReminderEditor> {
  late ReminderType _type;
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  late DateTime _day;
  late TimeOfDay _time;
  late bool _allDay;
  late RepeatFreq _freq;
  late String _list;
  late String _currency;
  String? _personId;

  /// Personas creadas aquí que todavía no llegaron por el repositorio.
  final List<Person> _newPeople = [];
  List<int>? _offsets;
  /// Día propuesto para uno nuevo (la próxima hora, o mañana si ya es tarde).
  late DateTime _baseDay;
  bool _listTouched = false;
  bool _allDayTouched = false;
  bool _dateTouched = false;
  bool _saving = false;
  String? _titleError;
  String? _amountError;
  String? _saveError;

  bool get _isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _type = e.type;
      _title.text = e.title;
      _amount.text = e.amountCents == null ? '' : moneyInputText(e.amountCents!);
      _notes.text = e.notes;
      _day = startOfDay(e.due);
      _allDay = e.allDay;
      _time = e.allDay ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay(hour: e.due.hour, minute: e.due.minute);
      _freq = e.repeat.freq;
      _list = e.listName;
      _offsets = e.alertOffsetsMinutes;
      _currency = e.currency;
      _personId = e.personId;
      _listTouched = true;
      _allDayTouched = true;
      _dateTouched = true;
    } else {
      final now = widget.controller.clock();
      _type = widget.initialType ?? ReminderType.tarea;
      _title.text = widget.initialTitle?.trim() ?? '';
      final start = now.hour >= 22
          ? DateTime(now.year, now.month, now.day + 1, 9)
          : DateTime(now.year, now.month, now.day, now.hour + 1);
      _baseDay = startOfDay(start);
      _day = _suggestedDay(_type);
      _time = TimeOfDay(hour: start.hour, minute: 0);
      _allDay = defaultAllDayForType(_type);
      _freq = RepeatFreq.ninguna;
      _list = defaultListForType(_type);
      _currency = 'ARS';
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  DateTime get _due =>
      _allDay ? DateTime(_day.year, _day.month, _day.day) : DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);

  /// Regla con la frecuencia elegida; conserva el intervalo y el fin de la anterior.
  RepeatRule _ruleFor(DateTime due) {
    if (_freq == RepeatFreq.ninguna) return RepeatRule.none;
    final e = widget.existing;
    final old = e?.repeat ?? RepeatRule.none;
    final same = old.freq == _freq;
    // Sin tocar fecha, hora ni "todo el día", la serie sigue como estaba, aunque
    // esta repetición esté pospuesta (el día del mes sale del ancla, no de `due`).
    final sameWhen = e != null && due == e.due && _allDay == e.allDay;
    final keepDay = same && sameWhen && old.dayOfMonth != null;
    final seriesDay = sameWhen ? e.seriesDue.day : due.day;
    return RepeatRule(
      freq: _freq,
      interval: same ? old.interval : 1,
      weekdays: same && _freq == RepeatFreq.semanal ? old.weekdays : const [],
      dayOfMonth: keepDay
          ? old.dayOfMonth
          : (_freq == RepeatFreq.mensual ? seriesDay : null),
      until: same ? old.until : null,
    );
  }

  /// Día que se propone para uno nuevo de tipo [t]. Un préstamo vence el día de
  /// pedirlo de vuelta: se propone hoy + 14 días.
  DateTime _suggestedDay(ReminderType t) {
    if (t == ReminderType.prestado) {
      final now = widget.controller.clock();
      return DateTime(now.year, now.month, now.day + 14);
    }
    return _baseDay;
  }

  void _setType(ReminderType t) {
    setState(() {
      _type = t;
      if (!_listTouched) _list = defaultListForType(t);
      if (!_allDayTouched && _isNew) _allDay = defaultAllDayForType(t);
      if (!_dateTouched && _isNew) _day = _suggestedDay(t);
      if (!t.hasAmount) _amountError = null;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Elige la fecha',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (picked != null && mounted) {
      setState(() {
        _day = startOfDay(picked);
        _dateTouched = true;
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'Elige la hora',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (picked != null && mounted) setState(() => _time = picked);
  }

  /// Lo pagado de la deuda que se edita (0 si es nueva o no tiene pagos).
  int get _paidCents {
    final e = widget.existing;
    if (e == null) return 0;
    return widget.controller.paymentsFor(e.id).fold(0, (sum, p) => sum + p.amountCents);
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _title.text.trim();
    final titleError = title.isEmpty ? 'Escribe un título' : null;
    int? cents;
    String? amountError;
    if (_type.hasAmount && _amount.text.trim().isNotEmpty) {
      cents = parseMoneyCents(_amount.text);
      if (cents == null) amountError = 'Escribe un monto válido, por ejemplo 1.234,50';
    }
    // Una deuda con pagos no puede quedar por debajo de lo ya pagado.
    final paid = _paidCents;
    if (amountError == null && _type.isDebt && paid > 0 && (cents ?? 0) < paid) {
      final c = widget.controller;
      final who = _type == ReminderType.debo ? 'Ya pagaste' : 'Ya pagó';
      amountError = c.hideAmounts
          ? 'El monto no puede ser menor que lo ya pagado'
          : '$who ${c.moneyLabel(paid, _currency)}: el monto no puede ser menor';
    }
    setState(() {
      _titleError = titleError;
      _amountError = amountError;
      _saveError = null;
    });
    if (titleError != null || amountError != null) return;

    final e = widget.existing;
    final c = widget.controller;
    final due = _due;
    // Si solo cambió el título (u otra cosa que no sea fecha, hora o "todo el
    // día"), una repetición pospuesta conserva su ancla y la serie no se mueve.
    final reminder = carryPostponeAnchor(Reminder(
      id: e?.id ?? newReminderId(),
      type: _type,
      title: title,
      due: due,
      updatedAt: c.clock(),
      notes: _notes.text.trim(),
      listName: _list,
      timeZone: e?.timeZone ?? '',
      allDay: _allDay,
      repeat: _ruleFor(due),
      alertOffsetsMinutes: _offsets,
      status: e?.status ?? ReminderStatus.activo,
      personId: _type.isDebt ? _personId : null,
      amountCents: _type.hasAmount ? cents : null,
      currency: _type.hasAmount ? _currency : (e?.currency ?? 'ARS'),
      originDevice: e?.originDevice ?? '',
    ), e);
    setState(() => _saving = true);
    try {
      final saved = await c.save(reminder);
      // Si se bloqueó mientras guardaba, el editor ya no está: no hay nada más que hacer.
      if (!mounted) return;
      Navigator.of(context).pop(EditorSaved(saved, created: e == null));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'No se pudo guardar. Intenta de nuevo.';
      });
    }
  }

  /// Personas para elegir (tocar la elegida la quita) y "Nueva persona".
  Widget _personPicker(TextTheme t) {
    final people = [
      ...widget.controller.people,
      for (final p in _newPeople)
        if (!widget.controller.people.any((x) => x.id == p.id)) p,
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final p in people)
          ChoiceChip(
            label: Text(p.name),
            avatar: RemiIcon(RemiGlyph.person, size: 16, color: p.id == _personId ? RemiColors.onRed : RemiColors.muted),
            selected: p.id == _personId,
            labelStyle: t.labelLarge!.copyWith(color: p.id == _personId ? RemiColors.onRed : RemiColors.bone),
            onSelected: (on) => setState(() => _personId = on ? p.id : null),
          ),
        ActionChip(
          avatar: const RemiIcon(RemiGlyph.plus, size: 16, color: RemiColors.muted),
          label: const Text('Nueva persona'),
          onPressed: _newPerson,
        ),
      ],
    );
  }

  Future<void> _newPerson() async {
    final p = await showPersonEditor(context, widget.controller);
    if (p == null || !mounted) return;
    setState(() {
      _newPeople.add(p);
      _personId = p.id;
    });
  }

  String _titleHint(ReminderType t) => switch (t) {
    ReminderType.fecha => 'Cumpleaños de Ana',
    ReminderType.meDeben => 'Juan te debe',
    ReminderType.debo => 'Pagarle a Marcos',
    ReminderType.factura => 'Luz',
    ReminderType.tarea => 'Llamar al dentista',
    ReminderType.medicina => 'Pastillas',
    ReminderType.documento => 'Renovar pasaporte',
    ReminderType.prestado => 'Taladro prestado a Luis',
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final now = widget.controller.clock();
    final currencyLocked = _paidCents > 0;
    final due = _due;
    final repeatText = describeRepeat(_ruleFor(due), due);
    final lists = {...widget.controller.listNames, _list}.toList();

    final header = Container(
      color: RemiColors.panelLow,
      padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Cerrar sin guardar',
            onPressed: () => Navigator.of(context).pop(),
            icon: const RemiIcon(RemiGlyph.close),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: SectionTitle(_isNew ? 'Nuevo recordatorio' : 'Editar', style: t.headlineSmall),
          ),
          const SizedBox(width: 8),
          FilledButton(onPressed: _saving ? null : _save, child: const Text('Guardar')),
        ],
      ),
    );

    // Formulario corto: se construye entero (con ListView los campos que salen
    // de la pantalla se descartan y pierden el foco).
    final form = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _FieldLabel('Tipo'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in ReminderType.values)
              ChoiceChip(
                label: Text(type.label),
                avatar: RemiIcon(
                  glyphForType(type),
                  size: 16,
                  color: type == _type ? RemiColors.onRed : RemiColors.muted,
                ),
                selected: type == _type,
                labelStyle: t.labelLarge!.copyWith(color: type == _type ? RemiColors.onRed : RemiColors.bone),
                onSelected: (_) => _setType(type),
              ),
          ],
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _title,
          autofocus: _isNew,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          maxLength: 120,
          decoration: InputDecoration(
            labelText: 'Título',
            hintText: _titleHint(_type),
            errorText: _titleError,
            counterText: '',
          ),
          onSubmitted: (_) => _save(),
        ),
        if (_type.hasAmount) ...[
          const SizedBox(height: 14),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Monto',
              prefixText: '${currencySymbol(_currency)} ',
              hintText: '0,00',
              errorText: _amountError,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (code, label) in const [('ARS', 'Pesos'), ('USD', 'Dólares')])
                ChoiceChip(
                  label: Text('$label (${currencySymbol(code)})'),
                  selected: code == _currency,
                  labelStyle: t.labelLarge!.copyWith(color: code == _currency ? RemiColors.onRed : RemiColors.bone),
                  // Con pagos, la moneda queda fija (los pagos están en ella).
                  onSelected: currencyLocked ? null : (_) => setState(() => _currency = code),
                ),
            ],
          ),
          if (currencyLocked)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text('Tiene pagos registrados', style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
            ),
        ],
        if (_type.isDebt && widget.controller.hasMoney) ...[
          const SizedBox(height: 20),
          const _FieldLabel('Persona'),
          ListenableBuilder(listenable: widget.controller, builder: (context, _) => _personPicker(t)),
        ],
        const SizedBox(height: 20),
        const _FieldLabel('Cuándo'),
        _PickerTile(
          glyph: RemiGlyph.calendar,
          label: 'Fecha',
          value: capitalize(longDate(_day, now: now)),
          onTap: _pickDate,
        ),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text('Todo el día', style: t.bodyLarge),
          value: _allDay,
          onChanged: (v) => setState(() {
            _allDay = v;
            _allDayTouched = true;
          }),
        ),
        if (!_allDay)
          _PickerTile(
            glyph: RemiGlyph.clock,
            label: 'Hora',
            value: hm(DateTime(2000, 1, 1, _time.hour, _time.minute)),
            onTap: _pickTime,
          ),
        const SizedBox(height: 20),
        const _FieldLabel('Repetición'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in RepeatFreq.values)
              ChoiceChip(
                label: Text(repeatFreqLabel(f)),
                selected: f == _freq,
                labelStyle: t.labelLarge!.copyWith(color: f == _freq ? RemiColors.onRed : RemiColors.bone),
                onSelected: (_) => setState(() => _freq = f),
              ),
          ],
        ),
        if (repeatText != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(repeatText, style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
          ),
        const SizedBox(height: 20),
        const _FieldLabel('Lista'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final l in lists)
              ChoiceChip(
                label: Text(l),
                avatar: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(color: listColor(l), borderRadius: BorderRadius.circular(3)),
                ),
                selected: l == _list,
                labelStyle: t.labelLarge!.copyWith(color: l == _list ? RemiColors.onRed : RemiColors.bone),
                onSelected: (_) => setState(() {
                  _list = l;
                  _listTouched = true;
                }),
              ),
          ],
        ),
        const SizedBox(height: 20),
        const _FieldLabel('Avisos'),
        InfoCard(
          color: RemiColors.panelHigh,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: RemiIcon(RemiGlyph.bell, size: 18, color: RemiColors.muted),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _offsets == null ? 'Los de ${_type.label.toLowerCase()}' : 'Avisos propios',
                      style: t.labelLarge,
                    ),
                    Text(
                      _offsets == null
                          ? defaultAlertsText(_type)
                          : _offsets!.isEmpty
                          ? 'Sin avisos'
                          : _offsets!.map(describeOffset).join(' · '),
                      style: t.bodyMedium!.copyWith(color: RemiColors.muted),
                    ),
                    if (_offsets != null)
                      TextButton(
                        onPressed: () => setState(() => _offsets = null),
                        child: Text('Usar los de ${_type.label.toLowerCase()}'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _notes,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Notas', alignLabelWithHint: true),
        ),
        if (!_isNew) ...[
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop(EditorDeleteRequested(widget.existing!)),
              icon: const RemiIcon(RemiGlyph.trash, size: 18, color: RemiColors.redText),
              label: const Text('Borrar recordatorio', style: TextStyle(color: RemiColors.redText)),
            ),
          ),
        ],
      ],
      ),
    );

    return Material(
      color: RemiColors.panel,
      child: Column(
        children: [
          SafeArea(bottom: false, child: header),
          const Divider(),
          // El error de guardado va arriba, junto a "Guardar", para que siempre se vea.
          if (_saveError != null)
            Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                color: RemiColors.redDark,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Text(_saveError!, style: t.bodyMedium!.copyWith(color: RemiColors.bone)),
              ),
            ),
          Expanded(child: SafeArea(top: false, child: form)),
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 2),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelMedium!.copyWith(
            color: RemiColors.muted,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// Fila que abre un selector (fecha u hora).
class _PickerTile extends StatelessWidget {
  const _PickerTile({required this.glyph, required this.label, required this.value, required this.onTap});

  final RemiGlyph glyph;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$label: $value. Cambiar',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              children: [
                RemiIcon(glyph, size: 20, color: RemiColors.muted),
                const SizedBox(width: 12),
                Text(label, style: t.bodyLarge!.copyWith(color: RemiColors.muted)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(value, textAlign: TextAlign.end, style: t.titleMedium),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
