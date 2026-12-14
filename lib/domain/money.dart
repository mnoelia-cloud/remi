// CONTRATO COMPARTIDO de la fase 2 (ver PLAN.md, "Fase 2"). Dueño: data-engineer.
// El líder escribió las firmas y una versión básica que funciona, para que
// ui-builder y notifications-engineer trabajen en paralelo; data-engineer la
// completa y la prueba sin cambiar las firmas (se pueden agregar cosas).
import 'models.dart';

/// Monedas que acepta Remi. Los totales nunca suman monedas distintas.
const List<String> kCurrencies = ['ARS', 'USD'];

/// [PersonBalance.personId] de las deudas que no nombran a nadie (p. ej. las
/// anotadas antes de la fase 2). Van al final de [MoneySummary.people].
const String kNoPersonId = '';

/// "Me deben" o "Debo".
bool isDebt(Reminder r) => r.type == ReminderType.meDeben || r.type == ReminderType.debo;

/// Lo pagado de [debt]: suma de sus pagos no borrados (puede pasar del monto).
int paidCents(Reminder debt, Iterable<Payment> payments) {
  var paid = 0;
  for (final p in payments) {
    if (p.reminderId == debt.id && !p.deleted) paid += p.amountCents;
  }
  return paid;
}

/// Saldo pendiente de una deuda: monto − pagos (no borrados), nunca negativo.
/// Sin monto, 0.
int balanceCents(Reminder debt, Iterable<Payment> payments) =>
    _left(debt.amountCents, paidCents(debt, payments));

/// Lo pagado sobre el monto, entre 0 y 1 (0 si no tiene monto).
double paidFraction(Reminder debt, Iterable<Payment> payments) {
  final amount = debt.amountCents ?? 0;
  if (amount <= 0) return 0;
  final f = 1 - balanceCents(debt, payments) / amount;
  return f.clamp(0.0, 1.0);
}

int _left(int? amountCents, int paid) {
  final amount = amountCents ?? 0;
  if (amount <= 0) return 0;
  final left = amount - paid;
  return left < 0 ? 0 : left;
}

/// Totales de una moneda.
class CurrencyTotals {
  const CurrencyTotals({
    required this.currency,
    this.owedToMeCents = 0,
    this.iOweCents = 0,
    this.billsDueCents = 0,
    this.billsPaidCents = 0,
  });

  final String currency;

  /// Saldo de los "Me deben" activos.
  final int owedToMeCents;

  /// Saldo de los "Debo" activos.
  final int iOweCents;

  /// Facturas que faltan pagar: las de este mes y las vencidas de meses
  /// anteriores (lo que queda de cada una, si tuviera pagos).
  final int billsDueCents;

  /// Facturas de este mes ya pagadas.
  final int billsPaidCents;
}

/// Saldo con una persona, en una moneda.
class PersonBalance {
  const PersonBalance({
    required this.personId,
    required this.currency,
    this.owedToMeCents = 0,
    this.iOweCents = 0,
    this.reminderIds = const [],
  });

  /// [kNoPersonId] para las deudas sin persona.
  final String personId;
  final String currency;
  final int owedToMeCents;
  final int iOweCents;

  /// Deudas activas con esta persona en esta moneda, por vencimiento.
  final List<String> reminderIds;

  /// Falso en el grupo de las deudas sin persona.
  bool get hasPerson => personId != kNoPersonId;
}

/// Lo que muestra la pestaña Dinero (celular) y las vistas Deudas y Pagos (PC).
class MoneySummary {
  const MoneySummary({this.totals = const [], this.people = const [], this.billsThisMonth = const []});

  /// Una entrada por moneda con algo distinto de cero, en el orden de [kCurrencies]
  /// (otras monedas, si llegaran, después y en orden alfabético).
  final List<CurrencyTotals> totals;

  /// Una entrada por persona y moneda con deudas activas (aunque no tengan
  /// monto). Por moneda (en el orden de [kCurrencies]) y, dentro de cada una,
  /// de mayor a menor saldo; las deudas sin persona ([kNoPersonId]) al final.
  final List<PersonBalance> people;

  /// Facturas del mes de `now` (pendientes y pagadas) más las pendientes de
  /// meses anteriores, por fecha. Sin las archivadas.
  final List<Reminder> billsThisMonth;

  /// Totales de [currency], o ceros si no hay nada en esa moneda.
  CurrencyTotals totalsFor(String currency) => totals.firstWhere(
        (t) => t.currency == currency,
        orElse: () => CurrencyTotals(currency: currency),
      );
}

/// Resume el dinero. [all] son todos los no borrados (cualquier estado); los
/// borrados que vengan se ignoran, igual que los pagos borrados.
MoneySummary summarizeMoney(List<Reminder> all, Iterable<Payment> payments, DateTime now) {
  final paidBy = <String, int>{};
  for (final p in payments) {
    if (!p.deleted) paidBy[p.reminderId] = (paidBy[p.reminderId] ?? 0) + p.amountCents;
  }
  int left(Reminder r) => _left(r.amountCents, paidBy[r.id] ?? 0);

  final byCurrency = <String, List<int>>{};
  List<int> slot(String c) => byCurrency.putIfAbsent(c, () => [0, 0, 0, 0]);
  final people = <String, _PersonAcc>{};
  final debts = all.where((r) => !r.deleted && isDebt(r) && r.isActive).toList()
    ..sort(_byDue);
  for (final r in debts) {
    final b = left(r);
    final mine = r.type == ReminderType.meDeben;
    slot(r.currency)[mine ? 0 : 1] += b;
    final pid = r.personId ?? kNoPersonId;
    final acc = people.putIfAbsent('$pid|${r.currency}', () => _PersonAcc(pid, r.currency));
    if (mine) {
      acc.owedToMe += b;
    } else {
      acc.iOwe += b;
    }
    acc.ids.add(r.id);
  }

  final monthStart = DateTime(now.year, now.month);
  final nextMonth = DateTime(now.year, now.month + 1);
  final bills = <Reminder>[];
  for (final r in all) {
    if (r.deleted || r.type != ReminderType.factura) continue;
    final inMonth = !r.due.isBefore(monthStart) && r.due.isBefore(nextMonth);
    if (r.status == ReminderStatus.hecho && inMonth) {
      bills.add(r);
      slot(r.currency)[3] += r.amountCents ?? 0;
    } else if (r.isActive && r.due.isBefore(nextMonth)) {
      bills.add(r);
      slot(r.currency)[2] += left(r);
    }
  }

  final others = byCurrency.keys.where((k) => !kCurrencies.contains(k)).toList()..sort();
  final order = [...kCurrencies, ...others];
  final totals = [
    for (final c in order)
      if (byCurrency[c] case final v? when v.any((x) => x != 0))
        CurrencyTotals(currency: c, owedToMeCents: v[0], iOweCents: v[1], billsDueCents: v[2], billsPaidCents: v[3]),
  ];

  int currencyRank(String c) {
    final i = order.indexOf(c);
    return i < 0 ? order.length : i;
  }

  final ranked = [
    for (final a in people.values)
      PersonBalance(
        personId: a.personId,
        currency: a.currency,
        owedToMeCents: a.owedToMe,
        iOweCents: a.iOwe,
        reminderIds: List.unmodifiable(a.ids),
      ),
  ]..sort((a, b) {
      if (a.hasPerson != b.hasPerson) return a.hasPerson ? -1 : 1;
      final c = currencyRank(a.currency).compareTo(currencyRank(b.currency));
      if (c != 0) return c;
      final t = (b.owedToMeCents + b.iOweCents).compareTo(a.owedToMeCents + a.iOweCents);
      return t != 0 ? t : a.personId.compareTo(b.personId);
    });
  bills.sort(_byDue);
  return MoneySummary(
    totals: List.unmodifiable(totals),
    people: List.unmodifiable(ranked),
    billsThisMonth: List.unmodifiable(bills),
  );
}

class _PersonAcc {
  _PersonAcc(this.personId, this.currency);
  final String personId;
  final String currency;
  int owedToMe = 0;
  int iOwe = 0;
  final List<String> ids = [];
}

int _byDue(Reminder a, Reminder b) {
  final c = a.due.compareTo(b.due);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Texto de un monto: "$ 150.000", "$ 1.234,50", "US$ 200". Puntos de miles y
/// coma decimal (es-AR); sin ",00". Negativos con el signo menos ("−$ 50").
/// Otra moneda: su código ("EUR 10").
String moneyText(int cents, String currency) {
  final neg = cents < 0;
  final abs = cents.abs();
  final whole = abs ~/ 100;
  final frac = abs % 100;
  final digits = whole.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  final number = frac == 0 ? '$buf' : '$buf,${frac.toString().padLeft(2, '0')}';
  final symbol = currency == 'USD' ? 'US\$' : (currency == 'ARS' ? '\$' : currency);
  return '${neg ? '−' : ''}$symbol $number';
}

/// Resultado de registrar un pago.
class PaymentResult {
  const PaymentResult({required this.payment, this.completed = false, this.createdNextId});

  final Payment payment;

  /// El pago dejó el saldo en cero y la deuda quedó como hecha.
  final bool completed;

  /// Si la deuda se repetía y se creó la siguiente.
  final String? createdNextId;
}

/// Personas y pagos. La implementan los mismos repositorios que
/// [ReminderRepository] (drift y en memoria).
abstract interface class MoneyRepository {
  /// Personas no borradas, por nombre.
  Stream<List<Person>> watchPeople();

  Future<Person?> personById(String id);

  /// Crea o actualiza (sellos de cambio como en los recordatorios).
  Future<Person> savePerson(Person person);

  /// Borrado lógico. Las deudas que la nombran quedan sin persona.
  Future<void> deletePerson(String id);

  /// Pagos no borrados, por fecha; de una deuda si se da [reminderId].
  Stream<List<Payment>> watchPayments({String? reminderId});

  /// Registra un pago. Si deja el saldo en cero, completa la deuda.
  Future<PaymentResult> addPayment(Payment payment);

  /// Borrado lógico. Si la deuda se había completado por ese pago, vuelve a activa.
  Future<void> deletePayment(String id);
}

/// Preferencias de este dispositivo (no se sincronizan), guardadas en la base
/// cifrada. Claves conocidas: [kSettingHideAmounts].
abstract interface class SettingsStore {
  Future<String?> readSetting(String key);
  Future<void> writeSetting(String key, String value);
}

/// "si" = montos ocultos (el ojito tachado). Por defecto, a la vista.
const String kSettingHideAmounts = 'montos_ocultos';

/// Tono del mensaje para cobrar.
enum MessageTone {
  /// Cordial.
  amable,

  /// De juego, para gente de confianza: exagerado y con humor, nunca insultos
  /// ni amenazas.
  furioso,

  /// Habla elegante y antigua, con ironía fina.
  aristocratico,
}

/// Mensaje para cobrarle a [personName] el saldo de una deuda ("Me deben").
/// Basado en reglas y plantillas: sin IA ni internet.
///
/// - Español rioplatense ("avisame"): son palabras de la persona a sus conocidos.
/// - Cada tono tiene varias variantes; se elige una de forma estable según la
///   deuda (persona, moneda y vencimiento) y el día de [now]: el mismo día sale
///   la misma y otro día puede salir otra. [variant] elige una a mano (p. ej.
///   un botón "otra"); se toma módulo [debtMessageVariants].
/// - Dice cuánto hace que venció: "que vencieron hace 3 días", "pendientes
///   desde el 10 de octubre", o "que quedamos para mañana" si todavía no venció.
String debtMessage({
  required MessageTone tone,
  required String personName,
  required int balanceCents,
  required String currency,
  required DateTime due,
  required DateTime now,
  int? variant,
}) {
  final templates = _templates[tone]!;
  final dueDay = DateTime(due.year, due.month, due.day);
  final today = DateTime(now.year, now.month, now.day);
  final name = personName.trim().replaceAll(RegExp(r'\s+'), ' ');
  final index = variant ??
      _stableHash('${tone.name}|${name.toLowerCase()}|$currency|${_isoDay(dueDay)}|${_isoDay(today)}');
  final template = templates[index % templates.length];
  final text = template
      .replaceAll('{nombre}', name.isEmpty ? _noName[tone]! : name)
      .replaceAll('{monto}', moneyText(balanceCents, currency))
      .replaceAll('{plazo}', _plazo(tone, dueDay, today));
  return text[0].toUpperCase() + text.substring(1);
}

/// Cuántas variantes tiene cada tono (para [debtMessage] `variant`).
int debtMessageVariants(MessageTone tone) => _templates[tone]!.length;

/// Plantillas por tono. `{nombre}`, `{monto}` ("$ 300") y `{plazo}` (frase que
/// sigue a "los $ 300": "que vencieron hace 3 días").
const Map<MessageTone, List<String>> _templates = {
  MessageTone.amable: [
    '¡Hola {nombre}! ¿Cómo andás? Te escribo por los {monto} {plazo}. '
        'Cuando puedas, avisame. ¡Gracias!',
    'Hola {nombre}, ¿todo bien? Te recuerdo lo de los {monto} {plazo}. '
        'Avisame cuándo te queda cómodo. ¡Abrazo!',
    '¡Buenas, {nombre}! Te paso un recordatorio cortito por los {monto} {plazo}. '
        'Cuando lo tengas, avisame y lo coordinamos. ¡Gracias!',
    '{nombre}, ¿cómo va todo? Me acordé de los {monto} {plazo}. '
        'Avisame cuando puedas así lo arreglamos. ¡Mil gracias!',
  ],
  MessageTone.furioso: [
    '¡{nombre}! Los {monto} {plazo} siguen sin volver a casa. '
        'Mi paciencia está en modo ahorro de batería. Avisame cuándo los rescatamos. 😤',
    '{nombre}, te escribo con la voz temblorosa: los {monto} {plazo} me extrañan, '
        'y yo a ellos. Prometo no llorar (mucho) cuando vuelvan. Avisame. 😩',
    '🚨 ¡ALERTA ROJA, {nombre}! Se buscan: {monto} {plazo}. Última vez vistos '
        'camino a tu billetera. Recompensa: mi gratitud eterna y un abrazo. Avisame. 🚨',
    '{nombre}, ya les puse nombre a cada uno de los {monto} {plazo} y los extraño '
        'uno por uno. Devolvémelos antes de que les escriba un tango. Avisame. 🎻',
    '{nombre}: mi chanchito de ahorro pregunta todas las noches por los {monto} '
        '{plazo}. Ya no sé qué inventarle. ¡Avisame, por favor! 🐷',
  ],
  MessageTone.aristocratico: [
    'Apreciable {nombre}: con la más exquisita de las cortesías, me permito '
        'recordarle los {monto} {plazo}. Confío en que su memoria, tan ilustre, '
        'sabrá ponerse al día. Quedo a la espera de sus gratas noticias.',
    'Ilustre {nombre}: lamento distraerle de sus elevadas ocupaciones, mas los '
        '{monto} {plazo} aún gozan de su generosa hospitalidad. Le ruego tenga a '
        'bien devolverlos a su legítimo hogar. Con mi más alta consideración.',
    'Insigne {nombre}: la presente tiene por objeto evocar, con toda delicadeza, '
        'los {monto} {plazo}. Sé que alguien de su alcurnia no permitiría que '
        'semejante nimiedad empañe su reputación. Atentamente.',
    'Noble {nombre}: dicen en la corte que los {monto} {plazo} han decidido '
        'prolongar su estadía en su palacio. Cuando su agenda lo permita, le '
        'agradecería disponer su regreso. Reciba mis más distinguidos saludos.',
  ],
};

/// Si no hay nombre, una palabra que encaja en todas las plantillas del tono.
const Map<MessageTone, String> _noName = {
  MessageTone.amable: 'che',
  MessageTone.furioso: 'che',
  MessageTone.aristocratico: 'señoría',
};

String _plazo(MessageTone tone, DateTime dueDay, DateTime today) {
  final days = DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(dueDay.year, dueDay.month, dueDay.day))
      .inDays;
  final date = _dayText(dueDay, today);
  if (tone == MessageTone.aristocratico) {
    return switch (days) {
      < -1 => 'cuyo vencimiento está fijado para el $date',
      -1 => 'cuyo vencimiento acaece mañana',
      0 => 'cuyo vencimiento acaece el día de hoy',
      1 => 'cuyo vencimiento acaeció ayer',
      <= 30 => 'cuyo vencimiento acaeció hace $days días',
      _ => 'que aguardan desde el $date',
    };
  }
  return switch (days) {
    < -1 => 'que quedamos para el $date',
    -1 => 'que quedamos para mañana',
    0 => 'que quedamos para hoy',
    1 => 'que vencieron ayer',
    <= 30 => 'que vencieron hace $days días',
    _ => 'pendientes desde el $date',
  };
}

const List<String> _months = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// "10 de octubre"; con el año si no es el de [today] ("10 de octubre de 2025").
String _dayText(DateTime day, DateTime today) {
  final base = '${day.day} de ${_months[day.month - 1]}';
  return day.year == today.year ? base : '$base de ${day.year}';
}

String _isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// FNV-1a de 32 bits: igual en todas las plataformas y versiones (a diferencia
/// de `String.hashCode`).
int _stableHash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    // h * 0x01000193 (= 2^24 + 0x193) sin pasar de 2^53, por si corre en la web.
    h = (h * 0x193 + ((h << 24) & 0xffffffff)) & 0xffffffff;
  }
  return h;
}
