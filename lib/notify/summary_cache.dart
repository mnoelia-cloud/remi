// Copia mínima para el resumen de las 00:00: de cada recordatorio activo, su
// vencimiento (hora de pared y si es de todo el día) y, para poder descontar
// un "Hecho" o "Tomada" tocado con Remi bloqueado, una huella numérica del id,
// la regla de repetición y los horarios de las tomas. Sin títulos, notas,
// personas ni montos. Va en el
// almacenamiento de los avisos, así el resumen sale aunque Remi esté bloqueado
// y la base cifrada siga cerrada.
import 'dart:convert';

import '../domain/doses.dart';
import '../domain/models.dart';
import '../domain/recurrence.dart';
import '../domain/today.dart';
import 'notification_ids.dart' show fnv1a32;
import 'notification_texts.dart';
import 'ports.dart';
import 'time_math.dart';

/// Un vencimiento guardado.
class CachedDue {
  const CachedDue(this.due, {this.allDay = false});

  final DateTime due;
  final bool allDay;

  @override
  bool operator ==(Object other) =>
      other is CachedDue && other.due == due && other.allDay == allDay;

  @override
  int get hashCode => Object.hash(due, allDay);
}

class SummaryCache {
  SummaryCache(this._store, {this.texts = const NotificationTexts()});

  static const String dueKey = 'remi.notify.resumen';
  static const String shownKey = 'remi.notify.resumenMostrado';

  final KeyValueStore _store;
  final NotificationTexts texts;

  /// Guarda los activos de [reminders]. Devuelve true si escribió algo (false
  /// si no cambió nada). Compara con lo guardado, no con una copia en memoria:
  /// el isolate de fondo de Android también lo modifica.
  Future<bool> save(Iterable<Reminder> reminders) async {
    final rows = [
      for (final r in reminders)
        if (r.isActive) _Row.of(r),
    ]..sort(_Row.compare);
    final text = _encode(rows);
    if (text == await _store.read(dueKey)) return false;
    await _store.write(dueKey, text);
    return true;
  }

  /// Descuenta un "Hecho" tocado en una notificación con Remi bloqueado, para
  /// que el resumen de las 00:00 ya no lo cuente: si el recordatorio
  /// [reminderId] está guardado y su vencimiento no es posterior a
  /// [occurrence] (o no se sabe la repetición), lo quita o, si se repite, lo
  /// pasa a su próximo vencimiento como hará el repositorio al completarlo.
  /// Al desbloquear, [save] reemplaza todo con lo de la base. Devuelve true si
  /// cambió algo.
  Future<bool> markDone(String reminderId, {DateTime? occurrence, DateTime? now}) async {
    final rows = _decode(await _store.read(dueKey));
    if (rows == null) return false;
    final key = _Row.keyOf(reminderId);
    final i = rows.indexWhere((row) => row.key == key);
    if (i < 0) return false;
    final row = rows[i];
    final today = now ?? DateTime.now();
    final _Row? next;
    if (row.times.isEmpty) {
      // Una pospuesta (medicina de una toma) avisa con la hora original, que
      // es anterior a su vencimiento guardado.
      if (occurrence != null && row.due.isAfter(occurrence) && row.seriesDue != occurrence) {
        return false;
      }
      next = row.afterDone(today);
    } else {
      // Medicina de varias tomas: la toma contestada, como `takeDose(at:)`.
      final series = row.seriesDue ?? row.due;
      var slot = occurrence ?? series;
      // Aviso con la hora pospuesta (no es un horario de toma): es la del ancla.
      if (slot == row.due && !row.times.contains(slot.hour * 60 + slot.minute)) slot = series;
      if (slot.isBefore(series)) return false; // Ya estaba descontada.
      next = row.afterDose(slot, today);
    }
    if (next == null) {
      rows.removeAt(i);
    } else {
      rows[i] = next;
    }
    rows.sort(_Row.compare);
    await _store.write(dueKey, _encode(rows));
    return true;
  }

  /// Vencimientos guardados, o null si nunca se guardó nada (o está dañado).
  Future<List<CachedDue>?> load() async {
    final rows = _decode(await _store.read(dueKey));
    return rows == null ? null : [for (final row in rows) CachedDue(row.due, allDay: row.allDay)];
  }

  /// Resumen del día de [now] con lo guardado, o null si no hay nada guardado.
  Future<DaySummary?> summaryAt(DateTime now) async {
    final dues = await load();
    if (dues == null) return null;
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final placeholders = [
      for (var i = 0; i < dues.length; i++)
        Reminder(
          id: 'c$i',
          type: ReminderType.tarea,
          title: '',
          due: dues[i].due,
          allDay: dues[i].allDay,
          updatedAt: epoch,
        ),
    ];
    return summarize(placeholders, now);
  }

  /// Texto discreto del resumen del día de [now]: "3 para hoy · 2 vencidos",
  /// "Nada para hoy" o, si nunca se guardó nada, "Abre Remi para ver tu día".
  Future<String> lineAt(DateTime now) async {
    final summary = await summaryAt(now);
    return summary == null ? NotificationTexts.summaryUnknown : texts.summaryBody(summary);
  }

  /// Día (medianoche local) del último resumen mostrado.
  Future<DateTime?> lastShownDay() async {
    final text = await _store.read(shownKey);
    return text == null ? null : DateTime.tryParse(text);
  }

  Future<void> markShown(DateTime day) =>
      _store.write(shownKey, wallKey(localDay(day)));

  static String _encode(List<_Row> rows) =>
      jsonEncode({'v': 2, 'd': [for (final row in rows) row.toJson()]});

  /// Lee la versión 2 (filas como mapas) y la 1 (`[vencimiento, 1?]`).
  static List<_Row>? _decode(String? text) {
    if (text == null) return null;
    try {
      final json = jsonDecode(text);
      if (json is! Map || json['d'] is! List) return null;
      return [
        for (final item in json['d'] as List) ?_Row.fromJson(item),
      ];
    } on FormatException {
      return null;
    }
  }
}

/// Una fila guardada.
class _Row {
  const _Row({
    required this.due,
    this.allDay = false,
    this.key = '',
    this.seriesDue,
    this.seriesAllDay = false,
    this.rule,
    this.money = false,
    this.times = const [],
  });

  factory _Row.of(Reminder r) => _Row(
        due: r.due,
        allDay: r.allDay,
        key: keyOf(r.id),
        seriesDue: r.repeat.repeats || usesDoseTimes(r) ? r.seriesDue : null,
        seriesAllDay: r.seriesAllDay,
        rule: r.repeat.repeats ? pinDayOfMonth(r.repeat, r.seriesDue) : null,
        money: r.type.hasAmount,
        times: usesDoseTimes(r) ? r.doseTimes : const [],
      );

  final DateTime due;
  final bool allDay;

  /// Huella del id del recordatorio (no el id).
  final String key;

  /// Horarios de las tomas (medicina de varias tomas), en minutos del día.
  final List<int> times;

  /// Solo si se repite o tiene tomas: desde dónde sigue la serie y con qué regla.
  final DateTime? seriesDue;
  final bool seriesAllDay;
  final RepeatRule? rule;

  /// Deudas y facturas: al completar no se saltean vencimientos pasados.
  final bool money;

  static String keyOf(String reminderId) => fnv1a32(reminderId).toRadixString(36);

  static int compare(_Row a, _Row b) {
    final c = a.due.compareTo(b.due);
    return c != 0 ? c : a.key.compareTo(b.key);
  }

  /// La fila que queda después de completar esta repetición (como
  /// `nextAfterComplete` del repositorio), o null si no se repite o terminó.
  _Row? afterDone(DateTime now) {
    final rule = this.rule;
    final from = seriesDue;
    if (rule == null || from == null) return null;
    var next = nextOccurrence(rule, from);
    if (!money) {
      final today = DateTime(now.year, now.month, now.day);
      for (var i = 0; next != null && next.isBefore(today) && i < 100000; i++) {
        next = nextOccurrence(rule, next);
      }
    }
    if (next == null) return null;
    return _Row(
      due: next,
      allDay: seriesAllDay,
      key: key,
      seriesDue: next,
      seriesAllDay: seriesAllDay,
      rule: rule,
      money: money,
    );
  }

  /// La fila que queda tras contestar la toma [slot] (como el repositorio:
  /// la toma siguiente, sin volver a días anteriores), o null si no quedan.
  _Row? afterDose(DateTime slot, DateTime now) {
    final medicine = Reminder(
      id: '',
      type: ReminderType.medicina,
      title: '',
      due: seriesDue ?? due,
      repeat: rule ?? RepeatRule.none,
      doseTimes: times,
      updatedAt: DateTime.utc(2000),
    );
    final today = DateTime(now.year, now.month, now.day);
    var next = nextDoseAfter(medicine, slot);
    for (var i = 0; next != null && next.isBefore(today) && i < 100000; i++) {
      next = nextDoseAfter(medicine, next);
    }
    if (next == null) return null;
    return _Row(
      due: next,
      key: key,
      seriesDue: next,
      rule: rule,
      times: times,
    );
  }

  Map<String, Object> toJson() {
    final rule = this.rule;
    final from = seriesDue;
    return {
      'd': wallKey(due),
      if (allDay) 'a': 1,
      if (key.isNotEmpty) 'i': key,
      if (from != null && (rule != null || times.isNotEmpty)) ...{
        's': wallKey(from),
        if (seriesAllDay) 'sa': 1,
        if (rule != null)
          'r': [
            rule.freq.name,
            rule.interval,
            rule.weekdays,
            rule.dayOfMonth ?? 0,
            if (rule.until case final until?) wallKey(until),
          ],
      },
      if (times.isNotEmpty) 't': times,
      if (money) 'm': 1,
    };
  }

  static _Row? fromJson(Object? json) {
    // Versión 1: [vencimiento, 1 si es de todo el día].
    if (json is List) {
      if (json.isEmpty || json[0] is! String) return null;
      final due = DateTime.tryParse(json[0] as String);
      if (due == null) return null;
      return _Row(due: due, allDay: json.length > 1 && json[1] == 1);
    }
    if (json is! Map) return null;
    final d = json['d'];
    final due = d is String ? DateTime.tryParse(d) : null;
    if (due == null) return null;
    final i = json['i'];
    final s = json['s'];
    final seriesDue = s is String ? DateTime.tryParse(s) : null;
    final rule = _ruleFromJson(json['r']);
    final t = json['t'];
    final times = [if (t is List) for (final m in t) if (m is int) m];
    return _Row(
      due: due,
      allDay: json['a'] == 1,
      key: i is String ? i : '',
      seriesDue: rule == null && times.isEmpty ? null : seriesDue,
      seriesAllDay: json['sa'] == 1,
      rule: seriesDue == null ? null : rule,
      money: json['m'] == 1,
      times: times,
    );
  }

  static RepeatRule? _ruleFromJson(Object? json) {
    if (json is! List || json.length < 4) return null;
    final freq = RepeatFreq.values.where((f) => f.name == json[0]).firstOrNull;
    final interval = json[1];
    final weekdays = json[2];
    final dayOfMonth = json[3];
    if (freq == null || interval is! int || weekdays is! List || dayOfMonth is! int) {
      return null;
    }
    final until = json.length > 4 && json[4] is String ? DateTime.tryParse(json[4] as String) : null;
    return RepeatRule(
      freq: freq,
      interval: interval,
      weekdays: [for (final w in weekdays) if (w is int) w],
      dayOfMonth: dayOfMonth == 0 ? null : dayOfMonth,
      until: until,
    );
  }
}
