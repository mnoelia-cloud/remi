// Lo único que ve el widget de Android: cantidades por día, para los próximos
// 30 días. Sin ids, títulos, montos ni fechas de vencimiento. Dart puro.
import 'dart:convert';

import '../domain/models.dart';
import '../domain/today.dart';
import 'summary_cache.dart';

/// Días que se guardan, contando hoy. Pasado el plazo, el widget dice
/// "Abre Remi para ver tu día".
const int kWidgetDays = 30;

/// Clave de los datos en el almacenamiento del widget. La misma que lee
/// `RemiWidgetProvider.kt`.
const String kWidgetDataKey = 'remi_counts';

/// "AAAA-MM-DD" del día de [t] (hora local de pared).
String widgetDayKey(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-'
    '${t.month.toString().padLeft(2, '0')}-'
    '${t.day.toString().padLeft(2, '0')}';

/// Para cada uno de los [days] días desde [now]: `[para hoy, vencidos]`, con la
/// misma cuenta que [summarize] (nada se da por hecho por adelantado).
Map<String, List<int>> widgetCounts(
  Iterable<CachedDue> dues,
  DateTime now, {
  int days = kWidgetDays,
}) {
  final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  final placeholders = [
    for (final d in dues)
      Reminder(
        id: '',
        type: ReminderType.tarea,
        title: '',
        due: d.due,
        allDay: d.allDay,
        updatedAt: epoch,
      ),
  ];
  final out = <String, List<int>>{};
  for (var i = 0; i < days; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    final summary = summarize(placeholders, day);
    out[widgetDayKey(day)] = [summary.hoy.length, summary.vencidos.length];
  }
  return out;
}

/// Texto que guarda el widget: `{"2026-12-22":[3,2], ...}`.
String encodeWidgetCounts(Map<String, List<int>> counts) => jsonEncode(counts);
