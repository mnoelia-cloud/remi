// Revisión del domingo: qué domingos hay que programar y con qué id. Lógica
// pura. Windows no admite avisos que se repiten, así que en los dos sistemas se
// programan por adelantado los próximos domingos, uno por uno.
import 'dart:convert';

import 'time_math.dart';

/// Hora del aviso (domingos).
const int kReviewHour = 19;

/// Domingos que quedan programados por adelantado. Se completan cada vez que
/// Remi se abre (aunque quede bloqueado) y, en la PC, cada día en la bandeja.
const int kReviewWeeks = 12;

/// Ids propios, lejos de los fijos (1..4) y de los de recordatorios, así la
/// reprogramación de recordatorios no los borra ni los duplica.
const int kReviewIdBase = 0x2000;
const int kReviewIdSpan = 128;

bool isReviewId(int id) => id >= kReviewIdBase && id < kReviewIdBase + kReviewIdSpan;

/// Id estable del domingo [sunday]: depende solo de la fecha.
int reviewId(DateTime sunday) =>
    kReviewIdBase + calendarDays(DateTime(2000, 1, 2), sunday) ~/ 7 % kReviewIdSpan;

/// Los próximos [weeks] domingos a las 19:00 posteriores a [now] (con unos
/// segundos de margen: no se puede programar en el pasado).
List<DateTime> upcomingReviews(DateTime now, {int weeks = kReviewWeeks}) {
  final earliest = now.add(const Duration(seconds: 5));
  var offset = DateTime.sunday - now.weekday; // weekday: lunes 1 ... domingo 7
  if (!DateTime(now.year, now.month, now.day + offset, kReviewHour).isAfter(earliest)) {
    offset += 7;
  }
  return [
    for (var i = 0; i < weeks; i++)
      DateTime(now.year, now.month, now.day + offset + 7 * i, kReviewHour),
  ];
}

/// Lo programado: id → instante en milisegundos.
String encodeReviews(Map<int, int> scheduled) =>
    jsonEncode({for (final e in scheduled.entries) '${e.key}': e.value});

Map<int, int> decodeReviews(String? text) {
  if (text == null || text.isEmpty) return {};
  try {
    final json = jsonDecode(text);
    if (json is! Map) return {};
    final out = <int, int>{};
    json.forEach((key, value) {
      final id = int.tryParse('$key');
      if (id != null && isReviewId(id) && value is int) out[id] = value;
    });
    return out;
  } on FormatException {
    return {};
  }
}
