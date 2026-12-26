// Escritura rápida (fase 4): una frase en español rioplatense se convierte en un
// borrador de recordatorio. Reglas fijas, sin IA ni internet. Nunca guarda nada:
// la pantalla abre el editor con estos datos para revisarlos. Dueño: data-engineer.
//
// Cómo se lee la frase: cada parte reconocida (repetición, hora, fecha, monto) se
// "consume" y no vuelve a mirarse, así un número de la fecha o la hora nunca es
// el monto. Lo que sobra es el título.
import 'doses.dart';
import 'models.dart';

/// Borrador que sale de una frase.
class QuickEntry {
  const QuickEntry({
    required this.type,
    required this.title,
    required this.due,
    this.allDay = true,
    this.repeat = RepeatRule.none,
    this.amountCents,
    this.currency = 'ARS',
    this.personId,
    this.personName,
    this.listName = 'Personal',
    this.doseTimes = const [],
  });

  /// Horarios de las tomas ("cada 8 horas"), en minutos desde las 00:00.
  final List<int> doseTimes;

  final ReminderType type;

  /// Puede quedar vacío si la frase no tenía nada más que fecha u hora.
  final String title;

  /// Hora local de pared (00:00 si [allDay]).
  final DateTime due;
  final bool allDay;
  final RepeatRule repeat;

  /// Solo en los tipos con monto.
  final int? amountCents;
  final String currency;

  /// Persona de la lista que se nombró.
  final String? personId;

  /// Persona escrita que todavía no existe (para ofrecer crearla).
  final String? personName;

  final String listName;

  /// Sin título, montos ni nombres: no van a los registros.
  @override
  String toString() => 'QuickEntry(${type.name}, $due, allDay: $allDay)';
}

/// Lee [text]. Sin fecha en la frase: hoy, todo el día. Una fecha sin año que ya
/// pasó va al año siguiente.
QuickEntry parseQuick(String text, DateTime now, {List<Person> people = const []}) =>
    _Parser(text, now, people).run();

const String _mask = '\u0001';

/// Tapa lo que no se interpreta pero se queda en el título.
const String _keep = '\u0002';

/// Palabras terminadas en "s" que pueden seguir a un monto ("50 más").
const Set<String> _notCounted = {
  'mas', 'antes', 'despues', 'pesos', 'dolares', 'lucas', 'palos', 'millones',
  'las', 'los', 'es', 'tras', 'mes',
};

/// Topes de "en N días/semanas…" y "cada N …" (unos 100 años). Más que esto no
/// es una fecha: la frase se deja como está.
const Map<RepeatFreq, int> _maxUnits = {
  RepeatFreq.diaria: 36500,
  RepeatFreq.semanal: 5200,
  RepeatFreq.mensual: 1200,
  RepeatFreq.anual: 100,
};
const int _maxHours = 87600;

const Map<String, int> _numberWords = {
  'un': 1, 'una': 1, 'uno': 1, 'dos': 2, 'tres': 3, 'cuatro': 4, 'cinco': 5,
  'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9, 'diez': 10, 'once': 11,
  'doce': 12, 'quince': 15,
};

const Map<String, int> _months = {
  'enero': 1, 'febrero': 2, 'marzo': 3, 'abril': 4, 'mayo': 5, 'junio': 6,
  'julio': 7, 'agosto': 8, 'septiembre': 9, 'setiembre': 9, 'octubre': 10,
  'noviembre': 11, 'diciembre': 12,
};

const Map<String, int> _weekdays = {
  'lunes': 1, 'martes': 2, 'miercoles': 3, 'jueves': 4, 'viernes': 5,
  'sabado': 6, 'sabados': 6, 'domingo': 7, 'domingos': 7,
};

const String _wd = r'(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)';
const String _num = r'(?:\d+|un|una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|quince)';

/// Comienzo y fin de palabra (sobre el texto sin tildes).
const String _b = r'(?<![a-z0-9])';
const String _e = r'(?![a-z0-9])';

/// Lo que suele ir delante de una fecha y se va con ella.
const String _pre = r'(?:(?:para|hasta|antes|a partir|desde|vence|vencimiento)\s+)?(?:(?:el|del|al|de)\s+)?(?:dia\s+)?';

const Set<String> _notName = {
  'a', 'al', 'ante', 'ayer', 'con', 'cuando', 'de', 'debe', 'deben', 'debo',
  'del', 'desde', 'dolares', 'el', 'en', 'esta', 'este', 'hasta', 'hoy', 'la',
  'las', 'le', 'lo', 'los', 'manana', 'me', 'mil', 'para', 'pagar', 'pesos',
  'plata', 'por', 'porque', 'que', 'se', 'su', 'tengo', 'tiene', 'un', 'una',
  'y', 'che', 'cobrar', 'cobrarle', 'devolver', 'devolverle', 'pagarle',
  'presto', 'preste', 'recordame', 'anotar',
};

class _Amount {
  _Amount(this.cents, this.start, this.end, {required this.marked, required this.usd, required this.grouped});
  final int cents;
  final int start;
  final int end;

  /// Dice que es plata ($, pesos, dólares, mil…).
  final bool marked;
  final bool usd;

  /// Escrito con punto de miles.
  final bool grouped;
}

class _Parser {
  _Parser(String text, this.now, this.people)
      : original = text.trim().replaceAll(RegExp(r'\s+'), ' '),
        today = DateTime(now.year, now.month, now.day) {
    folded = _fold(original);
    work = folded;
  }

  final DateTime now;
  final DateTime today;
  final List<Person> people;
  final String original;
  late final String folded;

  /// [folded] con lo ya leído tapado; mismas posiciones que [original].
  late String work;

  RepeatFreq freq = RepeatFreq.ninguna;
  int interval = 1;
  List<int> weekdays = const [];
  int? repeatDay;

  int? hour;
  int minute = 0;
  DateTime? date;

  /// "cada N horas" escrito (para las medicinas): posiciones y N.
  (int, int, int)? everyHours;

  /// Día del mes escrito ("el 31"), aunque el mes lo haya recortado.
  int? writtenDay;

  void consume(int start, int end) {
    if (end > start) work = work.replaceRange(start, end, _mask * (end - start));
  }

  RegExpMatch? take(String pattern, [bool Function(RegExpMatch)? accept]) {
    for (final m in RegExp(pattern).allMatches(work)) {
      if (accept != null && !accept(m)) continue;
      consume(m.start, m.end);
      return m;
    }
    return null;
  }

  QuickEntry run() {
    _readPrefix();
    _keepHourIntervals();
    _readRepeat();
    _readTime();
    _readDate();

    final amounts = _findAmounts();
    final type = _detectType(amounts);
    _Amount? amount;
    if (type.hasAmount && amounts.isNotEmpty) {
      amount = ([...amounts]..sort((a, b) {
              if (a.marked != b.marked) return a.marked ? -1 : 1;
              if (a.grouped != b.grouped) return a.grouped ? -1 : 1;
              return b.cents.compareTo(a.cents);
            }))
          .first;
      consume(amount.start, amount.end);
    }

    String? personId;
    String? personName;
    var shownName = '';
    if (type.isDebt || type == ReminderType.prestado) {
      final known = _knownPerson();
      if (known != null) {
        personId = known.$1.id;
        shownName = known.$1.name;
        if (type.isDebt) consume(known.$2, known.$3);
      } else {
        final found = _writtenName(type);
        if (found != null) {
          personName = _capitalizeName(original.substring(found.$1, found.$2));
          shownName = personName;
          if (type.isDebt) consume(found.$1, found.$2);
        }
      }
    }

    // "cada 8 horas" en una medicina: son los horarios de las tomas.
    var doseTimes = const <int>[];
    final hours = everyHours;
    if (type == ReminderType.medicina && hours != null) {
      final (start, end, n) = hours;
      final daily = n % 24 == 0 && n ~/ 24 >= 1;
      if (daily || (n < 24 && 24 % n == 0)) {
        consume(start, end);
        final first = hour != null ? hour! * 60 + minute : (n >= 12 ? 8 : 6) * 60;
        doseTimes = daily ? [first] : doseTimesEvery(n, firstMinute: first);
        if (freq == RepeatFreq.ninguna) {
          freq = RepeatFreq.diaria;
          interval = daily ? n ~/ 24 : 1;
        }
      }
    }

    final title = type.isDebt ? _debtTitle(type, shownName) : _capitalize(_leftover());

    final due = doseTimes.isEmpty ? _resolveDue() : _resolveDoseDue(doseTimes);
    return QuickEntry(
      type: type,
      title: title,
      due: due,
      allDay: hour == null && doseTimes.isEmpty,
      repeat: _rule(due),
      doseTimes: doseTimes,
      amountCents: amount?.cents,
      currency: amount != null && amount.usd ? 'USD' : 'ARS',
      personId: personId,
      personName: personName,
      listName: switch (type) {
        ReminderType.meDeben || ReminderType.debo => 'Dinero',
        ReminderType.factura => 'Casa',
        ReminderType.medicina => 'Salud',
        ReminderType.documento => 'Documentos',
        _ => 'Personal',
      },
    );
  }

  void _readPrefix() {
    take(r'^(?:recordame|recordar|acordarme|acordate|anotar|anota)(?:\s+(?:que|de))?' '$_e');
  }

  // --- Repetición ---------------------------------------------------------

  /// "cada 8 hs" no es una repetición ni una hora. En una medicina pasa a ser
  /// los horarios de las tomas (ver [run]); en lo demás queda en el título.
  void _keepHourIntervals() {
    final re = RegExp('${_b}cada\\s+(?:($_num|media)\\s*)?(hs|h|horas?|minutos?|min)$_e');
    for (final m in re.allMatches(work).toList()) {
      final number = m[1];
      if (!m[2]!.startsWith('m') && number != null && number != 'media') {
        everyHours = (m.start, m.end, _number(number));
      }
      work = work.replaceRange(m.start, m.end, _keep * (m.end - m.start));
    }
  }

  /// Próxima toma: en la fecha escrita, a la hora escrita (o la primera); sin
  /// fecha, la primera que todavía no pasó.
  DateTime _resolveDoseDue(List<int> times) {
    DateTime at(DateTime day, int m) => DateTime(day.year, day.month, day.day, m ~/ 60, m % 60);
    if (date != null) return at(date!, hour != null ? hour! * 60 + minute : times.first);
    for (final m in times) {
      if (!at(today, m).isBefore(now)) return at(today, m);
    }
    return at(_plusDays(interval < 1 ? 1 : interval), times.first);
  }

  bool _inRange(String number, RepeatFreq unit) => _number(number) <= _maxUnits[unit]!;

  void _readRepeat() {
    var m = take('$_b(?:el\\s+)?(\\d{1,2})\\s+de\\s+(?:cada|todos los)\\s+mes(?:es)?$_e');
    if (m != null && _validDay(int.parse(m[1]!))) {
      freq = RepeatFreq.mensual;
      writtenDay = int.parse(m[1]!);
      date = _nextDayOfMonth(writtenDay!);
      return;
    }
    m = take(
      '${_b}cada\\s+($_num)\\s+(dias?|semanas?|mes(?:es)?|anos?)$_e',
      (m) => _inRange(m[1]!, _unitFreq(m[2]!)),
    );
    if (m != null) {
      interval = _number(m[1]!);
      freq = _unitFreq(m[2]!);
      return;
    }
    m = take('$_b(?:todos los|cada|los)\\s+($_wd(?:(?:\\s*,\\s*|\\s+y\\s+|\\s+e\\s+)(?:los\\s+)?$_wd)*)$_e');
    if (m != null) {
      freq = RepeatFreq.semanal;
      weekdays = ({for (final w in RegExp(_wd).allMatches(m[1]!)) _weekdays[w[0]]!}.toList()..sort());
      return;
    }
    m = take('${_b}todos los\\s+(\\d{1,2})$_e', (m) => _validDay(int.parse(m[1]!)));
    if (m != null) {
      freq = RepeatFreq.mensual;
      writtenDay = int.parse(m[1]!);
      date = _nextDayOfMonth(writtenDay!);
      return;
    }
    m = take('${_b}todas las\\s+(noches|mananas|tardes)$_e');
    if (m != null) {
      freq = RepeatFreq.diaria;
      hour = switch (m[1]) { 'noches' => 20, 'tardes' => 17, _ => 9 };
      return;
    }
    m = take('$_b(?:cada|todos los|todas las|por)\\s+(dias?|semanas?|mes(?:es)?|anos?)$_e');
    if (m != null) {
      freq = _unitFreq(m[1]!);
      return;
    }
    m = take('$_b(diariamente|a diario|semanalmente|semanal|mensualmente|mensual|anualmente|anual)$_e');
    if (m != null) {
      final w = m[1]!;
      freq = w.contains('diari')
          ? RepeatFreq.diaria
          : w.startsWith('semanal')
              ? RepeatFreq.semanal
              : w.startsWith('mensual')
                  ? RepeatFreq.mensual
                  : RepeatFreq.anual;
    }
  }

  RepeatFreq _unitFreq(String unit) => unit.startsWith('dia')
      ? RepeatFreq.diaria
      : unit.startsWith('semana')
          ? RepeatFreq.semanal
          : unit.startsWith('mes')
              ? RepeatFreq.mensual
              : RepeatFreq.anual;

  /// Un número que no entra en un int cuenta como enorme (queda fuera de tope).
  int _number(String s) => int.tryParse(s) ?? _numberWords[s] ?? (1 << 62);

  // --- Hora ---------------------------------------------------------------

  void _setTime(int h, int min, [String? part]) {
    var value = h;
    if ((part == 'tarde' || part == 'noche' || part == 'pm') && value < 12) value += 12;
    if (part == 'noche' && h == 12) value = 0;
    if ((part == 'am' || part == 'madrugada') && value == 12) value = 0;
    hour = value;
    minute = min;
  }

  bool _validTime(String h, String? m) => int.parse(h) <= 23 && (m == null || int.parse(m) <= 59);

  void _readTime() {
    var m = take('$_b(?:en|dentro de)\\s+($_num)\\s+horas?$_e', (m) => _number(m[1]!) <= _maxHours);
    if (m != null) {
      final at = now.add(Duration(hours: _number(m[1]!)));
      date = DateTime(at.year, at.month, at.day);
      hour = at.hour;
      minute = at.minute;
      return;
    }
    m = take(
      '${_b}a\\s+(?:las|la)\\s+(\\d{1,2})(?:[:.](\\d{2})|\\s+y\\s+(media|cuarto))?'
      '(?:\\s*(?:hs|h|horas)$_e)?'
      '(?:\\s+de\\s+la\\s+(manana|tarde|noche|madrugada)|\\s*(am|pm)$_e)?(?![a-z0-9:])',
      (m) => _validTime(m[1]!, m[2]),
    );
    if (m != null) {
      final min = m[2] != null ? int.parse(m[2]!) : (m[3] == 'media' ? 30 : (m[3] == 'cuarto' ? 15 : 0));
      _setTime(int.parse(m[1]!), min, m[4] ?? m[5]);
      return;
    }
    m = take('$_b(\\d{1,2}):(\\d{2})(?:\\s*(?:hs|h)$_e)?(?:\\s*(am|pm)$_e)?(?![0-9])', (m) => _validTime(m[1]!, m[2]));
    if (m != null) {
      _setTime(int.parse(m[1]!), int.parse(m[2]!), m[3]);
      return;
    }
    m = take('(?<![a-z0-9.,])(\\d{1,2})(?:\\.(\\d{2}))?\\s*(?:hs|h)$_e', (m) => _validTime(m[1]!, m[2]));
    if (m != null) {
      _setTime(int.parse(m[1]!), m[2] == null ? 0 : int.parse(m[2]!));
      return;
    }
    m = take('$_b(?:(?:a|al)\\s+)?(?:el\\s+)?(mediodia|medianoche)$_e');
    if (m != null) {
      hour ??= m[1] == 'mediodia' ? 12 : 0;
      return;
    }
    m = take('${_b}esta\\s+(noche|tarde|manana)$_e');
    if (m != null) {
      date = today;
      hour ??= switch (m[1]) { 'noche' => 20, 'tarde' => 17, _ => 9 };
      return;
    }
    m = take('$_b(?:a|por)\\s+la\\s+(noche|tarde|manana)$_e');
    if (m != null) hour ??= switch (m[1]) { 'noche' => 20, 'tarde' => 17, _ => 9 };
  }

  // --- Fecha --------------------------------------------------------------

  bool _validDay(int d) => d >= 1 && d <= 31;

  DateTime _clamped(int year, int month, int day) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > last ? last : day);
  }

  DateTime _nextDayOfMonth(int day) {
    final here = _clamped(today.year, today.month, day);
    return here.isBefore(today) ? _clamped(today.year, today.month + 1, day) : here;
  }

  /// Día y mes, con año si se escribió; si no, el próximo que no haya pasado.
  DateTime _dayMonth(int day, int month, String? year) {
    if (year != null) {
      var y = int.parse(year);
      if (y < 100) y += 2000;
      return _clamped(y, month, day);
    }
    final here = _clamped(today.year, month, day);
    return here.isBefore(today) ? _clamped(today.year + 1, month, day) : here;
  }

  DateTime _plusDays(int days) => DateTime(today.year, today.month, today.day + days);

  DateTime _nextWeekday(int weekday) {
    final diff = (weekday - today.weekday + 7) % 7;
    return _plusDays(diff == 0 ? 7 : diff);
  }

  void _readDate() {
    if (date != null) return;
    if (take('$_b${_pre}pasado\\s+manana$_e') != null) {
      date = _plusDays(2);
      return;
    }
    var m = take(
      '$_b(?:en|dentro de)\\s+($_num)\\s+(dias?|semanas?|mes(?:es)?|anos?)$_e',
      (m) => _inRange(m[1]!, _unitFreq(m[2]!)),
    );
    if (m != null) {
      final n = _number(m[1]!);
      date = switch (_unitFreq(m[2]!)) {
        RepeatFreq.diaria => _plusDays(n),
        RepeatFreq.semanal => _plusDays(7 * n),
        RepeatFreq.mensual => _clamped(today.year, today.month + n, today.day),
        _ => _clamped(today.year + n, today.month, today.day),
      };
      return;
    }
    m = take('$_b(?:(?:a|para)\\s+)?(?:fin|fines|final)\\s+(?:de|del)\\s+(?:este\\s+)?mes(\\s+que\\s+viene)?$_e');
    if (m != null) {
      date = DateTime(today.year, today.month + (m[1] != null ? 2 : 1), 0);
      return;
    }
    if (take('$_b(?:(?:para|en)\\s+)?(?:la\\s+)?(?:semana que viene|proxima semana|semana proxima)$_e') != null) {
      date = _plusDays(7);
      return;
    }
    if (take('$_b(?:(?:para|en)\\s+)?(?:el\\s+)?(?:mes que viene|proximo mes|mes proximo)$_e') != null) {
      date = _clamped(today.year, today.month + 1, today.day);
      return;
    }
    if (take('$_b(?:(?:para|en)\\s+)?(?:el\\s+)?(?:ano que viene|proximo ano)$_e') != null) {
      date = _clamped(today.year + 1, today.month, today.day);
      return;
    }
    m = take(
      '(?<![a-z0-9/.,])(?:(?:$_wd)\\s+)?$_pre(\\d{1,2})(?:\\s*/\\s*(\\d{1,2})(?:\\s*/\\s*(\\d{4}|\\d{2}))?|-(\\d{1,2})-(\\d{4}))(?![a-z0-9/])',
      (m) {
        final month = int.parse(m[2] ?? m[4]!);
        return _validDay(int.parse(m[1]!)) && month >= 1 && month <= 12;
      },
    );
    if (m != null) {
      writtenDay = int.parse(m[1]!);
      date = _dayMonth(writtenDay!, int.parse(m[2] ?? m[4]!), m[3] ?? m[5]);
      return;
    }
    m = take(
      '$_b(?:(?:$_wd)\\s+)?$_pre(\\d{1,2}|primero|1ro|1°)\\s+de\\s+(${_months.keys.join('|')})(?:\\s+(?:de|del)\\s+(\\d{4}))?$_e',
      (m) => _validDay(int.tryParse(m[1]!) ?? 1),
    );
    if (m != null) {
      writtenDay = int.tryParse(m[1]!) ?? 1;
      date = _dayMonth(writtenDay!, _months[m[2]]!, m[3]);
      return;
    }
    const notAmount = r'(?![a-z0-9]|[.,:]\d|\s*(?:mil|pesos|dolares|lucas|%))';
    m = take(
      '$_b(?:(?:el|este)\\s+)?$_wd\\s+(\\d{1,2})$notAmount',
      (m) => _validDay(int.parse(m[1]!)),
    );
    m ??= take(
      '$_b(?:(?:para|hasta|antes|a partir|desde|vence)\\s+)?(?:el|del|dia)\\s+(?:dia\\s+)?(\\d{1,2}|primero|1ro|1°)$notAmount',
      (m) => _validDay(int.tryParse(m[1]!) ?? 1),
    );
    if (m != null) {
      writtenDay = int.tryParse(m[1]!) ?? 1;
      date = _nextDayOfMonth(writtenDay!);
      return;
    }
    m = take('$_b$_pre(?:(?:este|proximo)\\s+)?($_wd)(?:\\s+que\\s+viene)?$_e');
    if (m != null) {
      date = _nextWeekday(_weekdays[m[1]]!);
      return;
    }
    m = take('$_b$_pre(hoy|manana)$_e');
    if (m != null) date = m[1] == 'hoy' ? today : _plusDays(1);
  }

  /// Sin fecha en la frase, una hora que ya pasó es la próxima vez: mañana (o
  /// la semana, mes o año siguiente si se repite así). La hora escrita no se
  /// reinterpreta ("a las 8" no pasa a ser las 20).
  DateTime _resolveDue() {
    var day = date;
    if (day == null &&
        weekdays.isEmpty &&
        hour != null &&
        DateTime(today.year, today.month, today.day, hour!, minute).isBefore(now)) {
      day = switch (freq) {
        RepeatFreq.semanal => _plusDays(7),
        RepeatFreq.mensual => _clamped(today.year, today.month + 1, today.day),
        RepeatFreq.anual => _clamped(today.year + 1, today.month, today.day),
        _ => _plusDays(1),
      };
      if (freq == RepeatFreq.mensual || freq == RepeatFreq.anual) writtenDay ??= today.day;
    }
    if (day == null && weekdays.isNotEmpty) {
      final passed = hour != null &&
          DateTime(today.year, today.month, today.day, hour!, minute).isBefore(now);
      for (var i = passed ? 1 : 0; i <= 7 && day == null; i++) {
        if (weekdays.contains(_plusDays(i).weekday)) day = _plusDays(i);
      }
    }
    day ??= today;
    return DateTime(day.year, day.month, day.day, hour ?? 0, hour == null ? 0 : minute);
  }

  RepeatRule _rule(DateTime due) {
    if (freq == RepeatFreq.ninguna) return RepeatRule.none;
    final pinned = freq == RepeatFreq.mensual || freq == RepeatFreq.anual;
    return RepeatRule(
      freq: freq,
      interval: interval < 1 ? 1 : interval,
      weekdays: weekdays,
      dayOfMonth: pinned ? (writtenDay ?? due.day) : null,
    );
  }

  // --- Montos -------------------------------------------------------------

  List<_Amount> _findAmounts() {
    final out = <_Amount>[];
    final re = RegExp(
      r'(?<![a-z0-9.,/:])(?:(?:por|de|son)\s+)?(?:(us\$|u\$s|u\$d|usd|ars|\$)\s*)?'
      r'(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)'
      // Multiplicador y lo que lo sigue: "2 mil 500", "1 millon 200 mil".
      r'(?:\s*(k|mil|lucas?|palos?|millon(?:es)?)(?![a-z])'
      r'(?:\s+(?:y\s+)?(?:(\d{1,3})\s+mil(?![a-z])|(\d{3})(?![a-z0-9/:]|[.,]\d)))?)?'
      r'(?:\s*(?:de\s+)?(pesos?|dolar(?:es)?|usd|us\$|u\$s)(?![a-z]))?'
      r'(?![a-z0-9/:]|[.,]\d)',
    );
    for (final m in re.allMatches(work)) {
      final raw = m[2]!;
      final grouped = RegExp(r'^\d{1,3}(\.\d{3})+(,\d+)?$').hasMatch(raw);
      final normal = grouped || raw.contains(',') ? raw.replaceAll('.', '').replaceAll(',', '.') : raw;
      final factor = switch (m[3]) {
        null => 1,
        'k' || 'mil' || 'luca' || 'lucas' => 1000,
        _ => 1000000,
      };
      var value = double.parse(normal) * factor * 100;
      if (factor == 1000000 && m[4] != null) value += int.parse(m[4]!) * 1000 * 100;
      if (factor > 1 && m[5] != null) value += int.parse(m[5]!) * 100;
      if (value <= 0 || value > 1e15) continue;
      final marked = m[1] != null || m[3] != null || m[6] != null;
      if (!marked && !grouped && _isCount(raw, m.end)) continue;
      final currency = '${m[1] ?? ''} ${m[6] ?? ''}';
      out.add(_Amount(
        value.round(),
        m.start,
        m.end,
        marked: marked,
        usd: currency.contains('dolar') || currency.contains('usd') || currency.contains('us\$') || currency.contains('u\$'),
        grouped: grouped,
      ));
    }
    // "mil pesos", "mil 500".
    // Sin un número delante ("dos mil" no es 1000).
    final alone = RegExp('(?<!$_b$_num )$_b'
        'mil(?:\\s+(\\d{3}))?(?:\\s+(pesos|dolares))?$_e');
    for (final m in alone.allMatches(work)) {
      if (m[1] == null && m[2] == null) continue;
      final cents = (1000 + int.parse(m[1] ?? '0')) * 100;
      out.add(_Amount(cents, m.start, m.end, marked: true, usd: m[2] == 'dolares', grouped: false));
    }
    return out;
  }

  /// "2 facturas": un número chico, suelto y seguido de un plural en minúscula
  /// es una cantidad, no plata.
  bool _isCount(String raw, int end) {
    final value = int.tryParse(raw);
    if (value == null || value >= 100) return false;
    final next = RegExp(r' *([a-z]+s)(?![a-z0-9])').matchAsPrefix(work, end);
    if (next == null || _notCounted.contains(next[1])) return false;
    // Con mayúscula es un nombre ("me debe 50 Carlos").
    final at = next.end - next[1]!.length;
    return original[at] == original[at].toLowerCase();
  }

  // --- Tipo ---------------------------------------------------------------

  bool _has(String pattern) => RegExp('$_b(?:$pattern)$_e').hasMatch(folded);

  ReminderType _detectType(List<_Amount> amounts) {
    final money = amounts.isNotEmpty;
    final marked = amounts.any((a) => a.marked);

    if (_has(r'me\s+(?:debe|deben|adeuda|adeudan)') ||
        _has(r'cobrarle|cobrar(?:les)?\s+a') ||
        _has(r'(?:tiene|tienen)\s+que\s+(?:pagarme|devolverme)') ||
        _has(r'me\s+(?:tiene|tienen)\s+que\s+(?:pagar|devolver|transferir)') && money) {
      return ReminderType.meDeben;
    }
    if (_has(r'me\s+(?:presto|prestaron)')) {
      return money ? ReminderType.debo : ReminderType.prestado;
    }
    if (_has(r'preste|prestado|prestada|prestamos?\s+a|me\s+(?:tiene|tienen)\s+que\s+devolver|devolverme')) {
      // Plata prestada a alguien es una deuda.
      if (money && !_has(r'me\s+presto')) return ReminderType.meDeben;
      return ReminderType.prestado;
    }
    if (_has(r'le\s+debo|les\s+debo') ||
        _has(r'pagarle|pagarles|le\s+tengo\s+que\s+(?:pagar|devolver|transferir)') ||
        _has(r'(?:devolverle|transferirle)') && money ||
        RegExp('${_b}debo(?!\\s+[a-z]+(?:ar|er|ir)(?:me|le|te|se|lo|la)?$_e)$_e').hasMatch(folded)) {
      return ReminderType.debo;
    }

    const document = r'carnet|carne de conducir|pasaporte|dni|cedula|licencia|registro de conducir|vtv|visa|seguro(?!\s+que)';
    if (_has(r'pagar|abonar')) return ReminderType.factura;
    // "tomar amoxicilina cada 8 horas": es una medicina aunque no se la conozca.
    if (everyHours != null && _has(r'tomar|toma')) return ReminderType.medicina;
    final taskVerb = RegExp(
      '^(?:[^a-z0-9]*(?:recordame|recordar|acordarme de|anotar|tengo que|hay que)\\s+)?'
      '(?:llamar|comprar|limpiar|sacar|llevar|regar|apagar|prender|cambiar|arreglar|revisar|mandar|enviar|pedir|retirar|buscar|hacer|reservar|ir|lavar|ordenar|escribir|avisar|cargar|estudiar|preparar)$_e',
    ).hasMatch(folded);
    if (taskVerb) return ReminderType.tarea;
    if (_has(r'pastillas?|remedios?|medicamentos?|medicina|jarabe|inyeccion|vacuna|gotas|antibiotico|ibuprofeno|paracetamol')) {
      return ReminderType.medicina;
    }
    if (_has(document) || _has(r'renovar')) return ReminderType.documento;
    if (_has(r'factura|boleta|luz|gas|agua|internet|wifi|telefono|alquiler|expensas|cuota|tarjeta|impuestos?|abl|arba|patente|netflix|spotify|monotributo|prepaga|obra social|cable|abono|gimnasio')) {
      return ReminderType.factura;
    }
    if (_has(r'cumple|cumpleanos|aniversario|feriado|turno|casamiento|boda')) return ReminderType.fecha;
    if (marked) return ReminderType.factura;
    return ReminderType.tarea;
  }

  // --- Persona y título ---------------------------------------------------

  /// Persona de la lista nombrada en la frase: nombre completo o, si no hay
  /// dos que empiecen igual, solo el primero.
  (Person, int, int)? _knownPerson() {
    final alive = [for (final p in people) if (!p.deleted && p.name.trim().isNotEmpty) p];
    String key(Person p) => _fold(p.name.trim().replaceAll(RegExp(r'\s+'), ' '));
    alive.sort((a, b) => key(b).length.compareTo(key(a).length));
    for (final firstOnly in [false, true]) {
      for (final p in alive) {
        var k = key(p);
        if (firstOnly) {
          k = k.split(' ').first;
          if (k.length < 3 || alive.where((o) => key(o).split(' ').first == k).length != 1) continue;
        }
        final m = RegExp('$_b${RegExp.escape(k)}$_e').firstMatch(work);
        if (m != null) return (p, m.start, m.end);
      }
    }
    return null;
  }

  /// Posiciones del nombre escrito, o null.
  (int, int)? _writtenName(ReminderType type) {
    // "Juan me debe", "Luis me prestó", "Ana tiene que pagarme".
    final verb = RegExp(
      '$_b(?:me\\s+(?:debe|deben|adeuda|adeudan|presto|prestaron|tiene\\s+que|tienen\\s+que)|(?:tiene|tienen)\\s+que\\s+(?:pagarme|devolverme))$_e',
    ).firstMatch(work);
    if (verb != null) {
      final words = RegExp(r'[^ ]+').allMatches(work.substring(0, verb.start)).toList();
      var end = -1;
      var start = -1;
      for (var i = words.length - 1; i >= 0; i--) {
        final w = words[i][0]!;
        if (!_isNameWord(w) || (end >= 0 && words.length - i > 3)) break;
        if (end < 0) end = words[i].end;
        start = words[i].start;
      }
      if (start >= 0) return (start, end);
    }
    // "a Ana", "a mi hermano", "a la abuela".
    for (final m in RegExp('${_b}a\\s+(?:(?:la|el|los|las)\\s+)?').allMatches(work)) {
      final found = _nameFrom(m.end);
      if (found != null) return found;
    }
    // "me debe 500 Juan".
    if (verb != null && type == ReminderType.meDeben) {
      final rest = RegExp('[\u0001 ]*').matchAsPrefix(work, verb.end)!;
      return _nameFrom(rest.end);
    }
    return null;
  }

  bool _isNameWord(String w) => RegExp(r"^[a-z'’]+$").hasMatch(w) && !_notName.contains(w);

  (int, int)? _nameFrom(int from) {
    var at = from;
    var end = -1;
    for (var i = 0; i < 3; i++) {
      final m = RegExp(r"[a-z'’]+(?![a-z0-9$])").matchAsPrefix(work, at);
      if (m == null || !_isNameWord(m[0]!)) break;
      end = m.end;
      // "mi hermano" lleva otra palabra; un nombre suelto, como mucho un apellido
      // si las dos están con mayúscula.
      final more = RegExp(r" ").matchAsPrefix(work, end);
      if (more == null) break;
      final next = more.end;
      final capital = next < original.length && original[next] != original[next].toLowerCase();
      if (!(m[0] == 'mi' || capital)) break;
      at = next;
    }
    return end < 0 ? null : (from, end);
  }

  String _debtTitle(ReminderType type, String name) {
    take('$_b(?:me\\s+(?:debe|deben|adeuda|adeudan|presto|prestaron|tiene que (?:pagar|devolver|transferir)|tienen que (?:pagar|devolver|transferir))'
        '|(?:tiene|tienen) que (?:pagarme|devolverme)'
        '|(?:tengo que |hay que )?(?:cobrarle|cobrarles|cobrar|pagarle|pagarles|devolverle|transferirle)'
        '|les? tengo que (?:pagar|devolver|transferir)|les? debo|debo|les? preste|preste)$_e');
    if (name.isNotEmpty) take('${_b}a(?=[ \u0001]*\u0001)$_e');
    var extra = _leftover().replaceFirst(RegExp(r'^(?:(?:de|del|por|lo de|a)\s+)+', caseSensitive: false), '');
    if (name.isEmpty) {
      final base = type == ReminderType.meDeben ? 'Me deben' : 'Debo';
      return extra.isEmpty ? base : '$base: $extra';
    }
    final base = type == ReminderType.meDeben ? '$name te debe' : 'Pagarle a $name';
    return extra.isEmpty ? base : '$base: $extra';
  }

  /// Lo que no se consumió, sin conectores colgando.
  String _leftover() {
    final buffer = StringBuffer();
    for (var i = 0; i < original.length; i++) {
      buffer.write(work[i] == _mask ? _mask : original[i]);
    }
    const tail = r'(?:el|la|los|las|a|al|de|del|para|en|por|y|e|que|hasta|desde|son|vence|antes)';
    final pieces = <String>[];
    for (var piece in buffer.toString().split(RegExp('$_mask+'))) {
      while (true) {
        final next = piece
            .trim()
            .replaceAll(RegExp(r'^[,;.:\-–]+|[,;.:\-–]+$'), '')
            .trim()
            .replaceFirst(RegExp('(?:^|\\s)$tail\$', caseSensitive: false), '')
            .replaceFirst(RegExp(r'^(?:y|que)(?:\s|$)', caseSensitive: false), '');
        if (next == piece) break;
        piece = next;
      }
      if (piece.isNotEmpty) pieces.add(piece);
    }
    return pieces.join(' ');
  }
}

String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String _capitalizeName(String s) {
  final words = s.trim().split(' ');
  if (words.first.toLowerCase() == 'mi') return _capitalize(s.trim());
  return words.map(_capitalize).join(' ');
}

/// Minúsculas y sin tildes, carácter por carácter (mismo largo que [s]).
String _fold(String s) {
  const from = 'áàäâéèëêíìïîóòöôúùüûñ';
  const to = 'aaaaeeeeiiiioooouuuun';
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    var c = s[i].toLowerCase();
    if (c.length != 1) c = s[i];
    final at = from.indexOf(c);
    out.write(at < 0 ? c : to[at]);
  }
  return out.toString();
}
