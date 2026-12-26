import 'package:drift/drift.dart';

// Esquema de la base cifrada de Remi.
//
// - Fechas de recordatorios y pagos: texto "AAAA-MM-DDTHH:MM:SS.mmm" en hora
//   local de pared (ver lib/data/wall_clock.dart) más la zona IANA aparte.
// - Instantes de sincronización (`updated_at`, etc.): milisegundos UTC.
// - Montos: centavos (`int`). Enums: su nombre en texto (estable al reordenar).
// - Nada se borra de verdad: `deleted` marca la lápida para la sincronización.

/// Recordatorios: todos los campos de `Reminder` (lib/domain/models.dart).
@DataClassName('ReminderRow')
@TableIndex(name: 'reminders_due', columns: {#due})
@TableIndex(name: 'reminders_spawned_from', columns: {#spawnedFrom})
class Reminders extends Table {
  TextColumn get id => text()();

  /// Nombre de `ReminderType` (fecha, meDeben, debo, factura…).
  TextColumn get type => text()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get listName => text().withDefault(const Constant('Personal'))();

  /// Vencimiento en hora local de pared.
  TextColumn get due => text()();

  /// Zona IANA en la que se creó (p. ej. America/Argentina/Buenos_Aires).
  TextColumn get timeZone => text().withDefault(const Constant(''))();
  BoolColumn get allDay => boolean().withDefault(const Constant(false))();

  // RepeatRule
  TextColumn get repeatFreq => text().withDefault(const Constant('ninguna'))();
  IntColumn get repeatInterval => integer().withDefault(const Constant(1))();

  /// Días de la semana separados por comas ("1,3,5"); vacío = el día de la fecha.
  TextColumn get repeatWeekdays => text().withDefault(const Constant(''))();
  IntColumn get repeatDayOfMonth => integer().nullable()();

  /// Último día posible (hora local de pared), o null.
  TextColumn get repeatUntil => text().nullable()();

  /// Minutos antes del vencimiento separados por comas. NULL = avisos por
  /// defecto del tipo; texto vacío = sin avisos.
  TextColumn get alertOffsets => text().nullable()();

  /// Nombre de `ReminderStatus` (activo, hecho, archivado).
  TextColumn get status => text().withDefault(const Constant('activo'))();

  // Dinero (fase 2)
  TextColumn get personId => text().nullable()();
  IntColumn get amountCents => integer().nullable()();
  TextColumn get currency => text().withDefault(const Constant('ARS'))();

  // Sincronización (fase 3)
  /// Último cambio, milisegundos UTC.
  IntColumn get updatedAt => integer()();
  TextColumn get originDevice => text().withDefault(const Constant(''))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  /// Id del recordatorio cuyo "Hecho" creó este (para "Deshacer"). Interno.
  TextColumn get spawnedFrom => text().nullable()();

  // Posponer (esquema 2)
  /// Vencimiento original de esta repetición antes de posponerla (hora local
  /// de pared), o NULL si no se pospuso. La serie sigue desde aquí.
  TextColumn get anchorDue => text().nullable()();

  /// Si la repetición original era de "todo el día". Solo vale con `anchor_due`.
  BoolColumn get anchorAllDay => boolean().withDefault(const Constant(false))();

  /// (Esquema 4) Sello de la última vez que cambió cada campo: JSON {campo: ms UTC}.
  /// Lo escribe el repositorio al guardar; sirve para fusionar campo por campo.
  TextColumn get fieldStamps => text().withDefault(const Constant('{}'))();

  // Fase 5 (esquema 5)
  /// Horarios de las tomas, minutos desde las 00:00 separados por comas.
  TextColumn get doseTimes => text().withDefault(const Constant(''))();
  IntColumn get doseUnits => integer().withDefault(const Constant(1))();
  IntColumn get stockWarnDays => integer().withDefault(const Constant(5))();

  /// Prestados: día del préstamo (hora local de pared), o null.
  TextColumn get lentOn => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// (Esquema 5) Historial de tomas y movimientos de stock: `DoseEntry`.
@DataClassName('DoseRow')
@TableIndex(name: 'dose_log_reminder', columns: {#reminderId})
class DoseLog extends Table {
  TextColumn get id => text()();

  /// Sin clave foránea: al sincronizar puede llegar antes que la medicina.
  TextColumn get reminderId => text()();

  /// Hora programada de la toma (o cuándo se cargó el stock), hora de pared.
  TextColumn get at => text()();

  /// Nombre de `DoseKind`.
  TextColumn get kind => text()();
  IntColumn get units => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();
  TextColumn get originDevice => text().withDefault(const Constant(''))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  // Estado anterior del recordatorio, para "Deshacer".
  TextColumn get prevDue => text().nullable()();
  BoolColumn get prevAllDay => boolean().withDefault(const Constant(false))();
  TextColumn get prevAnchorDue => text().nullable()();
  BoolColumn get prevAnchorAllDay => boolean().withDefault(const Constant(false))();
  TextColumn get fieldStamps => text().withDefault(const Constant('{}'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// (Esquema 5) Fotos de documentos, dentro de la base cifrada: `Attachment`.
@DataClassName('AttachmentRow')
@TableIndex(name: 'attachments_reminder', columns: {#reminderId})
class Attachments extends Table {
  TextColumn get id => text()();
  TextColumn get reminderId => text()();
  TextColumn get mime => text().withDefault(const Constant(''))();

  /// Contenido de la imagen; vacío en una lápida.
  BlobColumn get data => blob()();

  /// Milisegundos UTC.
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  TextColumn get originDevice => text().withDefault(const Constant(''))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  TextColumn get fieldStamps => text().withDefault(const Constant('{}'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Personas (fase 2): a quién le debes o quién te debe.
@DataClassName('PersonRow')
class People extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get phone => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get updatedAt => integer()();
  TextColumn get originDevice => text().withDefault(const Constant(''))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  /// (Esquema 4) Sello de la última vez que cambió cada campo: JSON {campo: ms UTC}.
  /// Lo escribe el repositorio al guardar; sirve para fusionar campo por campo.
  TextColumn get fieldStamps => text().withDefault(const Constant('{}'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Pagos parciales de una deuda (fase 2). Saldo = monto − suma de pagos.
@DataClassName('PaymentRow')
@TableIndex(name: 'payments_reminder', columns: {#reminderId})
class Payments extends Table {
  TextColumn get id => text()();

  /// Sin clave foránea: al sincronizar el pago puede llegar antes que la deuda.
  TextColumn get reminderId => text()();
  IntColumn get amountCents => integer()();

  /// Fecha del pago en hora local de pared.
  TextColumn get date => text()();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get updatedAt => integer()();
  TextColumn get originDevice => text().withDefault(const Constant(''))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  /// (Esquema 3) Lo creó "Hecho" en la deuda para saldar lo que faltaba, y
  /// "Deshacer" lo quita (`Payment.fromComplete`). **Se sincroniza** con el
  /// resto del pago: cada vez que cambia se sella `updated_at` y `origin_device`.
  BoolColumn get fromComplete => boolean().withDefault(const Constant(false))();

  /// (Esquema 4) Sello de la última vez que cambió cada campo: JSON {campo: ms UTC}.
  /// Lo escribe el repositorio al guardar; sirve para fusionar campo por campo.
  TextColumn get fieldStamps => text().withDefault(const Constant('{}'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// (Esquema 3) Preferencias de ESTE dispositivo (p. ej. montos ocultos). Nunca
/// se sincronizan: por eso no llevan sellos de cambio ni borrado lógico.
@DataClassName('SettingRow')
class LocalSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Dispositivos: este (`isThisDevice`) y los emparejados (fase 3).
@DataClassName('DeviceRow')
class Devices extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withDefault(const Constant(''))();

  /// "android" o "windows".
  TextColumn get platform => text().withDefault(const Constant(''))();
  BoolColumn get isThisDevice => boolean().withDefault(const Constant(false))();

  /// Clave pública X25519 del emparejamiento (fase 3), en base64.
  TextColumn get publicKey => text().nullable()();

  /// Milisegundos UTC.
  IntColumn get pairedAt => integer().nullable()();
  IntColumn get lastSyncAt => integer().nullable()();
  IntColumn get updatedAt => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
