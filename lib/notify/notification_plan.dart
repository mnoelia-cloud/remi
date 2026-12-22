// Lógica pura de la reprogramación: qué avisos tiene que haber, con qué id,
// texto y hora, y qué cancelar o programar respecto de lo que ya hay.
import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import '../domain/alerts.dart';
import '../domain/models.dart';
import '../domain/recurrence.dart';
import 'notification_action.dart';
import 'notification_ids.dart';
import 'notification_texts.dart';
import 'time_math.dart';

/// Tipo de notificación (decide botones, canal y prioridad).
enum NoticeStyle {
  /// Aviso de un recordatorio, con "Hecho" y "Posponer 1 h".
  alert,

  /// Aviso pospuesto una hora, con los mismos botones.
  snooze,

  /// Resumen del día, con "Abrir" y "Recordar a las 8:00".
  summary,

  /// Resumen pospuesto a las 8:00, con "Abrir".
  summaryLater,

  /// Aviso informativo sin botones.
  info,

  /// "Revisión del domingo", sin botones.
  review,
}

/// Una notificación a mostrar o programar, ya con su texto. No depende del
/// plugin: la plataforma la traduce a lo de Android o Windows.
class Notice {
  const Notice({
    required this.id,
    required this.title,
    required this.body,
    required this.payload,
    required this.style,
    this.at,
    this.reminderId,
    this.current = false,
    this.sensitive = false,
    this.occurrence,
    this.reminderType,
  });

  final int id;
  final String title;
  final String body;
  final String payload;
  final NoticeStyle style;

  /// Instante en que debe sonar. Null = mostrar ya.
  final tz.TZDateTime? at;

  /// Recordatorio al que pertenece (null en el resumen).
  final String? reminderId;

  /// Pertenece al vencimiento actual del recordatorio (no a uno siguiente de
  /// algo que se repite). Al tocar "Hecho" se cancelan solo estos.
  final bool current;

  /// El texto dice el título (modo detallado): en Android no se muestra en la
  /// pantalla de bloqueo.
  final bool sensitive;

  /// Vencimiento (hora de pared) de la repetición por la que avisa. Va en el
  /// payload y en los botones, para que "Hecho" sepa qué repetición completar.
  final DateTime? occurrence;

  /// Tipo del recordatorio: decide el texto del botón "hecho" ("Tomada",
  /// "Pagado", "Me pagó"...). Null = "Hecho".
  final ReminderType? reminderType;

  /// Botones "hecho" y "Posponer 1 h" (avisos y pospuestos de un recordatorio).
  bool get hasReminderButtons =>
      reminderId != null && (style == NoticeStyle.alert || style == NoticeStyle.snooze);

  /// Texto del botón "hecho" de este aviso.
  String get doneLabel => NotificationTexts.doneLabel(reminderType);

  int get atMs => at?.millisecondsSinceEpoch ?? 0;

  /// Huella del contenido (textos y botones), para saber si cambió sin
  /// guardar el texto.
  int get fingerprint => fnv1a32(
      '${style.name}\n$title\n$body\n$payload\n${hasReminderButtons ? doneLabel : ''}');

  @override
  String toString() => 'Notice($id, ${style.name}, $at)';
}

/// Lo que Remi recuerda de cada aviso programado. Se guarda cifrado y sin
/// textos (solo una huella numérica del contenido y el tipo, para que el
/// aviso pospuesto tenga el mismo botón aunque Remi esté cerrado).
class LedgerEntry {
  const LedgerEntry({
    required this.reminderId,
    required this.atMs,
    this.fingerprint = 0,
    this.snooze = false,
    this.current = false,
    this.type,
  });

  factory LedgerEntry.of(Notice n) => LedgerEntry(
        reminderId: n.reminderId ?? '',
        atMs: n.atMs,
        fingerprint: n.fingerprint,
        snooze: n.style == NoticeStyle.snooze,
        current: n.current,
        type: n.reminderType,
      );

  final String reminderId;
  final int atMs;
  final int fingerprint;
  final bool snooze;
  final bool current;
  final ReminderType? type;

  List<Object> toJson() => [
        reminderId,
        atMs,
        fingerprint,
        (snooze ? 1 : 0) | (current ? 2 : 0),
        if (type case final t?) t.name,
      ];

  static LedgerEntry? fromJson(Object? json) {
    if (json is! List || json.length < 4) return null;
    final [r, at, fp, flags, ...] = json;
    if (r is! String || at is! int || fp is! int || flags is! int) return null;
    final typeName = json.length > 4 ? json[4] : null;
    return LedgerEntry(
      reminderId: r,
      atMs: at,
      fingerprint: fp,
      snooze: flags & 1 != 0,
      current: flags & 2 != 0,
      type: ReminderType.values.where((t) => t.name == typeName).firstOrNull,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LedgerEntry &&
      other.reminderId == reminderId &&
      other.atMs == atMs &&
      other.fingerprint == fingerprint &&
      other.snooze == snooze &&
      other.current == current &&
      other.type == type;

  @override
  int get hashCode => Object.hash(reminderId, atMs, fingerprint, snooze, current, type);
}

/// Tipo de [reminderId] según lo que quedó en el registro (null si no hay).
ReminderType? ledgerTypeOf(Map<int, LedgerEntry> ledger, String reminderId) => ledger.values
    .where((e) => e.reminderId == reminderId && e.type != null)
    .map((e) => e.type)
    .firstOrNull;

/// Codifica el registro de avisos programados (id → entrada).
abstract final class NoticeLedger {
  static String encode(Map<int, LedgerEntry> entries) => jsonEncode({
        'v': 1,
        'e': {for (final e in entries.entries) '${e.key}': e.value.toJson()},
      });

  /// Lee lo que escribió [encode]. Si está dañado, devuelve vacío (lo peor que
  /// pasa es que se reprograma todo).
  static Map<int, LedgerEntry> decode(String? text) {
    if (text == null || text.isEmpty) return {};
    try {
      final json = jsonDecode(text);
      if (json is! Map || json['e'] is! Map) return {};
      final out = <int, LedgerEntry>{};
      (json['e'] as Map).forEach((key, value) {
        final id = int.tryParse('$key');
        final entry = LedgerEntry.fromJson(value);
        if (id != null && entry != null) out[id] = entry;
      });
      return out;
    } on FormatException {
      return {};
    }
  }
}

/// Zona local para programar. [name] es lo que dice el sistema (IANA); si no
/// existe en la base de zonas, usa un desfase fijo ("Etc/GMT+3" es UTC−3) y,
/// si tampoco, UTC. Requiere `tz.initializeTimeZones()` antes.
tz.Location resolveLocalLocation(String? name, Duration offset) {
  if (name != null && name.isNotEmpty && name != 'Etc/Unknown') {
    try {
      return tz.getLocation(name);
    } catch (_) {
      // Sigue con el desfase.
    }
  }
  if (offset.inMinutes % 60 == 0) {
    final h = offset.inHours;
    final fixed = h == 0 ? 'Etc/UTC' : 'Etc/GMT${h > 0 ? '-' : '+'}${h.abs()}';
    try {
      return tz.getLocation(fixed);
    } catch (_) {
      // Sigue con UTC.
    }
  }
  return tz.UTC;
}

/// Instante de una hora de pared en [location]. Las fechas de Remi son hora
/// local de pared: un aviso de las 8:00 suena a las 8:00 del lugar donde está
/// el dispositivo, también después de un cambio de horario o de país.
tz.TZDateTime toInstant(DateTime wall, tz.Location location) => tz.TZDateTime(
      location,
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
      wall.second,
      wall.millisecond,
    );

/// Vencimiento al que pertenece el aviso [a] de [r]. En algo que no se repite
/// es siempre `r.due`; si se repite, puede ser uno siguiente.
///
/// Recorre los vencimientos igual que `plannedAlertsFor`: el actual es
/// `r.due` (aunque se haya pospuesto) y los siguientes salen del ancla de la
/// serie (`r.seriesDue`) con `dayOfMonth` fijado. Nunca devuelve uno anterior
/// a `r.due`.
DateTime occurrenceDueFor(Reminder r, PlannedAlert a) {
  if (!r.repeat.repeats) return r.due;
  final rule = pinDayOfMonth(r.repeat, r.seriesDue);
  // La siguiente a la actual sale del ancla (nextSeriesDue), no de la fecha
  // pospuesta; las demás, una tras otra con la regla fijada.
  DateTime? after(DateTime due, int index) =>
      index == 0 ? nextSeriesDue(r) : nextOccurrence(rule, due);
  if (a.kind == AlertKind.insistir) {
    // El último vencimiento que no es posterior al aviso.
    var current = r.due;
    var next = after(current, 0);
    for (var i = 1; next != null && !next.isAfter(a.at) && i < 4000; i++) {
      if (next.isAfter(current)) current = next;
      next = after(next, i);
    }
    return current;
  }
  DateTime? due = r.due;
  for (var i = 0; due != null && i < 4000; i++) {
    final belongs = a.kind == AlertKind.antes
        ? due.isAfter(a.at)
        : calendarDays(a.at, due) >= 0;
    if (belongs) return due.isBefore(r.due) ? r.due : due;
    due = after(due, i);
  }
  return r.due;
}

/// Avisos que tiene que haber ahora para [reminders], ordenados por hora.
///
/// - Usa `plannedAlertsFor`. Por recordatorio programa los [maxPerReminder]
///   más próximos y, además, todos los que caen dentro de [frequentHorizon]
///   (como mucho [maxPerFrequent]). Así algo que se repite seguido (una
///   medicina diaria, o tres por día) sigue avisando unas dos semanas aunque
///   Remi no se desbloquee, y lo que avisa poco no ocupa lugar de más.
/// - Descarta los que faltan menos de [minLead] (el plugin no acepta horas
///   pasadas) y los que caen a menos de un minuto de un aviso pospuesto del
///   mismo recordatorio ([snoozedAtMs]: id del recordatorio → instante).
/// - Se queda con los [maxTotal] más próximos: Android (y Samsung) limitan
///   las alarmas por app; el resto se programa en una reprogramación siguiente.
List<Notice> planNotices({
  required Iterable<Reminder> reminders,
  required DateTime now,
  required tz.Location location,
  NotificationTexts texts = const NotificationTexts(),
  bool detailed = false,
  int maxTotal = 150,
  int maxPerReminder = 8,
  int maxPerFrequent = 45,
  Duration frequentHorizon = const Duration(days: 14),
  Duration minLead = const Duration(seconds: 5),
  Map<String, int> snoozedAtMs = const {},
}) {
  // [now] es hora de pared, como las fechas: se pasa a instante en la misma zona.
  final earliest =
      toInstant(now, location).millisecondsSinceEpoch + minLead.inMilliseconds;
  final horizonEnd = now.add(frequentHorizon);
  final perReminder = maxPerFrequent > maxPerReminder ? maxPerFrequent : maxPerReminder;
  final candidates = <(PlannedAlert, tz.TZDateTime, Reminder)>[];
  final seen = <String>{};
  for (final r in reminders) {
    if (!r.isActive || !seen.add(r.id)) continue;
    final snoozed = snoozedAtMs[r.id];
    final alerts = plannedAlertsFor(r, now, maxCount: perReminder);
    for (var i = 0; i < alerts.length; i++) {
      final a = alerts[i];
      // Vienen ordenados: pasado el tope y el horizonte, no entra ninguno más.
      if (i >= maxPerReminder && a.at.isAfter(horizonEnd)) break;
      final at = toInstant(a.at, location);
      final ms = at.millisecondsSinceEpoch;
      if (ms < earliest) continue;
      if (snoozed != null && (ms - snoozed).abs() < 60000) continue;
      candidates.add((a, at, r));
    }
  }
  candidates.sort((x, y) {
    final byTime = x.$2.compareTo(y.$2);
    if (byTime != 0) return byTime;
    return NotificationIds.alertKey(x.$1).compareTo(NotificationIds.alertKey(y.$1));
  });
  final chosen = candidates.take(maxTotal < 0 ? 0 : maxTotal).toList();
  final ids = NotificationIds.assign([for (final c in chosen) c.$1]);
  final notices = <Notice>[];
  for (final (a, at, r) in chosen) {
    final occurrence = occurrenceDueFor(r, a);
    final text = texts.alert(r, a, occurrence, detailed: detailed);
    notices.add(Notice(
      id: ids[NotificationIds.alertKey(a)]!,
      at: at,
      title: text.title,
      body: text.body,
      payload: NotificationPayloads.view(r.id, occurrence),
      style: NoticeStyle.alert,
      reminderId: r.id,
      current: occurrence == r.due,
      sensitive: detailed,
      occurrence: occurrence,
      reminderType: r.type,
    ));
  }
  return notices;
}

/// Qué hacer para pasar de lo programado ([ledger]) a lo deseado.
class ReconcilePlan {
  const ReconcilePlan({
    required this.cancel,
    required this.schedule,
    required this.ledger,
    required this.kept,
  });

  /// Ids a cancelar, antes de programar.
  final List<int> cancel;

  /// Avisos a programar (nuevos o cambiados).
  final List<Notice> schedule;

  /// Registro con lo que se conserva. Lo programado con éxito se agrega después.
  final Map<int, LedgerEntry> ledger;

  /// Cuántos avisos ya estaban bien y no se tocan.
  final int kept;
}

/// Compara lo deseado con lo programado.
///
/// - Lo que ya está igual (misma hora y mismo texto) no se toca.
/// - Nunca cancela avisos cuya hora ya pasó: cancelar también borraría la
///   notificación que se está viendo.
/// - Los pospuestos siguen mientras su recordatorio esté en [activeIds].
/// - Con [pendingIds] (lo que el sistema tiene programado de verdad, si se
///   puede saber), reprograma lo que falte y cancela ids huérfanos de Remi.
/// - Si un id ya estaba programado, lo cancela antes de programarlo de nuevo
///   (en Windows, programar dos veces el mismo id lo duplica).
/// - Con [rescheduleAll] vuelve a programar todos los avisos (no los
///   pospuestos), por ejemplo al recibir el permiso de alarmas exactas.
ReconcilePlan reconcile({
  required List<Notice> desired,
  required Map<int, LedgerEntry> ledger,
  required int nowMs,
  required Set<String> activeIds,
  Set<int>? pendingIds,
  bool rescheduleAll = false,
}) {
  final next = <int, LedgerEntry>{};
  final cancel = <int>{};
  final schedule = <Notice>[];
  final desiredIds = {for (final n in desired) n.id};
  var kept = 0;

  for (final MapEntry(key: id, value: e) in ledger.entries) {
    if (!e.snooze || desiredIds.contains(id)) continue;
    final future = e.atMs > nowMs;
    final present = pendingIds == null || pendingIds.contains(id);
    if (future && present && activeIds.contains(e.reminderId)) {
      next[id] = e;
      kept++;
    } else if (future) {
      cancel.add(id);
    }
  }

  for (final n in desired) {
    final old = ledger[n.id];
    final present = pendingIds == null || pendingIds.contains(n.id);
    if (!rescheduleAll &&
        old != null &&
        !old.snooze &&
        old.atMs == n.atMs &&
        old.fingerprint == n.fingerprint &&
        present) {
      next[n.id] = LedgerEntry.of(n);
      kept++;
      continue;
    }
    if ((old != null && old.atMs > nowMs) || (pendingIds?.contains(n.id) ?? false)) {
      cancel.add(n.id);
    }
    schedule.add(n);
  }

  for (final MapEntry(key: id, value: e) in ledger.entries) {
    if (e.snooze || desiredIds.contains(id)) continue;
    if (e.atMs > nowMs) cancel.add(id);
  }

  if (pendingIds != null) {
    for (final id in pendingIds) {
      if (NotificationIds.isManaged(id) &&
          !desiredIds.contains(id) &&
          !next.containsKey(id)) {
        cancel.add(id);
      }
    }
  }

  return ReconcilePlan(
    cancel: cancel.toList()..sort(),
    schedule: schedule,
    ledger: next,
    kept: kept,
  );
}

/// Ids del vencimiento actual de [reminderId] que todavía no sonaron
/// (incluido su pospuesto). Es lo que se cancela al tocar "Hecho".
List<int> currentOccurrenceIds(
  Map<int, LedgerEntry> ledger,
  String reminderId,
  int nowMs,
) =>
    [
      for (final MapEntry(key: id, value: e) in ledger.entries)
        if (e.reminderId == reminderId && e.current && e.atMs > nowMs) id,
    ]..sort();
