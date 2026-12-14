// Textos en español para fechas, montos, repeticiones y avisos.
// Funciones puras: no dependen de la configuración regional del sistema.
import '../domain/models.dart';
import '../domain/money.dart';

const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _diasCortos = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];
const _mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

String _two(int n) => n.toString().padLeft(2, '0');

/// Medianoche del día de [d].
DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

/// Días de calendario de [from] a [to] (0 = mismo día, -1 = ayer). Sin errores por cambio de hora.
int dayDiff(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// "08:00".
String hm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

/// "mar 15 dic"; con [now] agrega el año si no es el actual ("mar 5 ene 2027").
String shortDate(DateTime d, {DateTime? now}) {
  final base = '${_diasCortos[d.weekday - 1]} ${d.day} ${_mesesCortos[d.month - 1]}';
  return now != null && now.year != d.year ? '$base ${d.year}' : base;
}

/// "25 nov"; con [now] agrega el año si no es el actual ("5 ene 2027").
String dayMonth(DateTime d, {DateTime? now}) {
  final base = '${d.day} ${_mesesCortos[d.month - 1]}';
  return now != null && now.year != d.year ? '$base ${d.year}' : base;
}

/// "sábado 12 de diciembre"; con [now] agrega el año si no es el actual.
String longDate(DateTime d, {DateTime? now}) {
  final base = '${_dias[d.weekday - 1]} ${d.day} de ${_meses[d.month - 1]}';
  return now != null && now.year != d.year ? '$base de ${d.year}' : base;
}

/// Nombre del mes: "enero".
String monthName(int month) => _meses[month - 1];

/// Primera letra en mayúscula.
String capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Vencido: activo y con fecha anterior a hoy.
bool isOverdue(Reminder r, DateTime now) => r.isActive && r.due.isBefore(startOfDay(now));

/// Fecha relativa corta para las filas: "hace 2 días", "ayer", "08:00", "hoy",
/// "mañana", "mar 15 dic", "en 20 días".
String relativeDue(Reminder r, DateTime now) {
  final n = dayDiff(now, r.due);
  if (n == 0) return r.allDay ? 'hoy' : hm(r.due);
  if (n == -1) return 'ayer';
  if (n < 0) return 'hace ${-n} días';
  if (n == 1) return r.allDay ? 'mañana' : 'mañana ${hm(r.due)}';
  if (n < 14) return shortDate(r.due);
  if (n <= 60) return 'en $n días';
  return shortDate(r.due, now: now);
}

/// Línea de vencimiento del detalle: "mar 15 dic · 08:00 · hace 2 días".
String dueLine(Reminder r, DateTime now) {
  final parts = <String>[shortDate(r.due, now: now)];
  if (!r.allDay) parts.add(hm(r.due));
  if (r.allDay) parts.add('todo el día');
  final n = dayDiff(now, r.due);
  if (isOverdue(r, now)) {
    parts.add(n == -1 ? 'ayer' : 'hace ${-n} días');
  } else if (n == 0) {
    parts.add('hoy');
  } else if (n == 1) {
    parts.add('mañana');
  }
  return parts.join(' · ');
}

/// Símbolo de la moneda: "$" (pesos) o "US$" (dólares), como [moneyText].
String currencySymbol(String currency) => switch (currency.toUpperCase()) {
  'USD' => r'US$',
  'ARS' => r'$',
  final other => other,
};

/// Lo que se ve en lugar de un monto con el ojito cerrado.
const String kHiddenAmount = '••••';

/// Monto en centavos, igual que en los avisos y los mensajes ([moneyText]):
/// "$ 1.234,50", "$ 300", "US$ 200", "−$ 100".
String formatMoney(int cents, {String currency = 'ARS'}) => moneyText(cents, currency);

/// Lee un monto escrito a mano ("1.234,50", "1234.5", "$ 40", "40,5") y lo
/// devuelve en centavos. Null si no es un número positivo válido.
int? parseMoneyCents(String input) {
  var s = input.replaceAll(RegExp(r'US\$|[\s$€]', caseSensitive: false), '');
  if (s.isEmpty) return null;
  final lastDot = s.lastIndexOf('.');
  final lastComma = s.lastIndexOf(',');
  String intPart;
  var decPart = '';
  if (lastDot >= 0 && lastComma >= 0) {
    // El último separador es el decimal; el otro agrupa miles.
    final decSep = lastDot > lastComma ? '.' : ',';
    final groupSep = decSep == '.' ? ',' : '.';
    final at = s.lastIndexOf(decSep);
    intPart = s.substring(0, at).replaceAll(groupSep, '');
    decPart = s.substring(at + 1);
  } else if (lastDot >= 0 || lastComma >= 0) {
    final sep = lastDot >= 0 ? '.' : ',';
    final parts = s.split(sep);
    final tail = parts.last;
    if (parts.length > 2 || tail.length == 3) {
      // "1.234" o "1.234.567": separador de miles.
      if (parts.skip(1).any((p) => p.length != 3)) return null;
      intPart = parts.join();
    } else {
      intPart = parts.first;
      decPart = tail;
    }
  } else {
    intPart = s;
  }
  if (intPart.isEmpty) intPart = '0';
  if (!RegExp(r'^\d+$').hasMatch(intPart)) return null;
  if (decPart.isNotEmpty && !RegExp(r'^\d{1,2}$').hasMatch(decPart)) return null;
  if (intPart.length > 13) return null;
  final cents = int.parse(intPart) * 100 + (decPart.isEmpty ? 0 : int.parse(decPart.padRight(2, '0')));
  return cents > 0 ? cents : null;
}

/// Texto para escribir el monto en un campo: "1234,50" (sin puntos de miles).
String moneyInputText(int cents) {
  final units = cents ~/ 100;
  final rest = cents % 100;
  return rest == 0 ? '$units' : '$units,${_two(rest)}';
}

/// "Cada mes, el día 19", "Cada 2 semanas (lun y jue)", "Cada año, hasta el 5 ene 2027".
/// Null si no se repite.
String? describeRepeat(RepeatRule rule, DateTime due) {
  if (!rule.repeats) return null;
  final n = rule.interval < 1 ? 1 : rule.interval;
  String every(String one, String many) => n == 1 ? 'Cada $one' : 'Cada $n $many';
  var text = switch (rule.freq) {
    RepeatFreq.ninguna => '',
    RepeatFreq.diaria => every('día', 'días'),
    RepeatFreq.semanal => every('semana', 'semanas'),
    RepeatFreq.mensual => '${every('mes', 'meses')}, el día ${rule.dayOfMonth ?? due.day}',
    RepeatFreq.anual => every('año', 'años'),
  };
  if (rule.freq == RepeatFreq.semanal && rule.weekdays.isNotEmpty) {
    final days = [for (final d in rule.weekdays) if (d >= 1 && d <= 7) _diasCortos[d - 1]];
    if (days.isNotEmpty) {
      final joined = days.length == 1 ? days.first : '${days.sublist(0, days.length - 1).join(', ')} y ${days.last}';
      text = '$text ($joined)';
    }
  }
  if (rule.until != null) text = '$text, hasta el ${shortDate(rule.until!, now: due)}';
  return text;
}

/// Etiqueta corta de cada frecuencia, para elegirla.
String repeatFreqLabel(RepeatFreq f) => switch (f) {
  RepeatFreq.ninguna => 'No se repite',
  RepeatFreq.diaria => 'Cada día',
  RepeatFreq.semanal => 'Cada semana',
  RepeatFreq.mensual => 'Cada mes',
  RepeatFreq.anual => 'Cada año',
};

/// Avisos por defecto de cada tipo, como los explica el plan.
String defaultAlertsText(ReminderType t) => switch (t) {
  ReminderType.fecha => '3 días antes a las 9:00 · el día a las 8:00',
  ReminderType.meDeben => 'El día del vencimiento · luego cada 3 días',
  ReminderType.debo => '2 días antes · el día',
  ReminderType.factura => '3 días antes · el día',
  ReminderType.tarea => 'A la hora elegida',
  ReminderType.medicina => 'En cada toma',
  ReminderType.documento => '30 días antes · 7 días antes',
  // El vencimiento de un préstamo es el día de pedirlo de vuelta.
  ReminderType.prestado => 'El día de pedirlo de vuelta · luego cada semana',
};

/// Avisos de [r]: los del tipo o los propios ("1 día antes · a la hora").
String describeAlerts(Reminder r) {
  final offsets = r.alertOffsetsMinutes;
  if (offsets == null) return defaultAlertsText(r.type);
  if (offsets.isEmpty) return 'Sin avisos';
  return offsets.map(describeOffset).join(' · ');
}

/// "a la hora", "2 días antes", "3 h antes", "15 min antes", "1 semana después".
String describeOffset(int minutes) {
  if (minutes == 0) return 'a la hora';
  final after = minutes < 0;
  final m = minutes.abs();
  final String amount;
  if (m % (7 * 1440) == 0) {
    final w = m ~/ (7 * 1440);
    amount = w == 1 ? '1 semana' : '$w semanas';
  } else if (m % 1440 == 0) {
    final d = m ~/ 1440;
    amount = d == 1 ? '1 día' : '$d días';
  } else if (m % 60 == 0) {
    amount = '${m ~/ 60} h';
  } else {
    amount = '$m min';
  }
  return after ? '$amount después' : '$amount antes';
}

/// Monto que se muestra en la fila y el detalle: el de la factura, o el saldo
/// de una deuda activa (monto menos [payments]). Una deuda ya hecha muestra su
/// monto original, no "$ 0".
int? displayAmount(Reminder r, [Iterable<Payment> payments = const []]) {
  if (!r.type.hasAmount || r.amountCents == null) return null;
  return r.type.isDebt && r.isActive ? balanceCents(r, payments) : r.amountCents;
}
