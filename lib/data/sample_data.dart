import '../domain/models.dart';

// Datos de ejemplo de la maqueta del plan (docs/plan-remi.html, `items`), con
// las fechas corridas para que "hoy" sea el día de [now]. La maqueta usa el
// sábado 12 de diciembre de 2026 como hoy.
//
// Diferencias con la maqueta, porque el modelo de la fase 1 no las tiene:
// - "Pastillas" se toma a las 08:00 y a las 20:00; aquí solo va la de las 08:00
//   (cada horario sería otro recordatorio).
// - "Pedro te debe" no tiene fecha; `Reminder.due` es obligatorio, así que no va.
// - La marca de "urgente" no existe todavía en el modelo.

const String _origin = 'ejemplo';

const List<String> _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// Recordatorios de ejemplo de la maqueta, relativos al día de [now]:
/// 2 vencidos, 3 para hoy, 8 en los próximos 30 días y 3 hechos.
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
    String? personId,
    String notes = '',
    ReminderStatus status = ReminderStatus.activo,
  }) {
    return Reminder(
      id: 'ejemplo-$id',
      type: type,
      title: title,
      due: due,
      allDay: allDay,
      listName: list,
      repeat: repeat,
      amountCents: amountCents,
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
        list: 'Dinero', amountCents: 30000, personId: 'ejemplo-carla'),
    // Hoy
    item('mama', ReminderType.fecha, 'Cumpleaños de mamá', day(0, 8),
        list: 'Personal',
        allDay: false,
        repeat: const RepeatRule(freq: RepeatFreq.anual),
        notes: 'El regalo ya está comprado.'),
    item('pild', ReminderType.medicina, 'Pastillas', day(0, 8),
        list: 'Salud', allDay: false, repeat: const RepeatRule(freq: RepeatFreq.diaria)),
    item('dent', ReminderType.tarea, 'Llamar al dentista', day(0, 10, 30),
        list: 'Salud', allDay: false),
    // Próximos 30 días
    item('talad', ReminderType.prestado, 'Taladro prestado a Luis', taladro,
        list: 'Personal',
        personId: 'ejemplo-luis',
        notes: 'Se lo presté el ${prestadoElDia.day} de ${_meses[prestadoElDia.month - 1]}.'),
    item('alq', ReminderType.factura, 'Alquiler', alquiler,
        list: 'Casa', amountCents: 30000, repeat: monthly(alquiler)),
    item('juan', ReminderType.meDeben, 'Juan te debe', day(6),
        list: 'Dinero', amountCents: 15000, personId: 'ejemplo-juan'),
    item('luz', ReminderType.factura, 'Luz', luz,
        list: 'Casa', amountCents: 4000, repeat: monthly(luz)),
    item('marcos', ReminderType.debo, 'Pagarle a Marcos', day(9),
        list: 'Dinero', amountCents: 12000, personId: 'ejemplo-marcos'),
    item('net', ReminderType.factura, 'Internet', internet,
        list: 'Casa', amountCents: 3000, repeat: monthly(internet)),
    item('seguro', ReminderType.documento, 'Vence el seguro del auto', day(24),
        list: 'Documentos'),
    item('pasap', ReminderType.documento, 'Renovar pasaporte', day(30),
        list: 'Documentos'),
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

/// Personas de los ejemplos (fase 2).
List<Person> samplePeople() => const [
      Person(id: 'ejemplo-carla', name: 'Carla'),
      Person(id: 'ejemplo-juan', name: 'Juan'),
      Person(id: 'ejemplo-luis', name: 'Luis'),
      Person(id: 'ejemplo-marcos', name: 'Marcos'),
    ];

/// Pagos de los ejemplos (fase 2): Carla ya devolvió $100 de $300.
List<Payment> samplePayments(DateTime now) => [
      Payment(
        id: 'ejemplo-pago-carla',
        reminderId: 'ejemplo-carla',
        amountCents: 10000,
        date: DateTime(now.year, now.month, now.day - 17),
        note: 'Pagó',
      ),
    ];
