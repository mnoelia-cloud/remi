// CONTRATO COMPARTIDO entre agentes (ver PLAN.md, "Contratos").
// Dueño: data-engineer. Cambiar un nombre o una firma pública rompe a los
// demás agentes: agregar está bien, renombrar o borrar solo con el líder.

/// Los 8 tipos de recordatorio del plan (sección 2).
enum ReminderType {
  fecha('Fecha'),
  meDeben('Me deben'),
  debo('Debo'),
  factura('Factura'),
  tarea('Tarea'),
  medicina('Medicina'),
  documento('Documento'),
  prestado('Prestado');

  const ReminderType(this.label);
  final String label;

  bool get isDebt => this == meDeben || this == debo;
  bool get hasAmount => isDebt || this == factura;
}

enum ReminderStatus { activo, hecho, archivado }

enum RepeatFreq { ninguna, diaria, semanal, mensual, anual }

/// Regla de repetición, por ejemplo "cada mes el día 5".
class RepeatRule {
  const RepeatRule({
    this.freq = RepeatFreq.ninguna,
    this.interval = 1,
    this.weekdays = const [],
    this.dayOfMonth,
    this.until,
  });

  static const none = RepeatRule();

  final RepeatFreq freq;

  /// Cada cuántas unidades (1 = cada día/semana/mes/año).
  final int interval;

  /// Para [RepeatFreq.semanal]: 1 = lunes … 7 = domingo. Vacío = el día de la fecha.
  final List<int> weekdays;

  /// Para [RepeatFreq.mensual]: día fijo del mes. Si el mes es más corto se usa el último día.
  final int? dayOfMonth;

  /// Última fecha posible (inclusive). Null = sin fin.
  final DateTime? until;

  bool get repeats => freq != RepeatFreq.ninguna;

  @override
  bool operator ==(Object other) =>
      other is RepeatRule &&
      other.freq == freq &&
      other.interval == interval &&
      _listEq(other.weekdays, weekdays) &&
      other.dayOfMonth == dayOfMonth &&
      other.until == until;

  @override
  int get hashCode =>
      Object.hash(freq, interval, Object.hashAll(weekdays), dayOfMonth, until);
}

/// Un recordatorio. Las fechas son hora local de pared ([due]) más su zona IANA.
class Reminder {
  const Reminder({
    required this.id,
    required this.type,
    required this.title,
    required this.due,
    required this.updatedAt,
    this.notes = '',
    this.listName = 'Personal',
    this.timeZone = '',
    this.allDay = false,
    this.repeat = RepeatRule.none,
    this.alertOffsetsMinutes,
    this.status = ReminderStatus.activo,
    this.personId,
    this.amountCents,
    this.currency = 'ARS',
    this.originDevice = '',
    this.deleted = false,
    this.anchorDue,
    this.anchorAllDay = false,
  });

  final String id;
  final ReminderType type;
  final String title;
  final String notes;

  /// Lista del usuario: Personal, Dinero, Casa, Salud, Documentos…
  final String listName;

  /// Vencimiento en hora local de pared.
  final DateTime due;

  /// Zona horaria IANA en la que se creó (p. ej. America/Argentina/Buenos_Aires).
  final String timeZone;
  final bool allDay;
  final RepeatRule repeat;

  /// Minutos antes de [due] para avisar. Null = usar los avisos por defecto del tipo.
  final List<int>? alertOffsetsMinutes;
  final ReminderStatus status;

  // Dinero (fase 2): persona, monto en centavos y moneda.
  final String? personId;
  final int? amountCents;
  final String currency;

  // Sincronización (fase 3): último cambio, dispositivo de origen y borrado lógico.
  final DateTime updatedAt;
  final String originDevice;
  final bool deleted;

  /// Posponer: vencimiento original de ESTA repetición antes de posponerla
  /// (hora local de pared), o null si no se pospuso. Al posponer cambian [due]
  /// y quizá [allDay]; la serie sigue desde el ancla, no desde la fecha
  /// pospuesta. Lo pone `postponeOccurrence` (lib/domain/postpone.dart).
  final DateTime? anchorDue;

  /// Si la repetición original era de "todo el día". Solo vale con [anchorDue].
  final bool anchorAllDay;

  bool get isActive => status == ReminderStatus.activo && !deleted;

  /// Se pospuso esta repetición (ver [anchorDue]).
  bool get isPostponed => anchorDue != null;

  /// Fecha desde la que sigue la serie: el ancla si se pospuso; si no, [due].
  DateTime get seriesDue => anchorDue ?? due;

  /// "Todo el día" de la serie: el del ancla si se pospuso; si no, [allDay].
  bool get seriesAllDay => anchorDue != null ? anchorAllDay : allDay;

  Reminder copyWith({
    ReminderType? type,
    String? title,
    String? notes,
    String? listName,
    DateTime? due,
    String? timeZone,
    bool? allDay,
    RepeatRule? repeat,
    List<int>? alertOffsetsMinutes,
    bool clearAlertOffsets = false,
    ReminderStatus? status,
    String? personId,
    bool clearPerson = false,
    int? amountCents,
    bool clearAmount = false,
    String? currency,
    DateTime? updatedAt,
    String? originDevice,
    bool? deleted,
    String? id,
    DateTime? anchorDue,
    bool? anchorAllDay,
    bool clearAnchor = false,
  }) {
    return Reminder(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      listName: listName ?? this.listName,
      due: due ?? this.due,
      timeZone: timeZone ?? this.timeZone,
      allDay: allDay ?? this.allDay,
      repeat: repeat ?? this.repeat,
      alertOffsetsMinutes: clearAlertOffsets
          ? null
          : (alertOffsetsMinutes ?? this.alertOffsetsMinutes),
      status: status ?? this.status,
      personId: clearPerson ? null : (personId ?? this.personId),
      amountCents: clearAmount ? null : (amountCents ?? this.amountCents),
      currency: currency ?? this.currency,
      updatedAt: updatedAt ?? this.updatedAt,
      originDevice: originDevice ?? this.originDevice,
      deleted: deleted ?? this.deleted,
      anchorDue: clearAnchor ? null : (anchorDue ?? this.anchorDue),
      anchorAllDay: clearAnchor ? false : (anchorAllDay ?? this.anchorAllDay),
    );
  }

  @override
  String toString() => 'Reminder($id, ${type.name}, $due, ${status.name})'; // sin título: no va a registros
}

/// Persona (fase 2).
class Person {
  const Person({
    required this.id,
    required this.name,
    this.phone = '',
    this.notes = '',
    this.updatedAt,
    this.originDevice = '',
    this.deleted = false,
  });
  final String id;
  final String name;
  final String phone;
  final String notes;

  // Sincronización (fase 3). Los pone el repositorio al guardar; null en una
  // persona que todavía no se guardó.
  final DateTime? updatedAt;
  final String originDevice;
  final bool deleted;

  Person copyWith({
    String? id,
    String? name,
    String? phone,
    String? notes,
    DateTime? updatedAt,
    String? originDevice,
    bool? deleted,
  }) {
    return Person(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      notes: notes ?? this.notes,
      updatedAt: updatedAt ?? this.updatedAt,
      originDevice: originDevice ?? this.originDevice,
      deleted: deleted ?? this.deleted,
    );
  }

  /// Sin nombre ni teléfono: son datos personales y no van a los registros.
  @override
  String toString() => 'Person($id)';
}

/// Pago parcial de una deuda (fase 2). Saldo = monto − suma de pagos.
class Payment {
  const Payment({
    required this.id,
    required this.reminderId,
    required this.amountCents,
    required this.date,
    this.note = '',
    this.updatedAt,
    this.originDevice = '',
    this.deleted = false,
    this.fromComplete = false,
  });
  final String id;
  final String reminderId;
  final int amountCents;

  /// Fecha del pago, en hora local de pared.
  final DateTime date;
  final String note;

  // Sincronización (fase 3), como en [Person].
  final DateTime? updatedAt;
  final String originDevice;
  final bool deleted;

  /// Lo registró "Hecho" para saldar lo que faltaba de la deuda, y "Deshacer"
  /// lo quita. Lo pone el repositorio; se sincroniza con el pago.
  final bool fromComplete;

  Payment copyWith({
    String? id,
    String? reminderId,
    int? amountCents,
    DateTime? date,
    String? note,
    DateTime? updatedAt,
    String? originDevice,
    bool? deleted,
    bool? fromComplete,
  }) {
    return Payment(
      id: id ?? this.id,
      reminderId: reminderId ?? this.reminderId,
      amountCents: amountCents ?? this.amountCents,
      date: date ?? this.date,
      note: note ?? this.note,
      updatedAt: updatedAt ?? this.updatedAt,
      originDevice: originDevice ?? this.originDevice,
      deleted: deleted ?? this.deleted,
      fromComplete: fromComplete ?? this.fromComplete,
    );
  }

  /// Sin monto ni nota: no van a los registros.
  @override
  String toString() => 'Payment($id, $reminderId)';
}

enum AlertKind { antes, vencimiento, insistir, resumen }

/// Un aviso concreto que hay que programar.
class PlannedAlert {
  const PlannedAlert({required this.reminderId, required this.at, required this.kind});
  final String reminderId;
  final DateTime at;
  final AlertKind kind;

  @override
  bool operator ==(Object other) =>
      other is PlannedAlert &&
      other.reminderId == reminderId &&
      other.at == at &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(reminderId, at, kind);

  @override
  String toString() => 'PlannedAlert($reminderId, $at, ${kind.name})';
}

bool _listEq(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
