import '../domain/doses.dart' show doseId;
import '../domain/models.dart';

// Datos de ejemplo de la maqueta del plan (docs/plan-remi.html, `items`), con
// las fechas corridas para que "hoy" sea el día de [now]. La maqueta usa el
// sábado 12 de diciembre de 2026 como hoy.
//
// "Pastillas" se toma a las 08:00 y a las 20:00 (`doseTimes`); su historial y
// stock salen de [sampleDoses].
//
// Diferencias con la maqueta, porque el modelo no las tiene:
// - "Pedro te debe" no tiene fecha en la maqueta; `Reminder.due` es
//   obligatorio, así que vence en 40 días (fuera de los 30 de la pantalla Hoy,
//   que queda igual a la maqueta). Es la deuda en dólares (US$ 100).
// - La marca de "urgente" no existe todavía en el modelo.
//
// Ids: los recordatorios son `ejemplo-<x>`, las personas `ejemplo-persona-<x>`
// y los pagos `ejemplo-pago-<x>`, para no confundir la deuda de Carla
// (`ejemplo-carla`) con Carla (`ejemplo-persona-carla`).

const String _origin = 'ejemplo';

const List<String> _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// Recordatorios de ejemplo de la maqueta, relativos al día de [now]:
/// 2 vencidos, 3 para hoy, 8 en los próximos 30 días, 1 deuda en dólares en
/// 40 días y 3 hechos.
List<Reminder> sampleReminders(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime day(int offset, [int hour = 0, int minute = 0]) =>
      DateTime(today.year, today.month, today.day + offset, hour, minute);
  final stamp = now.toUtc();

  Reminder item(
    String id,
    ReminderType type,
    String title,
    DateTime due, {
    required String list,
    bool allDay = true,
    RepeatRule repeat = RepeatRule.none,
    int? amountCents,
    String currency = 'ARS',
    String? personId,
    String notes = '',
    ReminderStatus status = ReminderStatus.activo,
    List<int> doseTimes = const [],
    DateTime? lentOn,
  }) {
    return Reminder(
      doseTimes: doseTimes,
      lentOn: lentOn,
      id: 'ejemplo-$id',
      type: type,
      title: title,
      due: due,
      allDay: allDay,
      listName: list,
      repeat: repeat,
      amountCents: amountCents,
      currency: currency,
      personId: personId,
      notes: notes,
      status: status,
      updatedAt: stamp,
      originDevice: _origin,
    );
  }

  RepeatRule monthly(DateTime due) =>
      RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: due.day);

  final telefono = day(-1);
  final alquiler = day(3);
  final luz = day(7);
  final internet = day(16);
  final gas = day(-7);
  final agua = day(-4);
  final taladro = day(2);
  final prestadoEl = taladro.subtract(const Duration(days: 14));
  final prestadoElDia = DateTime(prestadoEl.year, prestadoEl.month, prestadoEl.day);

  return [
    // Vencidos
    item('tel', ReminderType.factura, 'Factura de teléfono', telefono,
        list: 'Dinero', amountCents: 2500, repeat: monthly(telefono)),
    item('carla', ReminderType.meDeben, 'Carla te debe', day(-2),
        list: 'Dinero', amountCents: 30000, personId: 'ejemplo-persona-carla'),
    // Hoy
    item('mama', ReminderType.fecha, 'Cumpleaños de mamá', day(0, 8),
        list: 'Personal',
        allDay: false,
        repeat: const RepeatRule(freq: RepeatFreq.anual),
        notes: 'El regalo ya está comprado.'),
    item('pild', ReminderType.medicina, 'Pastillas', day(0, 8),
        list: 'Salud',
        allDay: false,
        repeat: const RepeatRule(freq: RepeatFreq.diaria),
        doseTimes: const [8 * 60, 20 * 60]),
    item('dent', ReminderType.tarea, 'Llamar al dentista', day(0, 10, 30),
        list: 'Salud', allDay: false),
    // Próximos 30 días
    item('talad', ReminderType.prestado, 'Taladro prestado a Luis', taladro,
        list: 'Personal',
        personId: 'ejemplo-persona-luis',
        lentOn: prestadoElDia,
        notes: 'Se lo presté el ${prestadoElDia.day} de ${_meses[prestadoElDia.month - 1]}.'),
    item('alq', ReminderType.factura, 'Alquiler', alquiler,
        list: 'Casa', amountCents: 30000, repeat: monthly(alquiler)),
    item('juan', ReminderType.meDeben, 'Juan te debe', day(6),
        list: 'Dinero', amountCents: 15000, personId: 'ejemplo-persona-juan'),
    item('luz', ReminderType.factura, 'Luz', luz,
        list: 'Casa', amountCents: 4000, repeat: monthly(luz)),
    item('marcos', ReminderType.debo, 'Pagarle a Marcos', day(9),
        list: 'Dinero', amountCents: 12000, personId: 'ejemplo-persona-marcos'),
    item('net', ReminderType.factura, 'Internet', internet,
        list: 'Casa', amountCents: 3000, repeat: monthly(internet)),
    item('seguro', ReminderType.documento, 'Vence el seguro del auto', day(24),
        list: 'Documentos'),
    item('pasap', ReminderType.documento, 'Renovar pasaporte', day(30),
        list: 'Documentos'),
    // Más adelante
    item('pedro', ReminderType.meDeben, 'Pedro te debe', day(40),
        list: 'Dinero', amountCents: 10000, currency: 'USD', personId: 'ejemplo-persona-pedro'),
    // Hechos
    item('gas', ReminderType.factura, 'Gas', gas,
        list: 'Casa',
        amountCents: 1800,
        repeat: monthly(gas),
        status: ReminderStatus.hecho),
    item('agua', ReminderType.factura, 'Agua', agua,
        list: 'Casa',
        amountCents: 2200,
        repeat: monthly(agua),
        status: ReminderStatus.hecho),
    item('regalo', ReminderType.tarea, 'Comprar el regalo de mamá', day(-3),
        list: 'Personal', status: ReminderStatus.hecho),
  ];
}

/// Historial de "Pastillas" (`ejemplo-pild`): una carga de 20 hace 3 días y las
/// tomas de los dos días anteriores (una salteada). Quedan 17.
List<DoseEntry> sampleDoses(DateTime now) {
  DateTime day(int offset, int hour) => DateTime(now.year, now.month, now.day + offset, hour);
  DoseEntry entry(DateTime at, DoseKind kind, int units, {String? id}) => DoseEntry(
        id: id ?? doseId('ejemplo-pild', at),
        reminderId: 'ejemplo-pild',
        at: at,
        kind: kind,
        units: units,
        updatedAt: at.toUtc(),
        originDevice: _origin,
      );
  return [
    entry(day(-3, 9), DoseKind.carga, 20, id: 'ejemplo-carga-pild'),
    entry(day(-2, 8), DoseKind.tomada, 1),
    entry(day(-2, 20), DoseKind.tomada, 1),
    entry(day(-1, 8), DoseKind.tomada, 1),
    entry(day(-1, 20), DoseKind.salteada, 0),
  ];
}

/// Personas de los ejemplos (fase 2), las que nombran [sampleReminders].
List<Person> samplePeople() => const [
      Person(id: 'ejemplo-persona-carla', name: 'Carla', originDevice: _origin),
      Person(id: 'ejemplo-persona-juan', name: 'Juan', originDevice: _origin),
      Person(id: 'ejemplo-persona-luis', name: 'Luis', originDevice: _origin),
      Person(id: 'ejemplo-persona-marcos', name: 'Marcos', originDevice: _origin),
      Person(id: 'ejemplo-persona-pedro', name: 'Pedro', originDevice: _origin),
    ];

/// Pagos de los ejemplos (fase 2): Carla ya devolvió $ 100 de $ 300 (el pago
/// es de la deuda `ejemplo-carla`, 17 días antes de [now], como en la maqueta).
List<Payment> samplePayments(DateTime now) => [
      Payment(
        id: 'ejemplo-pago-carla',
        reminderId: 'ejemplo-carla',
        amountCents: 10000,
        date: DateTime(now.year, now.month, now.day - 17),
        note: 'Pagó',
        updatedAt: now.toUtc(),
        originDevice: _origin,
      ),
    ];
