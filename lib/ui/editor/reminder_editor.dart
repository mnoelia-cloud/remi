// Crear y editar: tipo, título, fecha, hora o todo el día, repetición, lista,
// monto y moneda (facturas y deudas), persona (deudas y prestados), tomas y
// stock (medicinas), "prestado el", avisos por defecto del tipo (a medida en los
// documentos) y notas.
// En la PC se abre como cuadro de diálogo; en el celular, a pantalla completa.
import 'package:material_ui/material_ui.dart';

import '../../domain/doses.dart';
import '../../domain/models.dart';
import '../../domain/postpone.dart';
import '../../domain/quick_parse.dart';
import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../format.dart';
import '../medicine/dose_actions.dart' show parseUnits;
import '../money/person_picker.dart';
import '../remi_controller.dart';
import '../views.dart';
import '../widgets/common.dart';
import 'custom_alerts.dart';
import 'medicine_fields.dart';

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
  QuickEntry? draft,
  DateTime? initialDay,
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
            draft: draft,
            initialDay: initialDay,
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
          draft: draft,
          initialDay: initialDay,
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
    this.draft,
    this.initialDay,
  });

  /// Día elegido en el calendario, para uno nuevo.
  final DateTime? initialDay;

  final RemiController controller;
  final Reminder? existing;
  final ReminderType? initialType;

  /// Título ya escrito para uno nuevo (por ejemplo, desde el campo de la barra de la PC).
  final String? initialTitle;

  /// Lo que salió de la escritura rápida, para revisarlo (nunca se guarda solo).
  final QuickEntry? draft;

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
  DateTime? _lentOn;

  // Medicina.
  DoseMode _doseMode = DoseMode.once;
  List<int> _doseTimes = const [];
  int _everyHours = 8;
  int _everyFirst = 8 * 60;
  int _doseUnits = 1;
  int _stockWarnDays = 5;
  final _stock = TextEditingController();
  String? _stockError;

  /// Stock al abrir (para saber si se cambió); null = no se llevaba.
  int? _stockBefore;

  /// El id de uno nuevo no cambia si hay que reintentar.
  late final String _newId = newReminderId();

  List<int>? _offsets;
  bool _offsetsEdited = false;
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
      _lentOn = e.lentOn;
      _doseTimes = e.doseTimes;
      _doseMode = e.doseTimes.isEmpty ? DoseMode.once : DoseMode.fixed;
      if (e.doseTimes.isNotEmpty) _everyFirst = e.doseTimes.first;
      _doseUnits = e.doseUnits;
      _stockWarnDays = e.stockWarnDays;
      _stockBefore = stockRemaining(e.id, widget.controller.dosesFor(e.id));
      _stock.text = _stockBefore?.toString() ?? '';
      _baseDay = _day;
      _listTouched = true;
      _allDayTouched = true;
      _dateTouched = true;
    } else if (widget.draft case final d?) {
      _type = d.type;
      _title.text = d.title;
      _amount.text = d.amountCents == null ? '' : moneyInputText(d.amountCents!);
      _day = startOfDay(d.due);
      _baseDay = _day;
      _allDay = d.allDay;
      _time = d.allDay ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay(hour: d.due.hour, minute: d.due.minute);
      _freq = d.repeat.freq;
      _list = d.listName;
      _listTouched = d.listName != defaultListForType(d.type);
      _currency = d.currency;
      _personId = d.personId;
      if (d.type == ReminderType.medicina && d.doseTimes.isNotEmpty) {
        _doseTimes = d.doseTimes;
        _doseMode = DoseMode.fixed;
        _everyFirst = d.doseTimes.first;
      }
      if (d.type == ReminderType.prestado) _lentOn = startOfDay(widget.controller.clock());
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
      if (_type == ReminderType.prestado) _lentOn = startOfDay(now);
      _day = _suggestedDay(_type);
      if (widget.initialDay case final day?) {
        _day = startOfDay(day);
        _baseDay = _day;
        _dateTouched = true;
      }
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
    _stock.dispose();
    super.dispose();
  }

  /// Medicina con horarios propios: la hora sale de las tomas.
  bool get _hasDoseTimes => _type == ReminderType.medicina && _doseTimes.isNotEmpty;

  DateTime get _due {
    if (_hasDoseTimes) return _doseDue();
    return _allDay
        ? DateTime(_day.year, _day.month, _day.day)
        : DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);
  }

  /// La primera toma del día elegido que todavía no pasó.
  DateTime _doseDue() {
    // Sin tocar fecha ni horarios, la toma pendiente sigue igual (aunque esté
    // pospuesta).
    final e = widget.existing;
    if (e != null && startOfDay(e.due) == _day && _sameTimes(e.doseTimes, _doseTimes)) return e.due;
    final d = widget.draft;
    if (d != null && startOfDay(d.due) == _day && _sameTimes(d.doseTimes, _doseTimes)) return d.due;
    DateTime at(DateTime day, int m) => DateTime(day.year, day.month, day.day, m ~/ 60, m % 60);
    final now = widget.controller.clock();
    for (final m in _doseTimes) {
      if (!at(_day, m).isBefore(now)) return at(_day, m);
    }
    // Hoy ya pasaron todas: sigue mañana. Un día pasado elegido a mano queda.
    final today = startOfDay(now);
    if (_day == today && _freq != RepeatFreq.ninguna) {
      return at(DateTime(_day.year, _day.month, _day.day + 1), _doseTimes.first);
    }
    return at(_day, _day.isBefore(today) ? _doseTimes.first : _doseTimes.last);
  }

  static bool _sameTimes(List<int> a, List<int> b) =>
      a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

  /// Con horarios, la medicina se repite cada día (si no, valdría un solo día).
  void _setDoseTimes(List<int> times) {
    _doseTimes = times;
    if (times.isNotEmpty && _freq == RepeatFreq.ninguna) _freq = RepeatFreq.diaria;
  }

  void _setDoseMode(DoseMode mode) {
    setState(() {
      _doseMode = mode;
      switch (mode) {
        case DoseMode.once:
          if (_doseTimes.isNotEmpty) {
            _time = TimeOfDay(hour: _doseTimes.first ~/ 60, minute: _doseTimes.first % 60);
            _allDay = false;
          }
          _doseTimes = const [];
        case DoseMode.fixed:
          if (_doseTimes.isEmpty) _setDoseTimes([_allDay ? 8 * 60 : _time.hour * 60 + _time.minute]);
        case DoseMode.every:
          if (_doseTimes.isNotEmpty) {
            _everyFirst = _doseTimes.first;
          } else if (!_allDay) {
            _everyFirst = _time.hour * 60 + _time.minute;
          }
          _setDoseTimes(doseTimesEvery(_everyHours, firstMinute: _everyFirst));
      }
    });
  }

  Future<int?> _pickMinute(int initial) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      helpText: 'Elige la hora de la toma',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    return picked == null || !mounted ? null : picked.hour * 60 + picked.minute;
  }

  Future<void> _addDoseTime() async {
    final last = _doseTimes.isEmpty ? 8 * 60 : _doseTimes.last;
    final m = await _pickMinute((last + 60) % (24 * 60));
    if (m != null) setState(() => _setDoseTimes(normalizeDoseTimes([..._doseTimes, m])));
  }

  Future<void> _pickFirstDose() async {
    final m = await _pickMinute(_everyFirst);
    if (m == null) return;
    setState(() {
      _everyFirst = m;
      _setDoseTimes(doseTimesEvery(_everyHours, firstMinute: m));
    });
  }

  Future<void> _pickLentOn() async {
    final today = startOfDay(widget.controller.clock());
    final initial = _lentOn ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.year < 2000 || initial.year > 2100 ? today : initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: '¿Cuándo lo prestaste?',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _lentOn = startOfDay(picked);
      if (!_dateTouched && _isNew) _day = _suggestedDay(_type);
    });
  }

  /// Regla con la frecuencia elegida; conserva el intervalo y el fin de la anterior.
  RepeatRule _ruleFor(DateTime due) {
    if (_freq == RepeatFreq.ninguna) return RepeatRule.none;
    final e = widget.existing;
    final d = widget.draft;
    final old = e?.repeat ?? d?.repeat ?? RepeatRule.none;
    final same = old.freq == _freq;
    // Sin tocar fecha, hora ni "todo el día", la serie sigue como estaba, aunque
    // esta repetición esté pospuesta (el día del mes sale del ancla, no de `due`).
    final allDay = !_hasDoseTimes && _allDay;
    final sameWhen = e != null ? due == e.due && allDay == e.allDay : d != null && due == d.due && allDay == d.allDay;
    final keepDay = same && sameWhen && old.dayOfMonth != null;
    final seriesDay = e != null && sameWhen ? e.seriesDue.day : due.day;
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
  /// pedirlo de vuelta: se propone 14 días después de prestarlo (nunca antes de
  /// hoy).
  DateTime _suggestedDay(ReminderType t) {
    if (t == ReminderType.prestado) {
      final today = startOfDay(widget.controller.clock());
      final from = _lentOn ?? today;
      final day = DateTime(from.year, from.month, from.day + 14);
      return day.isBefore(today) ? today : day;
    }
    return _baseDay;
  }

  void _setType(ReminderType t) {
    setState(() {
      // Los avisos elegidos para un documento no pasan a otro tipo.
      if (_offsetsEdited && t != ReminderType.documento) {
        _offsets = widget.existing?.alertOffsetsMinutes;
        _offsetsEdited = false;
      }
      _type = t;
      if (t == ReminderType.prestado && _isNew) _lentOn ??= startOfDay(widget.controller.clock());
      if (!_listTouched) _list = defaultListForType(t);
      if (!_allDayTouched && _isNew) _allDay = defaultAllDayForType(t);
      if (!_dateTouched && _isNew) _day = _suggestedDay(t);
      if (!t.hasAmount) _amountError = null;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      // Una fecha escrita muy lejana no puede romper el calendario.
      initialDate: _day.year < 2000 || _day.year > 2100 ? widget.controller.clock() : _day,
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
    final medicine = _type == ReminderType.medicina && widget.controller.hasMedicines;
    final stockText = _stock.text.trim();
    final stock = medicine && stockText.isNotEmpty ? parseUnits(stockText) : null;
    final stockError = medicine && stockText.isNotEmpty && stock == null ? 'Escribe un número (0 o más)' : null;
    setState(() {
      _titleError = titleError;
      _amountError = amountError;
      _stockError = stockError;
      _saveError = null;
    });
    if (titleError != null || amountError != null || stockError != null) return;

    final e = widget.existing;
    final c = widget.controller;
    final due = _due;
    // Si solo cambió el título (u otra cosa que no sea fecha, hora o "todo el
    // día"), una repetición pospuesta conserva su ancla y la serie no se mueve.
    // Se parte del que ya existe: así no se pierde nada que esta pantalla no
    // edita (ancla, datos de otros tipos…).
    final base = e ?? Reminder(id: _newId, type: _type, title: title, due: due, updatedAt: c.clock());
    final isMedicine = _type == ReminderType.medicina;
    final isLent = _type == ReminderType.prestado;
    final keepsPerson = _type.isDebt || isLent;
    final sameType = e != null && e.type == _type;
    final reminder = carryPostponeAnchor(
      base.copyWith(
        type: _type,
        title: title,
        due: due,
        updatedAt: c.clock(),
        notes: _notes.text.trim(),
        listName: _list,
        allDay: !_hasDoseTimes && _allDay,
        repeat: _ruleFor(due),
        alertOffsetsMinutes: _offsets,
        clearAlertOffsets: _offsets == null,
        personId: keepsPerson ? _personId : null,
        clearPerson: keepsPerson ? _personId == null : !sameType,
        amountCents: _type.hasAmount ? cents : null,
        clearAmount: !_type.hasAmount || cents == null,
        currency: _type.hasAmount ? _currency : null,
        doseTimes: isMedicine ? _doseTimes : (sameType ? null : const []),
        doseUnits: isMedicine ? _doseUnits : (sameType ? null : 1),
        stockWarnDays: isMedicine ? _stockWarnDays : null,
        lentOn: isLent ? _lentOn : null,
        clearLentOn: isLent ? _lentOn == null : !sameType,
      ),
      e,
    );
    setState(() => _saving = true);
    try {
      final saved = await c.save(reminder);
      // Si se bloqueó mientras guardaba, no hay nada más que hacer.
      if (!mounted || c.isDisposed) return;
      // El stock va aparte: cargas y correcciones quedan en el historial.
      if (stock != null && stock != _stockBefore) {
        if (_stockBefore == null && stock > 0) {
          await c.addStock(saved.id, stock);
        } else {
          await c.setStock(saved.id, stock);
        }
        if (!mounted || c.isDisposed) return;
      }
      Navigator.of(context).pop(EditorSaved(saved, created: e == null));
    } catch (_) {
      if (!mounted || c.isDisposed) return;
      setState(() {
        _saving = false;
        _saveError = 'No se pudo guardar. Intenta de nuevo.';
      });
    }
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
    final isMedicine = _type == ReminderType.medicina;
    final isLent = _type == ReminderType.prestado;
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
          autofocus: _isNew && (widget.draft == null || widget.draft!.title.isEmpty),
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
        if ((_type.isDebt || isLent) && widget.controller.hasMoney) ...[
          const SizedBox(height: 20),
          _FieldLabel(isLent ? '¿A quién se lo prestaste?' : 'Persona'),
          PersonPicker(
            controller: widget.controller,
            selectedId: _personId,
            suggestedName: widget.draft?.personName,
            onChanged: (id) => setState(() => _personId = id),
          ),
        ],
        if (isLent) ...[
          const SizedBox(height: 12),
          _PickerTile(
            glyph: RemiGlyph.lent,
            label: 'Prestado el',
            value: _lentOn == null ? 'Sin fecha' : capitalize(longDate(_lentOn!, now: now)),
            onTap: _pickLentOn,
          ),
          if (_lentOn != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() => _lentOn = null),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Quitar la fecha del préstamo'),
              ),
            ),
        ],
        if (isMedicine) ...[
          const SizedBox(height: 20),
          const _FieldLabel('Tomas'),
          DoseScheduleFields(
            mode: _doseMode,
            times: _doseTimes,
            everyHours: _everyHours,
            onMode: _setDoseMode,
            onAddTime: _addDoseTime,
            onRemoveTime: (m) => setState(() => _setDoseTimes([..._doseTimes]..remove(m))),
            onEvery: (h) => setState(() {
              _everyHours = h;
              _setDoseTimes(doseTimesEvery(h, firstMinute: _everyFirst));
            }),
            onFirstTime: _pickFirstDose,
          ),
          StepperField(
            label: 'Unidades por toma',
            value: _doseUnits,
            onChanged: (v) => setState(() => _doseUnits = v),
          ),
          if (widget.controller.hasMedicines) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _stock,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: _stockBefore == null ? 'Cuántas tienes (opcional)' : 'Cuántas quedan',
                errorText: _stockError,
              ),
            ),
            StepperField(
              label: 'Avisar para comprar (días antes)',
              value: _stockWarnDays,
              min: 0,
              max: 90,
              onChanged: (v) => setState(() => _stockWarnDays = v),
            ),
          ],
        ],
        const SizedBox(height: 20),
        const _FieldLabel('Cuándo'),
        _PickerTile(
          glyph: RemiGlyph.calendar,
          label: _hasDoseTimes ? 'Desde' : (isLent ? 'Pedirlo el' : 'Fecha'),
          value: capitalize(longDate(_day, now: now)),
          onTap: _pickDate,
        ),
        if (!_hasDoseTimes) SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text('Todo el día', style: t.bodyLarge),
          value: _allDay,
          onChanged: (v) => setState(() {
            _allDay = v;
            _allDayTouched = true;
          }),
        ),
        if (!_allDay && !_hasDoseTimes)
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
        if (_hasDoseTimes && _freq == RepeatFreq.ninguna)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(
              'Sin repetición, los horarios valen solo para el día elegido.',
              style: t.bodyMedium!.copyWith(color: RemiColors.redText),
            ),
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
        if (_type == ReminderType.documento && _offsets != null) ...[
          CustomAlertsField(
            offsets: _offsets!,
            onChanged: (v) => setState(() {
              _offsets = v;
              _offsetsEdited = true;
            }),
          ),
          const SizedBox(height: 8),
        ],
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
                      )
                    else if (_type == ReminderType.documento)
                      TextButton(
                        onPressed: () => setState(() {
                          _offsets = const [30 * 24 * 60, 7 * 24 * 60];
                          _offsetsEdited = true;
                        }),
                        child: const Text('Elegir cuántos días antes'),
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
        if (_type == ReminderType.documento && _isNew)
          Padding(
            padding: const EdgeInsets.only(top: 12, left: 4),
            child: Text(
              'Las fotos se agregan desde el detalle, después de guardar.',
              style: t.bodyMedium!.copyWith(color: RemiColors.muted),
            ),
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
