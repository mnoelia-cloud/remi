// CONTRATO COMPARTIDO entre agentes (ver PLAN.md, "Contratos").
// Dueño: data-engineer. Cambiar un nombre o una firma pública rompe a los
// demás agentes: agregar está bien, renombrar o borrar solo con el líder.

import 'dart:typed_data';

/// Bytes máximos de una foto de documento (ya reescalada y en JPEG).
const int kMaxPhotoBytes = 700 * 1024;

/// Fotos activas como máximo por recordatorio (se comprueba al agregar).
const int kMaxPhotosPerReminder = 3;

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
    this.doseTimes = const [],
    this.doseUnits = 1,
    this.stockWarnDays = 5,
    this.lentOn,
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

  // Medicinas (fase 5). Ver lib/domain/doses.dart.
  /// Horarios de las tomas, en minutos desde las 00:00, ordenados. Vacío = una
  /// sola toma, a la hora de [due] (como antes de la fase 5). Solo cuentan en
  /// las medicinas.
  final List<int> doseTimes;

  /// Unidades (pastillas, gotas…) por toma.
  final int doseUnits;

  /// Avisar para comprar cuando el stock alcanza para estos días o menos.
  final int stockWarnDays;

  /// Prestados (fase 5): día en que se prestó (sin hora), o null.
  final DateTime? lentOn;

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
    List<int>? doseTimes,
    int? doseUnits,
    int? stockWarnDays,
    DateTime? lentOn,
    bool clearLentOn = false,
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
      doseTimes: doseTimes ?? this.doseTimes,
      doseUnits: doseUnits ?? this.doseUnits,
      stockWarnDays: stockWarnDays ?? this.stockWarnDays,
      lentOn: clearLentOn ? null : (lentOn ?? this.lentOn),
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

/// Qué pasó en una entrada del historial de una medicina (fase 5).
enum DoseKind { tomada, salteada, carga, ajuste }

/// Entrada del historial de una medicina: una toma anotada ([DoseKind.tomada] o
/// [DoseKind.salteada]) o un movimiento de stock ([DoseKind.carga] suma,
/// [DoseKind.ajuste] suma o resta).
class DoseEntry {
  const DoseEntry({
    required this.id,
    required this.reminderId,
    required this.at,
    required this.kind,
    this.units = 0,
    this.updatedAt,
    this.originDevice = '',
    this.deleted = false,
    this.prevDue,
    this.prevAllDay = false,
    this.prevAnchorDue,
    this.prevAnchorAllDay = false,
  });

  /// En una toma sale del recordatorio y la hora programada (`doseId`), así dos
  /// equipos que anotan la misma toma dejan una sola.
  final String id;
  final String reminderId;

  /// Tomas: hora **programada** (local de pared). Stock: cuándo se anotó.
  /// Cuándo se anotó de verdad es [updatedAt].
  final DateTime at;
  final DoseKind kind;

  /// Tomada: unidades usadas. Carga: unidades sumadas. Ajuste: diferencia.
  final int units;

  final DateTime? updatedAt;
  final String originDevice;
  final bool deleted;

  /// Cómo estaba el recordatorio antes de que esta anotación adelantara `due`
  /// (para "Deshacer"); [prevDue] null si no lo movió.
  final DateTime? prevDue;
  final bool prevAllDay;
  final DateTime? prevAnchorDue;
  final bool prevAnchorAllDay;

  DoseEntry copyWith({
    DoseKind? kind,
    int? units,
    DateTime? updatedAt,
    String? originDevice,
    bool? deleted,
    bool clearPrevious = false,
  }) {
    return DoseEntry(
      id: id,
      reminderId: reminderId,
      at: at,
      kind: kind ?? this.kind,
      units: units ?? this.units,
      updatedAt: updatedAt ?? this.updatedAt,
      originDevice: originDevice ?? this.originDevice,
      deleted: deleted ?? this.deleted,
      prevDue: clearPrevious ? null : prevDue,
      prevAllDay: !clearPrevious && prevAllDay,
      prevAnchorDue: clearPrevious ? null : prevAnchorDue,
      prevAnchorAllDay: !clearPrevious && prevAnchorAllDay,
    );
  }

  /// Sin datos de salud: no van a los registros.
  @override
  String toString() => 'DoseEntry($id)';
}

/// Foto de un documento (fase 5). Vive solo dentro de la base cifrada y no se
/// modifica: se agrega o se borra. La lápida queda sin [bytes].
class Attachment {
  const Attachment({
    required this.id,
    required this.reminderId,
    required this.mime,
    required this.bytes,
    required this.createdAt,
    this.updatedAt,
    this.originDevice = '',
    this.deleted = false,
  });

  final String id;
  final String reminderId;
  final String mime;
  final Uint8List bytes;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String originDevice;
  final bool deleted;

  Attachment copyWith({
    String? mime,
    Uint8List? bytes,
    DateTime? updatedAt,
    String? originDevice,
    bool? deleted,
  }) {
    return Attachment(
      id: id,
      reminderId: reminderId,
      mime: mime ?? this.mime,
      bytes: bytes ?? this.bytes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      originDevice: originDevice ?? this.originDevice,
      deleted: deleted ?? this.deleted,
    );
  }

  /// Sin contenido: no va a los registros.
  @override
  String toString() => 'Attachment($id)';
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
