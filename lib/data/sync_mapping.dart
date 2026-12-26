// Del dominio a los campos de sincronización y de vuelta, y sellado por campo.
// Los valores de los campos usan la misma codificación que la base (fechas de
// pared en texto de ancho fijo, enums por nombre, listas separadas por comas).
import 'dart:convert';
import 'dart:typed_data';

import '../domain/doses.dart' show normalizeDoseTimes;
import '../domain/models.dart';
import '../sync/merge.dart';
import 'wall_clock.dart';

const FormatException _bad = FormatException('Fila de sincronización inválida.');

// ---- Dominio → campos ----

/// Campos de [r]. [spawnedFrom]: el recordatorio cuyo "Hecho" lo creó (interno).
Map<String, Object?> reminderFields(Reminder r, {String? spawnedFrom}) {
  final until = r.repeat.until;
  final anchor = r.anchorDue;
  return {
    'type': r.type.name,
    'title': r.title,
    'notes': r.notes,
    'listName': r.listName,
    'due': formatWallClock(r.due),
    'timeZone': r.timeZone,
    'allDay': r.allDay,
    'repeatFreq': r.repeat.freq.name,
    'repeatInterval': r.repeat.interval,
    'repeatWeekdays': r.repeat.weekdays.join(','),
    'repeatDayOfMonth': r.repeat.dayOfMonth,
    'repeatUntil': until == null ? null : formatWallClock(until),
    'alertOffsets': r.alertOffsetsMinutes?.join(','),
    'status': r.status.name,
    'personId': r.personId,
    'amountCents': r.amountCents,
    'currency': r.currency,
    'deleted': r.deleted,
    'spawnedFrom': spawnedFrom,
    'anchorDue': anchor == null ? null : formatWallClock(anchor),
    'anchorAllDay': anchor != null && r.anchorAllDay,
    'doseTimes': r.doseTimes.join(','),
    'doseUnits': r.doseUnits,
    'stockWarnDays': r.stockWarnDays,
    'lentOn': r.lentOn == null ? null : formatWallClock(r.lentOn!),
  };
}

Map<String, Object?> doseFields(DoseEntry d) => {
      'reminderId': d.reminderId,
      'at': formatWallClock(d.at),
      'kind': d.kind.name,
      'units': d.units,
      'deleted': d.deleted,
      'prevDue': d.prevDue == null ? null : formatWallClock(d.prevDue!),
      'prevAllDay': d.prevAllDay,
      'prevAnchorDue': d.prevAnchorDue == null ? null : formatWallClock(d.prevAnchorDue!),
      'prevAnchorAllDay': d.prevAnchorAllDay,
    };

Map<String, Object?> attachmentFields(Attachment a) => {
      'reminderId': a.reminderId,
      'mime': a.mime,
      'data': base64Encode(a.bytes),
      'createdAt': a.createdAt.millisecondsSinceEpoch,
      'deleted': a.deleted,
    };

Map<String, Object?> personFields(Person p) => {
      'name': p.name,
      'phone': p.phone,
      'notes': p.notes,
      'deleted': p.deleted,
    };

Map<String, Object?> paymentFields(Payment p) => {
      'reminderId': p.reminderId,
      'amountCents': p.amountCents,
      'date': formatWallClock(p.date),
      'note': p.note,
      'deleted': p.deleted,
      'fromComplete': p.fromComplete,
    };

// ---- Campos → dominio (los valores pueden venir de otro dispositivo) ----

Reminder reminderFromFields(
  String id,
  Map<String, Object?> f, {
  required int updatedAtMs,
  required String originDevice,
}) {
  final r = _Reader(f);
  final anchor = r.strN('anchorDue');
  final until = r.strN('repeatUntil');
  final offsets = r.strN('alertOffsets');
  return Reminder(
    id: id,
    type: _byName(ReminderType.values, r.str('type', 'tarea'), ReminderType.tarea),
    title: r.str('title', ''),
    notes: r.str('notes', ''),
    listName: r.str('listName', 'Personal'),
    due: parseWallClock(r.req<String>('due')),
    timeZone: r.str('timeZone', ''),
    allDay: r.flag('allDay'),
    repeat: RepeatRule(
      freq: _byName(RepeatFreq.values, r.str('repeatFreq', 'ninguna'), RepeatFreq.ninguna),
      interval: r.intOr('repeatInterval', 1),
      weekdays: _intList(r.str('repeatWeekdays', '')),
      dayOfMonth: r.intN('repeatDayOfMonth'),
      until: until == null ? null : parseWallClock(until),
    ),
    alertOffsetsMinutes: offsets == null ? null : _intList(offsets),
    status: _byName(ReminderStatus.values, r.str('status', 'activo'), ReminderStatus.activo),
    personId: r.strN('personId'),
    amountCents: r.intN('amountCents'),
    currency: r.str('currency', 'ARS'),
    updatedAt: utcMillis(updatedAtMs),
    originDevice: originDevice,
    deleted: r.flag('deleted'),
    anchorDue: anchor == null ? null : parseWallClock(anchor),
    anchorAllDay: anchor != null && r.flag('anchorAllDay'),
    doseTimes: normalizeDoseTimes(_intList(r.str('doseTimes', ''))),
    doseUnits: r.intOr('doseUnits', 1),
    stockWarnDays: r.intOr('stockWarnDays', 5),
    lentOn: _date(r.strN('lentOn')),
  );
}

DoseEntry doseFromFields(
  String id,
  Map<String, Object?> f, {
  required int updatedAtMs,
  required String originDevice,
}) {
  final r = _Reader(f);
  return DoseEntry(
    id: id,
    reminderId: r.req<String>('reminderId'),
    at: parseWallClock(r.req<String>('at')),
    // Un tipo desconocido no debe gastar stock.
    kind: _byName(DoseKind.values, r.str('kind', 'salteada'), DoseKind.salteada),
    units: r.intOr('units', 0),
    updatedAt: utcMillis(updatedAtMs),
    originDevice: originDevice,
    deleted: r.flag('deleted'),
    prevDue: _date(r.strN('prevDue')),
    prevAllDay: r.flag('prevAllDay'),
    prevAnchorDue: _date(r.strN('prevAnchorDue')),
    prevAnchorAllDay: r.flag('prevAnchorAllDay'),
  );
}

/// Rechaza (con [FormatException]) una foto que no sea base64, pase de
/// [kMaxPhotoBytes] o esté viva sin contenido.
Attachment attachmentFromFields(
  String id,
  Map<String, Object?> f, {
  required int updatedAtMs,
  required String originDevice,
}) {
  final r = _Reader(f);
  final deleted = r.flag('deleted');
  final data = r.str('data', '');
  if (data.length > kMaxPhotoBase64Length) throw _bad;
  final Uint8List bytes = base64Decode(data);
  if (bytes.length > kMaxPhotoBytes || (!deleted && bytes.isEmpty)) throw _bad;
  return Attachment(
    id: id,
    reminderId: r.req<String>('reminderId'),
    mime: r.str('mime', ''),
    bytes: bytes,
    createdAt: utcMillis(r.intOr('createdAt', 0)),
    updatedAt: utcMillis(updatedAtMs),
    originDevice: originDevice,
    deleted: deleted,
  );
}

DateTime? _date(String? s) => s == null ? null : parseWallClock(s);

Person personFromFields(
  String id,
  Map<String, Object?> f, {
  required int updatedAtMs,
  required String originDevice,
}) {
  final r = _Reader(f);
  return Person(
    id: id,
    name: r.str('name', ''),
    phone: r.str('phone', ''),
    notes: r.str('notes', ''),
    updatedAt: utcMillis(updatedAtMs),
    originDevice: originDevice,
    deleted: r.flag('deleted'),
  );
}

Payment paymentFromFields(
  String id,
  Map<String, Object?> f, {
  required int updatedAtMs,
  required String originDevice,
}) {
  final r = _Reader(f);
  return Payment(
    id: id,
    reminderId: r.req<String>('reminderId'),
    amountCents: r.req<int>('amountCents'),
    date: parseWallClock(r.req<String>('date')),
    note: r.str('note', ''),
    updatedAt: utcMillis(updatedAtMs),
    originDevice: originDevice,
    deleted: r.flag('deleted'),
    fromComplete: r.flag('fromComplete'),
  );
}

/// La fila que llega de otro dispositivo, en su forma canónica: pasa por el
/// dominio y vuelve (codificación única de cada valor, todos los campos con su
/// valor por omisión si faltaban, sello 0 para los que faltaban). Lanza
/// [FormatException] si un valor no es válido; así nada raro llega a la base.
SyncRow canonicalRow(SyncRow row) {
  final ms = row.updatedAt;
  final Map<String, Object?> fields;
  switch (row.kind) {
    case SyncKind.reminder:
      fields = reminderFields(
        reminderFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice),
        spawnedFrom: _Reader(row.fields).strN('spawnedFrom'),
      );
    case SyncKind.person:
      fields = personFields(
          personFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice));
    case SyncKind.payment:
      fields = paymentFields(
          paymentFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice));
    case SyncKind.dose:
      fields = doseFields(
          doseFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice));
    case SyncKind.attachment:
      fields = attachmentFields(
          attachmentFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice));
  }
  return SyncRow(
    kind: row.kind,
    id: row.id,
    fields: fields,
    // Un campo que la fila no traía (versión anterior) nunca gana: sello 0.
    stamps: {for (final f in fields.keys) f: row.fields.containsKey(f) ? row.stamps[f] ?? 0 : 0},
    originDevice: row.originDevice,
  );
}

// ---- Sellos por campo ----

/// Sellos tras guardar: los campos que cambiaron llevan [at] (milisegundos UTC)
/// y los demás conservan el suyo. Un campo cambiado nunca queda con un sello
/// menor o igual al anterior (así el cambio local siempre gana lo ya conocido),
/// salvo que el anterior esté más de 5 minutos en el futuro de [at] (reloj mal
/// puesto): entonces el nuevo es [at].
/// Sin versión anterior ([oldFields] null), todos llevan [at].
Map<String, int> sealStamps({
  required Map<String, Object?>? oldFields,
  required Map<String, int> oldStamps,
  required Map<String, Object?> newFields,
  required int at,
}) {
  final out = <String, int>{};
  for (final e in newFields.entries) {
    final prev = oldStamps[e.key];
    final unchanged = oldFields != null && oldFields.containsKey(e.key) && oldFields[e.key] == e.value;
    if (unchanged && prev != null) {
      out[e.key] = prev;
    } else {
      out[e.key] = (prev != null && prev >= at && prev <= at + kMaxFutureStampMs) ? prev + 1 : at;
    }
  }
  return out;
}

/// Sellos como JSON estable (campos ordenados) para la columna `field_stamps`.
String encodeStamps(Map<String, int> stamps) =>
    jsonEncode({for (final k in (stamps.keys.toList()..sort())) k: stamps[k]});

/// Lee `field_stamps`; lo ilegible o ausente da un mapa vacío (el sello de
/// cada campo cae entonces al `updated_at` de la fila).
Map<String, int> decodeStamps(String? json) {
  if (json == null || json.isEmpty) return {};
  try {
    final d = jsonDecode(json);
    if (d is! Map) return {};
    return {
      for (final e in d.entries)
        if (e.key is String && e.value is int) e.key as String: e.value as int,
    };
  } on FormatException {
    return {};
  }
}

/// [stamps] completos para [fields]: lo que falta toma [fallback].
Map<String, int> fillStamps(Map<String, Object?> fields, Map<String, int> stamps, int fallback) =>
    {for (final f in fields.keys) f: stamps[f] ?? fallback};

// ---- Interno ----

T _byName<T extends Enum>(List<T> values, String name, T fallback) =>
    values.asNameMap()[name] ?? fallback;

List<int> _intList(String s) => [
      for (final part in s.split(',')) ?int.tryParse(part.trim()),
    ];

class _Reader {
  _Reader(this.m);
  final Map<String, Object?> m;

  T req<T>(String k) {
    final v = m[k];
    if (v is T) return v;
    throw _bad;
  }

  String str(String k, String def) {
    final v = m[k];
    if (v == null) return def;
    if (v is String) return v;
    throw _bad;
  }

  String? strN(String k) {
    final v = m[k];
    if (v == null) return null;
    if (v is String) return v;
    throw _bad;
  }

  int? intN(String k) {
    final v = m[k];
    if (v == null) return null;
    if (v is int) return v;
    throw _bad;
  }

  int intOr(String k, int def) => intN(k) ?? def;

  bool flag(String k) {
    final v = m[k];
    if (v == null) return false;
    if (v is bool) return v;
    throw _bad;
  }
}
