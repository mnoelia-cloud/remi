// Fusión de filas para la sincronización (fase 3). Dueño: data-engineer (toca
// los modelos); lo usan lib/data y security-sync-engineer (protocolo y respaldo).
//
// Cada fila viaja entera como un [SyncRow]: sus campos (valores simples de
// JSON), el sello (milisegundos UTC) de la última vez que se cambió cada campo y
// el dispositivo que hizo el último cambio. Al fusionar dos versiones de la misma
// fila, para cada campo gana el sello mayor. La función es pura, commutativa,
// asociativa e idempotente: todos los dispositivos terminan con lo mismo sin
// importar el orden en que se sincronicen.
library;

import 'dart:convert';

import '../domain/models.dart' show kMaxPhotoBytes;

/// Tipo de fila que se sincroniza. `local_settings` y `devices` nunca.
enum SyncKind {
  reminder,
  person,
  payment,
  dose,
  attachment;

  /// Nombre estable en el JSON (no cambiar).
  String get wire => name;

  static SyncKind? fromWire(Object? s) {
    for (final k in values) {
      if (k.name == s) return k;
    }
    return null;
  }
}

/// Campos que se fusionan por separado en cada tipo de fila. Son las claves
/// estables de `SyncRow.fields` y `SyncRow.stamps` (y del JSON): no renombrar.
/// `deleted` es un campo más, así que borrar y editar se resuelven por sello.
const Map<SyncKind, List<String>> kSyncFields = {
  SyncKind.reminder: [
    'type', 'title', 'notes', 'listName', 'due', 'timeZone', 'allDay',
    'repeatFreq', 'repeatInterval', 'repeatWeekdays', 'repeatDayOfMonth', 'repeatUntil',
    'alertOffsets', 'status', 'personId', 'amountCents', 'currency', 'deleted',
    'spawnedFrom', 'anchorDue', 'anchorAllDay',
    'doseTimes', 'doseUnits', 'stockWarnDays', 'lentOn',
  ],
  SyncKind.person: ['name', 'phone', 'notes', 'deleted'],
  SyncKind.payment: ['reminderId', 'amountCents', 'date', 'note', 'deleted', 'fromComplete'],
  SyncKind.dose: [
    'reminderId', 'at', 'kind', 'units', 'deleted',
    'prevDue', 'prevAllDay', 'prevAnchorDue', 'prevAnchorAllDay',
  ],
  SyncKind.attachment: ['reminderId', 'mime', 'data', 'createdAt', 'deleted'],
};

/// Largo máximo del base64 de una foto (el único campo que puede pasar de
/// [kMaxSyncTextLength]).
const int kMaxPhotoBase64Length = ((kMaxPhotoBytes + 2) ~/ 3) * 4;

/// Largo máximo de cualquier otro texto de una fila.
const int kMaxSyncTextLength = 256 * 1024;

/// Un sello se acepta como máximo este tiempo en el futuro respecto del reloj
/// local; más allá se recorta (un reloj mal puesto no debe ganar para siempre).
const int kMaxFutureStampMs = 5 * 60 * 1000;

/// Una fila lista para viajar o fusionarse.
class SyncRow {
  const SyncRow({
    required this.kind,
    required this.id,
    required this.fields,
    required this.stamps,
    required this.originDevice,
  });

  final SyncKind kind;
  final String id;

  /// Valores de cada campo de [kSyncFields]: solo `null`, `String`, `int` o `bool`.
  final Map<String, Object?> fields;

  /// Milisegundos UTC del último cambio de cada campo.
  final Map<String, int> stamps;

  /// Dispositivo que hizo el cambio más reciente de la fila.
  final String originDevice;

  /// Sello más reciente de la fila (0 si no tiene campos).
  int get updatedAt {
    var m = 0;
    for (final f in kSyncFields[kind]!) {
      final s = stamps[f];
      if (fields.containsKey(f) && s != null && s > m) m = s;
    }
    return m;
  }

  /// JSON con claves estables: `k` tipo, `id`, `f` campos, `s` sellos, `o` origen.
  Map<String, Object?> toJson() => {
        'k': kind.wire,
        'id': id,
        'f': {for (final f in kSyncFields[kind]!) if (fields.containsKey(f)) f: fields[f]},
        's': {
          for (final f in kSyncFields[kind]!)
            if (fields.containsKey(f)) f: stamps[f] ?? 0,
        },
        'o': originDevice,
      };

  /// Lee lo que escribió [toJson]. Lo que llega de otro dispositivo no es de
  /// confianza: cualquier cosa fuera de forma lanza [FormatException] (sin
  /// incluir datos). Los campos desconocidos (de una versión más nueva) se ignoran.
  factory SyncRow.fromJson(Object? json) {
    const bad = FormatException('Fila de sincronización inválida.');
    if (json is! Map) throw bad;
    final kind = SyncKind.fromWire(json['k']);
    final id = json['id'];
    final origin = json['o'];
    final f = json['f'];
    final s = json['s'];
    if (kind == null || id is! String || id.isEmpty || id.length > 128) throw bad;
    if (origin is! String || origin.length > 128) throw bad;
    if (f is! Map || s is! Map) throw bad;
    final fields = <String, Object?>{};
    final stamps = <String, int>{};
    for (final name in kSyncFields[kind]!) {
      if (!f.containsKey(name)) continue;
      final v = f[name];
      if (v != null && v is! bool && v is! int && v is! String) throw bad;
      final maxLength = kind == SyncKind.attachment && name == 'data'
          ? kMaxPhotoBase64Length
          : kMaxSyncTextLength;
      if (v is String && v.length > maxLength) throw bad;
      final st = s[name];
      if (st is! int || st < 0) throw bad;
      fields[name] = v;
      stamps[name] = st;
    }
    return SyncRow(kind: kind, id: id, fields: fields, stamps: stamps, originDevice: origin);
  }

  /// Igualdad por contenido (solo campos conocidos).
  @override
  bool operator ==(Object other) =>
      other is SyncRow &&
      other.kind == kind &&
      other.id == id &&
      other.originDevice == originDevice &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => Object.hash(kind, id, originDevice, jsonEncode(toJson()));

  /// Sin valores: son datos personales y no van a los registros.
  @override
  String toString() => 'SyncRow(${kind.name}, $id)';
}

/// Fusiona dos versiones de la misma fila (mismo tipo e id).
///
/// - Cada campo: gana el sello mayor. En empate gana el valor mayor en orden
///   canónico (JSON): es determinista en los dos lados y hace la fusión
///   commutativa, asociativa e idempotente.
/// - Los sellos más de [kMaxFutureStampMs] por delante de [now] se recortan.
/// - Un campo que solo tiene un lado se toma tal cual; los campos que no están en
///   [kSyncFields] se descartan.
/// - `originDevice` del resultado: el del lado con el sello más reciente (en
///   empate, el mayor).
SyncRow mergeRows(SyncRow a, SyncRow b, {DateTime? now}) {
  if (a.kind != b.kind || a.id != b.id) {
    throw ArgumentError('Solo se fusionan versiones de la misma fila.');
  }
  final limit = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch + kMaxFutureStampMs;
  int stampOf(SyncRow r, String f) {
    final s = r.stamps[f] ?? 0;
    return s > limit ? limit : s;
  }

  final fields = <String, Object?>{};
  final stamps = <String, int>{};
  for (final f in kSyncFields[a.kind]!) {
    final ha = a.fields.containsKey(f);
    final hb = b.fields.containsKey(f);
    if (!ha && !hb) continue;
    if (ha && !hb) {
      fields[f] = a.fields[f];
      stamps[f] = stampOf(a, f);
    } else if (hb && !ha) {
      fields[f] = b.fields[f];
      stamps[f] = stampOf(b, f);
    } else {
      final sa = stampOf(a, f);
      final sb = stampOf(b, f);
      // Valores iguales no se codifican: una foto pesa cientos de KB.
      final bWins = sb > sa ||
          (sb == sa &&
              a.fields[f] != b.fields[f] &&
              _canon(b.fields[f]).compareTo(_canon(a.fields[f])) > 0);
      fields[f] = bWins ? b.fields[f] : a.fields[f];
      stamps[f] = bWins ? sb : sa;
    }
  }

  var ma = 0, mb = 0;
  for (final f in kSyncFields[a.kind]!) {
    if (a.fields.containsKey(f)) ma = ma > stampOf(a, f) ? ma : stampOf(a, f);
    if (b.fields.containsKey(f)) mb = mb > stampOf(b, f) ? mb : stampOf(b, f);
  }
  final String origin;
  if (ma != mb) {
    origin = ma > mb ? a.originDevice : b.originDevice;
  } else {
    origin = a.originDevice.compareTo(b.originDevice) >= 0 ? a.originDevice : b.originDevice;
  }
  return SyncRow(kind: a.kind, id: a.id, fields: fields, stamps: stamps, originDevice: origin);
}

String _canon(Object? v) => jsonEncode(v);
