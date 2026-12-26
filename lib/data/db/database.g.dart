// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $RemindersTable extends Reminders
    with TableInfo<$RemindersTable, ReminderRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RemindersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _listNameMeta = const VerificationMeta(
    'listName',
  );
  @override
  late final GeneratedColumn<String> listName = GeneratedColumn<String>(
    'list_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Personal'),
  );
  static const VerificationMeta _dueMeta = const VerificationMeta('due');
  @override
  late final GeneratedColumn<String> due = GeneratedColumn<String>(
    'due',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _timeZoneMeta = const VerificationMeta(
    'timeZone',
  );
  @override
  late final GeneratedColumn<String> timeZone = GeneratedColumn<String>(
    'time_zone',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _allDayMeta = const VerificationMeta('allDay');
  @override
  late final GeneratedColumn<bool> allDay = GeneratedColumn<bool>(
    'all_day',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("all_day" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _repeatFreqMeta = const VerificationMeta(
    'repeatFreq',
  );
  @override
  late final GeneratedColumn<String> repeatFreq = GeneratedColumn<String>(
    'repeat_freq',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('ninguna'),
  );
  static const VerificationMeta _repeatIntervalMeta = const VerificationMeta(
    'repeatInterval',
  );
  @override
  late final GeneratedColumn<int> repeatInterval = GeneratedColumn<int>(
    'repeat_interval',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _repeatWeekdaysMeta = const VerificationMeta(
    'repeatWeekdays',
  );
  @override
  late final GeneratedColumn<String> repeatWeekdays = GeneratedColumn<String>(
    'repeat_weekdays',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _repeatDayOfMonthMeta = const VerificationMeta(
    'repeatDayOfMonth',
  );
  @override
  late final GeneratedColumn<int> repeatDayOfMonth = GeneratedColumn<int>(
    'repeat_day_of_month',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _repeatUntilMeta = const VerificationMeta(
    'repeatUntil',
  );
  @override
  late final GeneratedColumn<String> repeatUntil = GeneratedColumn<String>(
    'repeat_until',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _alertOffsetsMeta = const VerificationMeta(
    'alertOffsets',
  );
  @override
  late final GeneratedColumn<String> alertOffsets = GeneratedColumn<String>(
    'alert_offsets',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('activo'),
  );
  static const VerificationMeta _personIdMeta = const VerificationMeta(
    'personId',
  );
  @override
  late final GeneratedColumn<String> personId = GeneratedColumn<String>(
    'person_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _amountCentsMeta = const VerificationMeta(
    'amountCents',
  );
  @override
  late final GeneratedColumn<int> amountCents = GeneratedColumn<int>(
    'amount_cents',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('ARS'),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originDeviceMeta = const VerificationMeta(
    'originDevice',
  );
  @override
  late final GeneratedColumn<String> originDevice = GeneratedColumn<String>(
    'origin_device',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _spawnedFromMeta = const VerificationMeta(
    'spawnedFrom',
  );
  @override
  late final GeneratedColumn<String> spawnedFrom = GeneratedColumn<String>(
    'spawned_from',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _anchorDueMeta = const VerificationMeta(
    'anchorDue',
  );
  @override
  late final GeneratedColumn<String> anchorDue = GeneratedColumn<String>(
    'anchor_due',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _anchorAllDayMeta = const VerificationMeta(
    'anchorAllDay',
  );
  @override
  late final GeneratedColumn<bool> anchorAllDay = GeneratedColumn<bool>(
    'anchor_all_day',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("anchor_all_day" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _fieldStampsMeta = const VerificationMeta(
    'fieldStamps',
  );
  @override
  late final GeneratedColumn<String> fieldStamps = GeneratedColumn<String>(
    'field_stamps',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _doseTimesMeta = const VerificationMeta(
    'doseTimes',
  );
  @override
  late final GeneratedColumn<String> doseTimes = GeneratedColumn<String>(
    'dose_times',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _doseUnitsMeta = const VerificationMeta(
    'doseUnits',
  );
  @override
  late final GeneratedColumn<int> doseUnits = GeneratedColumn<int>(
    'dose_units',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _stockWarnDaysMeta = const VerificationMeta(
    'stockWarnDays',
  );
  @override
  late final GeneratedColumn<int> stockWarnDays = GeneratedColumn<int>(
    'stock_warn_days',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(5),
  );
  static const VerificationMeta _lentOnMeta = const VerificationMeta('lentOn');
  @override
  late final GeneratedColumn<String> lentOn = GeneratedColumn<String>(
    'lent_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    type,
    title,
    notes,
    listName,
    due,
    timeZone,
    allDay,
    repeatFreq,
    repeatInterval,
    repeatWeekdays,
    repeatDayOfMonth,
    repeatUntil,
    alertOffsets,
    status,
    personId,
    amountCents,
    currency,
    updatedAt,
    originDevice,
    deleted,
    spawnedFrom,
    anchorDue,
    anchorAllDay,
    fieldStamps,
    doseTimes,
    doseUnits,
    stockWarnDays,
    lentOn,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reminders';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReminderRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('list_name')) {
      context.handle(
        _listNameMeta,
        listName.isAcceptableOrUnknown(data['list_name']!, _listNameMeta),
      );
    }
    if (data.containsKey('due')) {
      context.handle(
        _dueMeta,
        due.isAcceptableOrUnknown(data['due']!, _dueMeta),
      );
    } else if (isInserting) {
      context.missing(_dueMeta);
    }
    if (data.containsKey('time_zone')) {
      context.handle(
        _timeZoneMeta,
        timeZone.isAcceptableOrUnknown(data['time_zone']!, _timeZoneMeta),
      );
    }
    if (data.containsKey('all_day')) {
      context.handle(
        _allDayMeta,
        allDay.isAcceptableOrUnknown(data['all_day']!, _allDayMeta),
      );
    }
    if (data.containsKey('repeat_freq')) {
      context.handle(
        _repeatFreqMeta,
        repeatFreq.isAcceptableOrUnknown(data['repeat_freq']!, _repeatFreqMeta),
      );
    }
    if (data.containsKey('repeat_interval')) {
      context.handle(
        _repeatIntervalMeta,
        repeatInterval.isAcceptableOrUnknown(
          data['repeat_interval']!,
          _repeatIntervalMeta,
        ),
      );
    }
    if (data.containsKey('repeat_weekdays')) {
      context.handle(
        _repeatWeekdaysMeta,
        repeatWeekdays.isAcceptableOrUnknown(
          data['repeat_weekdays']!,
          _repeatWeekdaysMeta,
        ),
      );
    }
    if (data.containsKey('repeat_day_of_month')) {
      context.handle(
        _repeatDayOfMonthMeta,
        repeatDayOfMonth.isAcceptableOrUnknown(
          data['repeat_day_of_month']!,
          _repeatDayOfMonthMeta,
        ),
      );
    }
    if (data.containsKey('repeat_until')) {
      context.handle(
        _repeatUntilMeta,
        repeatUntil.isAcceptableOrUnknown(
          data['repeat_until']!,
          _repeatUntilMeta,
        ),
      );
    }
    if (data.containsKey('alert_offsets')) {
      context.handle(
        _alertOffsetsMeta,
        alertOffsets.isAcceptableOrUnknown(
          data['alert_offsets']!,
          _alertOffsetsMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('person_id')) {
      context.handle(
        _personIdMeta,
        personId.isAcceptableOrUnknown(data['person_id']!, _personIdMeta),
      );
    }
    if (data.containsKey('amount_cents')) {
      context.handle(
        _amountCentsMeta,
        amountCents.isAcceptableOrUnknown(
          data['amount_cents']!,
          _amountCentsMeta,
        ),
      );
    }
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('origin_device')) {
      context.handle(
        _originDeviceMeta,
        originDevice.isAcceptableOrUnknown(
          data['origin_device']!,
          _originDeviceMeta,
        ),
      );
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    if (data.containsKey('spawned_from')) {
      context.handle(
        _spawnedFromMeta,
        spawnedFrom.isAcceptableOrUnknown(
          data['spawned_from']!,
          _spawnedFromMeta,
        ),
      );
    }
    if (data.containsKey('anchor_due')) {
      context.handle(
        _anchorDueMeta,
        anchorDue.isAcceptableOrUnknown(data['anchor_due']!, _anchorDueMeta),
      );
    }
    if (data.containsKey('anchor_all_day')) {
      context.handle(
        _anchorAllDayMeta,
        anchorAllDay.isAcceptableOrUnknown(
          data['anchor_all_day']!,
          _anchorAllDayMeta,
        ),
      );
    }
    if (data.containsKey('field_stamps')) {
      context.handle(
        _fieldStampsMeta,
        fieldStamps.isAcceptableOrUnknown(
          data['field_stamps']!,
          _fieldStampsMeta,
        ),
      );
    }
    if (data.containsKey('dose_times')) {
      context.handle(
        _doseTimesMeta,
        doseTimes.isAcceptableOrUnknown(data['dose_times']!, _doseTimesMeta),
      );
    }
    if (data.containsKey('dose_units')) {
      context.handle(
        _doseUnitsMeta,
        doseUnits.isAcceptableOrUnknown(data['dose_units']!, _doseUnitsMeta),
      );
    }
    if (data.containsKey('stock_warn_days')) {
      context.handle(
        _stockWarnDaysMeta,
        stockWarnDays.isAcceptableOrUnknown(
          data['stock_warn_days']!,
          _stockWarnDaysMeta,
        ),
      );
    }
    if (data.containsKey('lent_on')) {
      context.handle(
        _lentOnMeta,
        lentOn.isAcceptableOrUnknown(data['lent_on']!, _lentOnMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReminderRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReminderRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      )!,
      listName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}list_name'],
      )!,
      due: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due'],
      )!,
      timeZone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}time_zone'],
      )!,
      allDay: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}all_day'],
      )!,
      repeatFreq: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}repeat_freq'],
      )!,
      repeatInterval: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}repeat_interval'],
      )!,
      repeatWeekdays: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}repeat_weekdays'],
      )!,
      repeatDayOfMonth: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}repeat_day_of_month'],
      ),
      repeatUntil: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}repeat_until'],
      ),
      alertOffsets: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}alert_offsets'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      personId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}person_id'],
      ),
      amountCents: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_cents'],
      ),
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      originDevice: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}origin_device'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
      spawnedFrom: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}spawned_from'],
      ),
      anchorDue: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}anchor_due'],
      ),
      anchorAllDay: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}anchor_all_day'],
      )!,
      fieldStamps: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}field_stamps'],
      )!,
      doseTimes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dose_times'],
      )!,
      doseUnits: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}dose_units'],
      )!,
      stockWarnDays: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}stock_warn_days'],
      )!,
      lentOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lent_on'],
      ),
    );
  }

  @override
  $RemindersTable createAlias(String alias) {
    return $RemindersTable(attachedDatabase, alias);
  }
}

class ReminderRow extends DataClass implements Insertable<ReminderRow> {
  final String id;

  /// Nombre de `ReminderType` (fecha, meDeben, debo, factura…).
  final String type;
  final String title;
  final String notes;
  final String listName;

  /// Vencimiento en hora local de pared.
  final String due;

  /// Zona IANA en la que se creó (p. ej. America/Argentina/Buenos_Aires).
  final String timeZone;
  final bool allDay;
  final String repeatFreq;
  final int repeatInterval;

  /// Días de la semana separados por comas ("1,3,5"); vacío = el día de la fecha.
  final String repeatWeekdays;
  final int? repeatDayOfMonth;

  /// Último día posible (hora local de pared), o null.
  final String? repeatUntil;

  /// Minutos antes del vencimiento separados por comas. NULL = avisos por
  /// defecto del tipo; texto vacío = sin avisos.
  final String? alertOffsets;

  /// Nombre de `ReminderStatus` (activo, hecho, archivado).
  final String status;
  final String? personId;
  final int? amountCents;
  final String currency;

  /// Último cambio, milisegundos UTC.
  final int updatedAt;
  final String originDevice;
  final bool deleted;

  /// Id del recordatorio cuyo "Hecho" creó este (para "Deshacer"). Interno.
  final String? spawnedFrom;

  /// Vencimiento original de esta repetición antes de posponerla (hora local
  /// de pared), o NULL si no se pospuso. La serie sigue desde aquí.
  final String? anchorDue;

  /// Si la repetición original era de "todo el día". Solo vale con `anchor_due`.
  final bool anchorAllDay;

  /// (Esquema 4) Sello de la última vez que cambió cada campo: JSON {campo: ms UTC}.
  /// Lo escribe el repositorio al guardar; sirve para fusionar campo por campo.
  final String fieldStamps;

  /// Horarios de las tomas, minutos desde las 00:00 separados por comas.
  final String doseTimes;
  final int doseUnits;
  final int stockWarnDays;

  /// Prestados: día del préstamo (hora local de pared), o null.
  final String? lentOn;
  const ReminderRow({
    required this.id,
    required this.type,
    required this.title,
    required this.notes,
    required this.listName,
    required this.due,
    required this.timeZone,
    required this.allDay,
    required this.repeatFreq,
    required this.repeatInterval,
    required this.repeatWeekdays,
    this.repeatDayOfMonth,
    this.repeatUntil,
    this.alertOffsets,
    required this.status,
    this.personId,
    this.amountCents,
    required this.currency,
    required this.updatedAt,
    required this.originDevice,
    required this.deleted,
    this.spawnedFrom,
    this.anchorDue,
    required this.anchorAllDay,
    required this.fieldStamps,
    required this.doseTimes,
    required this.doseUnits,
    required this.stockWarnDays,
    this.lentOn,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['type'] = Variable<String>(type);
    map['title'] = Variable<String>(title);
    map['notes'] = Variable<String>(notes);
    map['list_name'] = Variable<String>(listName);
    map['due'] = Variable<String>(due);
    map['time_zone'] = Variable<String>(timeZone);
    map['all_day'] = Variable<bool>(allDay);
    map['repeat_freq'] = Variable<String>(repeatFreq);
    map['repeat_interval'] = Variable<int>(repeatInterval);
    map['repeat_weekdays'] = Variable<String>(repeatWeekdays);
    if (!nullToAbsent || repeatDayOfMonth != null) {
      map['repeat_day_of_month'] = Variable<int>(repeatDayOfMonth);
    }
    if (!nullToAbsent || repeatUntil != null) {
      map['repeat_until'] = Variable<String>(repeatUntil);
    }
    if (!nullToAbsent || alertOffsets != null) {
      map['alert_offsets'] = Variable<String>(alertOffsets);
    }
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || personId != null) {
      map['person_id'] = Variable<String>(personId);
    }
    if (!nullToAbsent || amountCents != null) {
      map['amount_cents'] = Variable<int>(amountCents);
    }
    map['currency'] = Variable<String>(currency);
    map['updated_at'] = Variable<int>(updatedAt);
    map['origin_device'] = Variable<String>(originDevice);
    map['deleted'] = Variable<bool>(deleted);
    if (!nullToAbsent || spawnedFrom != null) {
      map['spawned_from'] = Variable<String>(spawnedFrom);
    }
    if (!nullToAbsent || anchorDue != null) {
      map['anchor_due'] = Variable<String>(anchorDue);
    }
    map['anchor_all_day'] = Variable<bool>(anchorAllDay);
    map['field_stamps'] = Variable<String>(fieldStamps);
    map['dose_times'] = Variable<String>(doseTimes);
    map['dose_units'] = Variable<int>(doseUnits);
    map['stock_warn_days'] = Variable<int>(stockWarnDays);
    if (!nullToAbsent || lentOn != null) {
      map['lent_on'] = Variable<String>(lentOn);
    }
    return map;
  }

  RemindersCompanion toCompanion(bool nullToAbsent) {
    return RemindersCompanion(
      id: Value(id),
      type: Value(type),
      title: Value(title),
      notes: Value(notes),
      listName: Value(listName),
      due: Value(due),
      timeZone: Value(timeZone),
      allDay: Value(allDay),
      repeatFreq: Value(repeatFreq),
      repeatInterval: Value(repeatInterval),
      repeatWeekdays: Value(repeatWeekdays),
      repeatDayOfMonth: repeatDayOfMonth == null && nullToAbsent
          ? const Value.absent()
          : Value(repeatDayOfMonth),
      repeatUntil: repeatUntil == null && nullToAbsent
          ? const Value.absent()
          : Value(repeatUntil),
      alertOffsets: alertOffsets == null && nullToAbsent
          ? const Value.absent()
          : Value(alertOffsets),
      status: Value(status),
      personId: personId == null && nullToAbsent
          ? const Value.absent()
          : Value(personId),
      amountCents: amountCents == null && nullToAbsent
          ? const Value.absent()
          : Value(amountCents),
      currency: Value(currency),
      updatedAt: Value(updatedAt),
      originDevice: Value(originDevice),
      deleted: Value(deleted),
      spawnedFrom: spawnedFrom == null && nullToAbsent
          ? const Value.absent()
          : Value(spawnedFrom),
      anchorDue: anchorDue == null && nullToAbsent
          ? const Value.absent()
          : Value(anchorDue),
      anchorAllDay: Value(anchorAllDay),
      fieldStamps: Value(fieldStamps),
      doseTimes: Value(doseTimes),
      doseUnits: Value(doseUnits),
      stockWarnDays: Value(stockWarnDays),
      lentOn: lentOn == null && nullToAbsent
          ? const Value.absent()
          : Value(lentOn),
    );
  }

  factory ReminderRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReminderRow(
      id: serializer.fromJson<String>(json['id']),
      type: serializer.fromJson<String>(json['type']),
      title: serializer.fromJson<String>(json['title']),
      notes: serializer.fromJson<String>(json['notes']),
      listName: serializer.fromJson<String>(json['listName']),
      due: serializer.fromJson<String>(json['due']),
      timeZone: serializer.fromJson<String>(json['timeZone']),
      allDay: serializer.fromJson<bool>(json['allDay']),
      repeatFreq: serializer.fromJson<String>(json['repeatFreq']),
      repeatInterval: serializer.fromJson<int>(json['repeatInterval']),
      repeatWeekdays: serializer.fromJson<String>(json['repeatWeekdays']),
      repeatDayOfMonth: serializer.fromJson<int?>(json['repeatDayOfMonth']),
      repeatUntil: serializer.fromJson<String?>(json['repeatUntil']),
      alertOffsets: serializer.fromJson<String?>(json['alertOffsets']),
      status: serializer.fromJson<String>(json['status']),
      personId: serializer.fromJson<String?>(json['personId']),
      amountCents: serializer.fromJson<int?>(json['amountCents']),
      currency: serializer.fromJson<String>(json['currency']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      originDevice: serializer.fromJson<String>(json['originDevice']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      spawnedFrom: serializer.fromJson<String?>(json['spawnedFrom']),
      anchorDue: serializer.fromJson<String?>(json['anchorDue']),
      anchorAllDay: serializer.fromJson<bool>(json['anchorAllDay']),
      fieldStamps: serializer.fromJson<String>(json['fieldStamps']),
      doseTimes: serializer.fromJson<String>(json['doseTimes']),
      doseUnits: serializer.fromJson<int>(json['doseUnits']),
      stockWarnDays: serializer.fromJson<int>(json['stockWarnDays']),
      lentOn: serializer.fromJson<String?>(json['lentOn']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'type': serializer.toJson<String>(type),
      'title': serializer.toJson<String>(title),
      'notes': serializer.toJson<String>(notes),
      'listName': serializer.toJson<String>(listName),
      'due': serializer.toJson<String>(due),
      'timeZone': serializer.toJson<String>(timeZone),
      'allDay': serializer.toJson<bool>(allDay),
      'repeatFreq': serializer.toJson<String>(repeatFreq),
      'repeatInterval': serializer.toJson<int>(repeatInterval),
      'repeatWeekdays': serializer.toJson<String>(repeatWeekdays),
      'repeatDayOfMonth': serializer.toJson<int?>(repeatDayOfMonth),
      'repeatUntil': serializer.toJson<String?>(repeatUntil),
      'alertOffsets': serializer.toJson<String?>(alertOffsets),
      'status': serializer.toJson<String>(status),
      'personId': serializer.toJson<String?>(personId),
      'amountCents': serializer.toJson<int?>(amountCents),
      'currency': serializer.toJson<String>(currency),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'originDevice': serializer.toJson<String>(originDevice),
      'deleted': serializer.toJson<bool>(deleted),
      'spawnedFrom': serializer.toJson<String?>(spawnedFrom),
      'anchorDue': serializer.toJson<String?>(anchorDue),
      'anchorAllDay': serializer.toJson<bool>(anchorAllDay),
      'fieldStamps': serializer.toJson<String>(fieldStamps),
      'doseTimes': serializer.toJson<String>(doseTimes),
      'doseUnits': serializer.toJson<int>(doseUnits),
      'stockWarnDays': serializer.toJson<int>(stockWarnDays),
      'lentOn': serializer.toJson<String?>(lentOn),
    };
  }

  ReminderRow copyWith({
    String? id,
    String? type,
    String? title,
    String? notes,
    String? listName,
    String? due,
    String? timeZone,
    bool? allDay,
    String? repeatFreq,
    int? repeatInterval,
    String? repeatWeekdays,
    Value<int?> repeatDayOfMonth = const Value.absent(),
    Value<String?> repeatUntil = const Value.absent(),
    Value<String?> alertOffsets = const Value.absent(),
    String? status,
    Value<String?> personId = const Value.absent(),
    Value<int?> amountCents = const Value.absent(),
    String? currency,
    int? updatedAt,
    String? originDevice,
    bool? deleted,
    Value<String?> spawnedFrom = const Value.absent(),
    Value<String?> anchorDue = const Value.absent(),
    bool? anchorAllDay,
    String? fieldStamps,
    String? doseTimes,
    int? doseUnits,
    int? stockWarnDays,
    Value<String?> lentOn = const Value.absent(),
  }) => ReminderRow(
    id: id ?? this.id,
    type: type ?? this.type,
    title: title ?? this.title,
    notes: notes ?? this.notes,
    listName: listName ?? this.listName,
    due: due ?? this.due,
    timeZone: timeZone ?? this.timeZone,
    allDay: allDay ?? this.allDay,
    repeatFreq: repeatFreq ?? this.repeatFreq,
    repeatInterval: repeatInterval ?? this.repeatInterval,
    repeatWeekdays: repeatWeekdays ?? this.repeatWeekdays,
    repeatDayOfMonth: repeatDayOfMonth.present
        ? repeatDayOfMonth.value
        : this.repeatDayOfMonth,
    repeatUntil: repeatUntil.present ? repeatUntil.value : this.repeatUntil,
    alertOffsets: alertOffsets.present ? alertOffsets.value : this.alertOffsets,
    status: status ?? this.status,
    personId: personId.present ? personId.value : this.personId,
    amountCents: amountCents.present ? amountCents.value : this.amountCents,
    currency: currency ?? this.currency,
    updatedAt: updatedAt ?? this.updatedAt,
    originDevice: originDevice ?? this.originDevice,
    deleted: deleted ?? this.deleted,
    spawnedFrom: spawnedFrom.present ? spawnedFrom.value : this.spawnedFrom,
    anchorDue: anchorDue.present ? anchorDue.value : this.anchorDue,
    anchorAllDay: anchorAllDay ?? this.anchorAllDay,
    fieldStamps: fieldStamps ?? this.fieldStamps,
    doseTimes: doseTimes ?? this.doseTimes,
    doseUnits: doseUnits ?? this.doseUnits,
    stockWarnDays: stockWarnDays ?? this.stockWarnDays,
    lentOn: lentOn.present ? lentOn.value : this.lentOn,
  );
  ReminderRow copyWithCompanion(RemindersCompanion data) {
    return ReminderRow(
      id: data.id.present ? data.id.value : this.id,
      type: data.type.present ? data.type.value : this.type,
      title: data.title.present ? data.title.value : this.title,
      notes: data.notes.present ? data.notes.value : this.notes,
      listName: data.listName.present ? data.listName.value : this.listName,
      due: data.due.present ? data.due.value : this.due,
      timeZone: data.timeZone.present ? data.timeZone.value : this.timeZone,
      allDay: data.allDay.present ? data.allDay.value : this.allDay,
      repeatFreq: data.repeatFreq.present
          ? data.repeatFreq.value
          : this.repeatFreq,
      repeatInterval: data.repeatInterval.present
          ? data.repeatInterval.value
          : this.repeatInterval,
      repeatWeekdays: data.repeatWeekdays.present
          ? data.repeatWeekdays.value
          : this.repeatWeekdays,
      repeatDayOfMonth: data.repeatDayOfMonth.present
          ? data.repeatDayOfMonth.value
          : this.repeatDayOfMonth,
      repeatUntil: data.repeatUntil.present
          ? data.repeatUntil.value
          : this.repeatUntil,
      alertOffsets: data.alertOffsets.present
          ? data.alertOffsets.value
          : this.alertOffsets,
      status: data.status.present ? data.status.value : this.status,
      personId: data.personId.present ? data.personId.value : this.personId,
      amountCents: data.amountCents.present
          ? data.amountCents.value
          : this.amountCents,
      currency: data.currency.present ? data.currency.value : this.currency,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      originDevice: data.originDevice.present
          ? data.originDevice.value
          : this.originDevice,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      spawnedFrom: data.spawnedFrom.present
          ? data.spawnedFrom.value
          : this.spawnedFrom,
      anchorDue: data.anchorDue.present ? data.anchorDue.value : this.anchorDue,
      anchorAllDay: data.anchorAllDay.present
          ? data.anchorAllDay.value
          : this.anchorAllDay,
      fieldStamps: data.fieldStamps.present
          ? data.fieldStamps.value
          : this.fieldStamps,
      doseTimes: data.doseTimes.present ? data.doseTimes.value : this.doseTimes,
      doseUnits: data.doseUnits.present ? data.doseUnits.value : this.doseUnits,
      stockWarnDays: data.stockWarnDays.present
          ? data.stockWarnDays.value
          : this.stockWarnDays,
      lentOn: data.lentOn.present ? data.lentOn.value : this.lentOn,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReminderRow(')
          ..write('id: $id, ')
          ..write('type: $type, ')
          ..write('title: $title, ')
          ..write('notes: $notes, ')
          ..write('listName: $listName, ')
          ..write('due: $due, ')
          ..write('timeZone: $timeZone, ')
          ..write('allDay: $allDay, ')
          ..write('repeatFreq: $repeatFreq, ')
          ..write('repeatInterval: $repeatInterval, ')
          ..write('repeatWeekdays: $repeatWeekdays, ')
          ..write('repeatDayOfMonth: $repeatDayOfMonth, ')
          ..write('repeatUntil: $repeatUntil, ')
          ..write('alertOffsets: $alertOffsets, ')
          ..write('status: $status, ')
          ..write('personId: $personId, ')
          ..write('amountCents: $amountCents, ')
          ..write('currency: $currency, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('originDevice: $originDevice, ')
          ..write('deleted: $deleted, ')
          ..write('spawnedFrom: $spawnedFrom, ')
          ..write('anchorDue: $anchorDue, ')
          ..write('anchorAllDay: $anchorAllDay, ')
          ..write('fieldStamps: $fieldStamps, ')
          ..write('doseTimes: $doseTimes, ')
          ..write('doseUnits: $doseUnits, ')
          ..write('stockWarnDays: $stockWarnDays, ')
          ..write('lentOn: $lentOn')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    type,
    title,
    notes,
    listName,
    due,
    timeZone,
    allDay,
    repeatFreq,
    repeatInterval,
    repeatWeekdays,
    repeatDayOfMonth,
    repeatUntil,
    alertOffsets,
    status,
    personId,
    amountCents,
    currency,
    updatedAt,
    originDevice,
    deleted,
    spawnedFrom,
    anchorDue,
    anchorAllDay,
    fieldStamps,
    doseTimes,
    doseUnits,
    stockWarnDays,
    lentOn,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReminderRow &&
          other.id == this.id &&
          other.type == this.type &&
          other.title == this.title &&
          other.notes == this.notes &&
          other.listName == this.listName &&
          other.due == this.due &&
          other.timeZone == this.timeZone &&
          other.allDay == this.allDay &&
          other.repeatFreq == this.repeatFreq &&
          other.repeatInterval == this.repeatInterval &&
          other.repeatWeekdays == this.repeatWeekdays &&
          other.repeatDayOfMonth == this.repeatDayOfMonth &&
          other.repeatUntil == this.repeatUntil &&
          other.alertOffsets == this.alertOffsets &&
          other.status == this.status &&
          other.personId == this.personId &&
          other.amountCents == this.amountCents &&
          other.currency == this.currency &&
          other.updatedAt == this.updatedAt &&
          other.originDevice == this.originDevice &&
          other.deleted == this.deleted &&
          other.spawnedFrom == this.spawnedFrom &&
          other.anchorDue == this.anchorDue &&
          other.anchorAllDay == this.anchorAllDay &&
          other.fieldStamps == this.fieldStamps &&
          other.doseTimes == this.doseTimes &&
          other.doseUnits == this.doseUnits &&
          other.stockWarnDays == this.stockWarnDays &&
          other.lentOn == this.lentOn);
}

class RemindersCompanion extends UpdateCompanion<ReminderRow> {
  final Value<String> id;
  final Value<String> type;
  final Value<String> title;
  final Value<String> notes;
  final Value<String> listName;
  final Value<String> due;
  final Value<String> timeZone;
  final Value<bool> allDay;
  final Value<String> repeatFreq;
  final Value<int> repeatInterval;
  final Value<String> repeatWeekdays;
  final Value<int?> repeatDayOfMonth;
  final Value<String?> repeatUntil;
  final Value<String?> alertOffsets;
  final Value<String> status;
  final Value<String?> personId;
  final Value<int?> amountCents;
  final Value<String> currency;
  final Value<int> updatedAt;
  final Value<String> originDevice;
  final Value<bool> deleted;
  final Value<String?> spawnedFrom;
  final Value<String?> anchorDue;
  final Value<bool> anchorAllDay;
  final Value<String> fieldStamps;
  final Value<String> doseTimes;
  final Value<int> doseUnits;
  final Value<int> stockWarnDays;
  final Value<String?> lentOn;
  final Value<int> rowid;
  const RemindersCompanion({
    this.id = const Value.absent(),
    this.type = const Value.absent(),
    this.title = const Value.absent(),
    this.notes = const Value.absent(),
    this.listName = const Value.absent(),
    this.due = const Value.absent(),
    this.timeZone = const Value.absent(),
    this.allDay = const Value.absent(),
    this.repeatFreq = const Value.absent(),
    this.repeatInterval = const Value.absent(),
    this.repeatWeekdays = const Value.absent(),
    this.repeatDayOfMonth = const Value.absent(),
    this.repeatUntil = const Value.absent(),
    this.alertOffsets = const Value.absent(),
    this.status = const Value.absent(),
    this.personId = const Value.absent(),
    this.amountCents = const Value.absent(),
    this.currency = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.originDevice = const Value.absent(),
    this.deleted = const Value.absent(),
    this.spawnedFrom = const Value.absent(),
    this.anchorDue = const Value.absent(),
    this.anchorAllDay = const Value.absent(),
    this.fieldStamps = const Value.absent(),
    this.doseTimes = const Value.absent(),
    this.doseUnits = const Value.absent(),
    this.stockWarnDays = const Value.absent(),
    this.lentOn = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RemindersCompanion.insert({
    required String id,
    required String type,
    required String title,
    this.notes = const Value.absent(),
    this.listName = const Value.absent(),
    required String due,
    this.timeZone = const Value.absent(),
    this.allDay = const Value.absent(),
    this.repeatFreq = const Value.absent(),
    this.repeatInterval = const Value.absent(),
    this.repeatWeekdays = const Value.absent(),
    this.repeatDayOfMonth = const Value.absent(),
    this.repeatUntil = const Value.absent(),
    this.alertOffsets = const Value.absent(),
    this.status = const Value.absent(),
    this.personId = const Value.absent(),
    this.amountCents = const Value.absent(),
    this.currency = const Value.absent(),
    required int updatedAt,
    this.originDevice = const Value.absent(),
    this.deleted = const Value.absent(),
    this.spawnedFrom = const Value.absent(),
    this.anchorDue = const Value.absent(),
    this.anchorAllDay = const Value.absent(),
    this.fieldStamps = const Value.absent(),
    this.doseTimes = const Value.absent(),
    this.doseUnits = const Value.absent(),
    this.stockWarnDays = const Value.absent(),
    this.lentOn = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       type = Value(type),
       title = Value(title),
       due = Value(due),
       updatedAt = Value(updatedAt);
  static Insertable<ReminderRow> custom({
    Expression<String>? id,
    Expression<String>? type,
    Expression<String>? title,
    Expression<String>? notes,
    Expression<String>? listName,
    Expression<String>? due,
    Expression<String>? timeZone,
    Expression<bool>? allDay,
    Expression<String>? repeatFreq,
    Expression<int>? repeatInterval,
    Expression<String>? repeatWeekdays,
    Expression<int>? repeatDayOfMonth,
    Expression<String>? repeatUntil,
    Expression<String>? alertOffsets,
    Expression<String>? status,
    Expression<String>? personId,
    Expression<int>? amountCents,
    Expression<String>? currency,
    Expression<int>? updatedAt,
    Expression<String>? originDevice,
    Expression<bool>? deleted,
    Expression<String>? spawnedFrom,
    Expression<String>? anchorDue,
    Expression<bool>? anchorAllDay,
    Expression<String>? fieldStamps,
    Expression<String>? doseTimes,
    Expression<int>? doseUnits,
    Expression<int>? stockWarnDays,
    Expression<String>? lentOn,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (type != null) 'type': type,
      if (title != null) 'title': title,
      if (notes != null) 'notes': notes,
      if (listName != null) 'list_name': listName,
      if (due != null) 'due': due,
      if (timeZone != null) 'time_zone': timeZone,
      if (allDay != null) 'all_day': allDay,
      if (repeatFreq != null) 'repeat_freq': repeatFreq,
      if (repeatInterval != null) 'repeat_interval': repeatInterval,
      if (repeatWeekdays != null) 'repeat_weekdays': repeatWeekdays,
      if (repeatDayOfMonth != null) 'repeat_day_of_month': repeatDayOfMonth,
      if (repeatUntil != null) 'repeat_until': repeatUntil,
      if (alertOffsets != null) 'alert_offsets': alertOffsets,
      if (status != null) 'status': status,
      if (personId != null) 'person_id': personId,
      if (amountCents != null) 'amount_cents': amountCents,
      if (currency != null) 'currency': currency,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (originDevice != null) 'origin_device': originDevice,
      if (deleted != null) 'deleted': deleted,
      if (spawnedFrom != null) 'spawned_from': spawnedFrom,
      if (anchorDue != null) 'anchor_due': anchorDue,
      if (anchorAllDay != null) 'anchor_all_day': anchorAllDay,
      if (fieldStamps != null) 'field_stamps': fieldStamps,
      if (doseTimes != null) 'dose_times': doseTimes,
      if (doseUnits != null) 'dose_units': doseUnits,
      if (stockWarnDays != null) 'stock_warn_days': stockWarnDays,
      if (lentOn != null) 'lent_on': lentOn,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RemindersCompanion copyWith({
    Value<String>? id,
    Value<String>? type,
    Value<String>? title,
    Value<String>? notes,
    Value<String>? listName,
    Value<String>? due,
    Value<String>? timeZone,
    Value<bool>? allDay,
    Value<String>? repeatFreq,
    Value<int>? repeatInterval,
    Value<String>? repeatWeekdays,
    Value<int?>? repeatDayOfMonth,
    Value<String?>? repeatUntil,
    Value<String?>? alertOffsets,
    Value<String>? status,
    Value<String?>? personId,
    Value<int?>? amountCents,
    Value<String>? currency,
    Value<int>? updatedAt,
    Value<String>? originDevice,
    Value<bool>? deleted,
    Value<String?>? spawnedFrom,
    Value<String?>? anchorDue,
    Value<bool>? anchorAllDay,
    Value<String>? fieldStamps,
    Value<String>? doseTimes,
    Value<int>? doseUnits,
    Value<int>? stockWarnDays,
    Value<String?>? lentOn,
    Value<int>? rowid,
  }) {
    return RemindersCompanion(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      listName: listName ?? this.listName,
      due: due ?? this.due,
      timeZone: timeZone ?? this.timeZone,
      allDay: allDay ?? this.allDay,
      repeatFreq: repeatFreq ?? this.repeatFreq,
      repeatInterval: repeatInterval ?? this.repeatInterval,
      repeatWeekdays: repeatWeekdays ?? this.repeatWeekdays,
      repeatDayOfMonth: repeatDayOfMonth ?? this.repeatDayOfMonth,
      repeatUntil: repeatUntil ?? this.repeatUntil,
      alertOffsets: alertOffsets ?? this.alertOffsets,
      status: status ?? this.status,
      personId: personId ?? this.personId,
      amountCents: amountCents ?? this.amountCents,
      currency: currency ?? this.currency,
      updatedAt: updatedAt ?? this.updatedAt,
      originDevice: originDevice ?? this.originDevice,
      deleted: deleted ?? this.deleted,
      spawnedFrom: spawnedFrom ?? this.spawnedFrom,
      anchorDue: anchorDue ?? this.anchorDue,
      anchorAllDay: anchorAllDay ?? this.anchorAllDay,
      fieldStamps: fieldStamps ?? this.fieldStamps,
      doseTimes: doseTimes ?? this.doseTimes,
      doseUnits: doseUnits ?? this.doseUnits,
      stockWarnDays: stockWarnDays ?? this.stockWarnDays,
      lentOn: lentOn ?? this.lentOn,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (listName.present) {
      map['list_name'] = Variable<String>(listName.value);
    }
    if (due.present) {
      map['due'] = Variable<String>(due.value);
    }
    if (timeZone.present) {
      map['time_zone'] = Variable<String>(timeZone.value);
    }
    if (allDay.present) {
      map['all_day'] = Variable<bool>(allDay.value);
    }
    if (repeatFreq.present) {
      map['repeat_freq'] = Variable<String>(repeatFreq.value);
    }
    if (repeatInterval.present) {
      map['repeat_interval'] = Variable<int>(repeatInterval.value);
    }
    if (repeatWeekdays.present) {
      map['repeat_weekdays'] = Variable<String>(repeatWeekdays.value);
    }
    if (repeatDayOfMonth.present) {
      map['repeat_day_of_month'] = Variable<int>(repeatDayOfMonth.value);
    }
    if (repeatUntil.present) {
      map['repeat_until'] = Variable<String>(repeatUntil.value);
    }
    if (alertOffsets.present) {
      map['alert_offsets'] = Variable<String>(alertOffsets.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (personId.present) {
      map['person_id'] = Variable<String>(personId.value);
    }
    if (amountCents.present) {
      map['amount_cents'] = Variable<int>(amountCents.value);
    }
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (originDevice.present) {
      map['origin_device'] = Variable<String>(originDevice.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (spawnedFrom.present) {
      map['spawned_from'] = Variable<String>(spawnedFrom.value);
    }
    if (anchorDue.present) {
      map['anchor_due'] = Variable<String>(anchorDue.value);
    }
    if (anchorAllDay.present) {
      map['anchor_all_day'] = Variable<bool>(anchorAllDay.value);
    }
    if (fieldStamps.present) {
      map['field_stamps'] = Variable<String>(fieldStamps.value);
    }
    if (doseTimes.present) {
      map['dose_times'] = Variable<String>(doseTimes.value);
    }
    if (doseUnits.present) {
      map['dose_units'] = Variable<int>(doseUnits.value);
    }
    if (stockWarnDays.present) {
      map['stock_warn_days'] = Variable<int>(stockWarnDays.value);
    }
    if (lentOn.present) {
      map['lent_on'] = Variable<String>(lentOn.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RemindersCompanion(')
          ..write('id: $id, ')
          ..write('type: $type, ')
          ..write('title: $title, ')
          ..write('notes: $notes, ')
          ..write('listName: $listName, ')
          ..write('due: $due, ')
          ..write('timeZone: $timeZone, ')
          ..write('allDay: $allDay, ')
          ..write('repeatFreq: $repeatFreq, ')
          ..write('repeatInterval: $repeatInterval, ')
          ..write('repeatWeekdays: $repeatWeekdays, ')
          ..write('repeatDayOfMonth: $repeatDayOfMonth, ')
          ..write('repeatUntil: $repeatUntil, ')
          ..write('alertOffsets: $alertOffsets, ')
          ..write('status: $status, ')
          ..write('personId: $personId, ')
          ..write('amountCents: $amountCents, ')
          ..write('currency: $currency, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('originDevice: $originDevice, ')
          ..write('deleted: $deleted, ')
          ..write('spawnedFrom: $spawnedFrom, ')
          ..write('anchorDue: $anchorDue, ')
          ..write('anchorAllDay: $anchorAllDay, ')
          ..write('fieldStamps: $fieldStamps, ')
          ..write('doseTimes: $doseTimes, ')
          ..write('doseUnits: $doseUnits, ')
          ..write('stockWarnDays: $stockWarnDays, ')
          ..write('lentOn: $lentOn, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PeopleTable extends People with TableInfo<$PeopleTable, PersonRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PeopleTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _phoneMeta = const VerificationMeta('phone');
  @override
  late final GeneratedColumn<String> phone = GeneratedColumn<String>(
    'phone',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originDeviceMeta = const VerificationMeta(
    'originDevice',
  );
  @override
  late final GeneratedColumn<String> originDevice = GeneratedColumn<String>(
    'origin_device',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _fieldStampsMeta = const VerificationMeta(
    'fieldStamps',
  );
  @override
  late final GeneratedColumn<String> fieldStamps = GeneratedColumn<String>(
    'field_stamps',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    phone,
    notes,
    updatedAt,
    originDevice,
    deleted,
    fieldStamps,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'people';
  @override
  VerificationContext validateIntegrity(
    Insertable<PersonRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('phone')) {
      context.handle(
        _phoneMeta,
        phone.isAcceptableOrUnknown(data['phone']!, _phoneMeta),
      );
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('origin_device')) {
      context.handle(
        _originDeviceMeta,
        originDevice.isAcceptableOrUnknown(
          data['origin_device']!,
          _originDeviceMeta,
        ),
      );
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    if (data.containsKey('field_stamps')) {
      context.handle(
        _fieldStampsMeta,
        fieldStamps.isAcceptableOrUnknown(
          data['field_stamps']!,
          _fieldStampsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PersonRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PersonRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      phone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}phone'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      originDevice: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}origin_device'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
      fieldStamps: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}field_stamps'],
      )!,
    );
  }

  @override
  $PeopleTable createAlias(String alias) {
    return $PeopleTable(attachedDatabase, alias);
  }
}

class PersonRow extends DataClass implements Insertable<PersonRow> {
  final String id;
  final String name;
  final String phone;
  final String notes;
  final int updatedAt;
  final String originDevice;
  final bool deleted;

  /// (Esquema 4) Sello de la última vez que cambió cada campo: JSON {campo: ms UTC}.
  /// Lo escribe el repositorio al guardar; sirve para fusionar campo por campo.
  final String fieldStamps;
  const PersonRow({
    required this.id,
    required this.name,
    required this.phone,
    required this.notes,
    required this.updatedAt,
    required this.originDevice,
    required this.deleted,
    required this.fieldStamps,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['phone'] = Variable<String>(phone);
    map['notes'] = Variable<String>(notes);
    map['updated_at'] = Variable<int>(updatedAt);
    map['origin_device'] = Variable<String>(originDevice);
    map['deleted'] = Variable<bool>(deleted);
    map['field_stamps'] = Variable<String>(fieldStamps);
    return map;
  }

  PeopleCompanion toCompanion(bool nullToAbsent) {
    return PeopleCompanion(
      id: Value(id),
      name: Value(name),
      phone: Value(phone),
      notes: Value(notes),
      updatedAt: Value(updatedAt),
      originDevice: Value(originDevice),
      deleted: Value(deleted),
      fieldStamps: Value(fieldStamps),
    );
  }

  factory PersonRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PersonRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      phone: serializer.fromJson<String>(json['phone']),
      notes: serializer.fromJson<String>(json['notes']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      originDevice: serializer.fromJson<String>(json['originDevice']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      fieldStamps: serializer.fromJson<String>(json['fieldStamps']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'phone': serializer.toJson<String>(phone),
      'notes': serializer.toJson<String>(notes),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'originDevice': serializer.toJson<String>(originDevice),
      'deleted': serializer.toJson<bool>(deleted),
      'fieldStamps': serializer.toJson<String>(fieldStamps),
    };
  }

  PersonRow copyWith({
    String? id,
    String? name,
    String? phone,
    String? notes,
    int? updatedAt,
    String? originDevice,
    bool? deleted,
    String? fieldStamps,
  }) => PersonRow(
    id: id ?? this.id,
    name: name ?? this.name,
    phone: phone ?? this.phone,
    notes: notes ?? this.notes,
    updatedAt: updatedAt ?? this.updatedAt,
    originDevice: originDevice ?? this.originDevice,
    deleted: deleted ?? this.deleted,
    fieldStamps: fieldStamps ?? this.fieldStamps,
  );
  PersonRow copyWithCompanion(PeopleCompanion data) {
    return PersonRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      phone: data.phone.present ? data.phone.value : this.phone,
      notes: data.notes.present ? data.notes.value : this.notes,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      originDevice: data.originDevice.present
          ? data.originDevice.value
          : this.originDevice,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      fieldStamps: data.fieldStamps.present
          ? data.fieldStamps.value
          : this.fieldStamps,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PersonRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('phone: $phone, ')
          ..write('notes: $notes, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('originDevice: $originDevice, ')
          ..write('deleted: $deleted, ')
          ..write('fieldStamps: $fieldStamps')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    phone,
    notes,
    updatedAt,
    originDevice,
    deleted,
    fieldStamps,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PersonRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.phone == this.phone &&
          other.notes == this.notes &&
          other.updatedAt == this.updatedAt &&
          other.originDevice == this.originDevice &&
          other.deleted == this.deleted &&
          other.fieldStamps == this.fieldStamps);
}

class PeopleCompanion extends UpdateCompanion<PersonRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> phone;
  final Value<String> notes;
  final Value<int> updatedAt;
  final Value<String> originDevice;
  final Value<bool> deleted;
  final Value<String> fieldStamps;
  final Value<int> rowid;
  const PeopleCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.phone = const Value.absent(),
    this.notes = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.originDevice = const Value.absent(),
    this.deleted = const Value.absent(),
    this.fieldStamps = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PeopleCompanion.insert({
    required String id,
    required String name,
    this.phone = const Value.absent(),
    this.notes = const Value.absent(),
    required int updatedAt,
    this.originDevice = const Value.absent(),
    this.deleted = const Value.absent(),
    this.fieldStamps = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       updatedAt = Value(updatedAt);
  static Insertable<PersonRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? phone,
    Expression<String>? notes,
    Expression<int>? updatedAt,
    Expression<String>? originDevice,
    Expression<bool>? deleted,
    Expression<String>? fieldStamps,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (phone != null) 'phone': phone,
      if (notes != null) 'notes': notes,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (originDevice != null) 'origin_device': originDevice,
      if (deleted != null) 'deleted': deleted,
      if (fieldStamps != null) 'field_stamps': fieldStamps,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PeopleCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? phone,
    Value<String>? notes,
    Value<int>? updatedAt,
    Value<String>? originDevice,
    Value<bool>? deleted,
    Value<String>? fieldStamps,
    Value<int>? rowid,
  }) {
    return PeopleCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      notes: notes ?? this.notes,
      updatedAt: updatedAt ?? this.updatedAt,
      originDevice: originDevice ?? this.originDevice,
      deleted: deleted ?? this.deleted,
      fieldStamps: fieldStamps ?? this.fieldStamps,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (phone.present) {
      map['phone'] = Variable<String>(phone.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (originDevice.present) {
      map['origin_device'] = Variable<String>(originDevice.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (fieldStamps.present) {
      map['field_stamps'] = Variable<String>(fieldStamps.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PeopleCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('phone: $phone, ')
          ..write('notes: $notes, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('originDevice: $originDevice, ')
          ..write('deleted: $deleted, ')
          ..write('fieldStamps: $fieldStamps, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PaymentsTable extends Payments
    with TableInfo<$PaymentsTable, PaymentRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PaymentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reminderIdMeta = const VerificationMeta(
    'reminderId',
  );
  @override
  late final GeneratedColumn<String> reminderId = GeneratedColumn<String>(
    'reminder_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountCentsMeta = const VerificationMeta(
    'amountCents',
  );
  @override
  late final GeneratedColumn<int> amountCents = GeneratedColumn<int>(
    'amount_cents',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<String> date = GeneratedColumn<String>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originDeviceMeta = const VerificationMeta(
    'originDevice',
  );
  @override
  late final GeneratedColumn<String> originDevice = GeneratedColumn<String>(
    'origin_device',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _fromCompleteMeta = const VerificationMeta(
    'fromComplete',
  );
  @override
  late final GeneratedColumn<bool> fromComplete = GeneratedColumn<bool>(
    'from_complete',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("from_complete" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _fieldStampsMeta = const VerificationMeta(
    'fieldStamps',
  );
  @override
  late final GeneratedColumn<String> fieldStamps = GeneratedColumn<String>(
    'field_stamps',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    reminderId,
    amountCents,
    date,
    note,
    updatedAt,
    originDevice,
    deleted,
    fromComplete,
    fieldStamps,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'payments';
  @override
  VerificationContext validateIntegrity(
    Insertable<PaymentRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('reminder_id')) {
      context.handle(
        _reminderIdMeta,
        reminderId.isAcceptableOrUnknown(data['reminder_id']!, _reminderIdMeta),
      );
    } else if (isInserting) {
      context.missing(_reminderIdMeta);
    }
    if (data.containsKey('amount_cents')) {
      context.handle(
        _amountCentsMeta,
        amountCents.isAcceptableOrUnknown(
          data['amount_cents']!,
          _amountCentsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountCentsMeta);
    }
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('origin_device')) {
      context.handle(
        _originDeviceMeta,
        originDevice.isAcceptableOrUnknown(
          data['origin_device']!,
          _originDeviceMeta,
        ),
      );
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    if (data.containsKey('from_complete')) {
      context.handle(
        _fromCompleteMeta,
        fromComplete.isAcceptableOrUnknown(
          data['from_complete']!,
          _fromCompleteMeta,
        ),
      );
    }
    if (data.containsKey('field_stamps')) {
      context.handle(
        _fieldStampsMeta,
        fieldStamps.isAcceptableOrUnknown(
          data['field_stamps']!,
          _fieldStampsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PaymentRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PaymentRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      reminderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reminder_id'],
      )!,
      amountCents: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_cents'],
      )!,
      date: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      originDevice: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}origin_device'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
      fromComplete: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}from_complete'],
      )!,
      fieldStamps: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}field_stamps'],
      )!,
    );
  }

  @override
  $PaymentsTable createAlias(String alias) {
    return $PaymentsTable(attachedDatabase, alias);
  }
}

class PaymentRow extends DataClass implements Insertable<PaymentRow> {
  final String id;

  /// Sin clave foránea: al sincronizar el pago puede llegar antes que la deuda.
  final String reminderId;
  final int amountCents;

  /// Fecha del pago en hora local de pared.
  final String date;
  final String note;
  final int updatedAt;
  final String originDevice;
  final bool deleted;

  /// (Esquema 3) Lo creó "Hecho" en la deuda para saldar lo que faltaba, y
  /// "Deshacer" lo quita (`Payment.fromComplete`). **Se sincroniza** con el
  /// resto del pago: cada vez que cambia se sella `updated_at` y `origin_device`.
  final bool fromComplete;

  /// (Esquema 4) Sello de la última vez que cambió cada campo: JSON {campo: ms UTC}.
  /// Lo escribe el repositorio al guardar; sirve para fusionar campo por campo.
  final String fieldStamps;
  const PaymentRow({
    required this.id,
    required this.reminderId,
    required this.amountCents,
    required this.date,
    required this.note,
    required this.updatedAt,
    required this.originDevice,
    required this.deleted,
    required this.fromComplete,
    required this.fieldStamps,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['reminder_id'] = Variable<String>(reminderId);
    map['amount_cents'] = Variable<int>(amountCents);
    map['date'] = Variable<String>(date);
    map['note'] = Variable<String>(note);
    map['updated_at'] = Variable<int>(updatedAt);
    map['origin_device'] = Variable<String>(originDevice);
    map['deleted'] = Variable<bool>(deleted);
    map['from_complete'] = Variable<bool>(fromComplete);
    map['field_stamps'] = Variable<String>(fieldStamps);
    return map;
  }

  PaymentsCompanion toCompanion(bool nullToAbsent) {
    return PaymentsCompanion(
      id: Value(id),
      reminderId: Value(reminderId),
      amountCents: Value(amountCents),
      date: Value(date),
      note: Value(note),
      updatedAt: Value(updatedAt),
      originDevice: Value(originDevice),
      deleted: Value(deleted),
      fromComplete: Value(fromComplete),
      fieldStamps: Value(fieldStamps),
    );
  }

  factory PaymentRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PaymentRow(
      id: serializer.fromJson<String>(json['id']),
      reminderId: serializer.fromJson<String>(json['reminderId']),
      amountCents: serializer.fromJson<int>(json['amountCents']),
      date: serializer.fromJson<String>(json['date']),
      note: serializer.fromJson<String>(json['note']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      originDevice: serializer.fromJson<String>(json['originDevice']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      fromComplete: serializer.fromJson<bool>(json['fromComplete']),
      fieldStamps: serializer.fromJson<String>(json['fieldStamps']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'reminderId': serializer.toJson<String>(reminderId),
      'amountCents': serializer.toJson<int>(amountCents),
      'date': serializer.toJson<String>(date),
      'note': serializer.toJson<String>(note),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'originDevice': serializer.toJson<String>(originDevice),
      'deleted': serializer.toJson<bool>(deleted),
      'fromComplete': serializer.toJson<bool>(fromComplete),
      'fieldStamps': serializer.toJson<String>(fieldStamps),
    };
  }

  PaymentRow copyWith({
    String? id,
    String? reminderId,
    int? amountCents,
    String? date,
    String? note,
    int? updatedAt,
    String? originDevice,
    bool? deleted,
    bool? fromComplete,
    String? fieldStamps,
  }) => PaymentRow(
    id: id ?? this.id,
    reminderId: reminderId ?? this.reminderId,
    amountCents: amountCents ?? this.amountCents,
    date: date ?? this.date,
    note: note ?? this.note,
    updatedAt: updatedAt ?? this.updatedAt,
    originDevice: originDevice ?? this.originDevice,
    deleted: deleted ?? this.deleted,
    fromComplete: fromComplete ?? this.fromComplete,
    fieldStamps: fieldStamps ?? this.fieldStamps,
  );
  PaymentRow copyWithCompanion(PaymentsCompanion data) {
    return PaymentRow(
      id: data.id.present ? data.id.value : this.id,
      reminderId: data.reminderId.present
          ? data.reminderId.value
          : this.reminderId,
      amountCents: data.amountCents.present
          ? data.amountCents.value
          : this.amountCents,
      date: data.date.present ? data.date.value : this.date,
      note: data.note.present ? data.note.value : this.note,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      originDevice: data.originDevice.present
          ? data.originDevice.value
          : this.originDevice,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      fromComplete: data.fromComplete.present
          ? data.fromComplete.value
          : this.fromComplete,
      fieldStamps: data.fieldStamps.present
          ? data.fieldStamps.value
          : this.fieldStamps,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PaymentRow(')
          ..write('id: $id, ')
          ..write('reminderId: $reminderId, ')
          ..write('amountCents: $amountCents, ')
          ..write('date: $date, ')
          ..write('note: $note, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('originDevice: $originDevice, ')
          ..write('deleted: $deleted, ')
          ..write('fromComplete: $fromComplete, ')
          ..write('fieldStamps: $fieldStamps')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    reminderId,
    amountCents,
    date,
    note,
    updatedAt,
    originDevice,
    deleted,
    fromComplete,
    fieldStamps,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PaymentRow &&
          other.id == this.id &&
          other.reminderId == this.reminderId &&
          other.amountCents == this.amountCents &&
          other.date == this.date &&
          other.note == this.note &&
          other.updatedAt == this.updatedAt &&
          other.originDevice == this.originDevice &&
          other.deleted == this.deleted &&
          other.fromComplete == this.fromComplete &&
          other.fieldStamps == this.fieldStamps);
}

class PaymentsCompanion extends UpdateCompanion<PaymentRow> {
  final Value<String> id;
  final Value<String> reminderId;
  final Value<int> amountCents;
  final Value<String> date;
  final Value<String> note;
  final Value<int> updatedAt;
  final Value<String> originDevice;
  final Value<bool> deleted;
  final Value<bool> fromComplete;
  final Value<String> fieldStamps;
  final Value<int> rowid;
  const PaymentsCompanion({
    this.id = const Value.absent(),
    this.reminderId = const Value.absent(),
    this.amountCents = const Value.absent(),
    this.date = const Value.absent(),
    this.note = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.originDevice = const Value.absent(),
    this.deleted = const Value.absent(),
    this.fromComplete = const Value.absent(),
    this.fieldStamps = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PaymentsCompanion.insert({
    required String id,
    required String reminderId,
    required int amountCents,
    required String date,
    this.note = const Value.absent(),
    required int updatedAt,
    this.originDevice = const Value.absent(),
    this.deleted = const Value.absent(),
    this.fromComplete = const Value.absent(),
    this.fieldStamps = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       reminderId = Value(reminderId),
       amountCents = Value(amountCents),
       date = Value(date),
       updatedAt = Value(updatedAt);
  static Insertable<PaymentRow> custom({
    Expression<String>? id,
    Expression<String>? reminderId,
    Expression<int>? amountCents,
    Expression<String>? date,
    Expression<String>? note,
    Expression<int>? updatedAt,
    Expression<String>? originDevice,
    Expression<bool>? deleted,
    Expression<bool>? fromComplete,
    Expression<String>? fieldStamps,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (reminderId != null) 'reminder_id': reminderId,
      if (amountCents != null) 'amount_cents': amountCents,
      if (date != null) 'date': date,
      if (note != null) 'note': note,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (originDevice != null) 'origin_device': originDevice,
      if (deleted != null) 'deleted': deleted,
      if (fromComplete != null) 'from_complete': fromComplete,
      if (fieldStamps != null) 'field_stamps': fieldStamps,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PaymentsCompanion copyWith({
    Value<String>? id,
    Value<String>? reminderId,
    Value<int>? amountCents,
    Value<String>? date,
    Value<String>? note,
    Value<int>? updatedAt,
    Value<String>? originDevice,
    Value<bool>? deleted,
    Value<bool>? fromComplete,
    Value<String>? fieldStamps,
    Value<int>? rowid,
  }) {
    return PaymentsCompanion(
      id: id ?? this.id,
      reminderId: reminderId ?? this.reminderId,
      amountCents: amountCents ?? this.amountCents,
      date: date ?? this.date,
      note: note ?? this.note,
      updatedAt: updatedAt ?? this.updatedAt,
      originDevice: originDevice ?? this.originDevice,
      deleted: deleted ?? this.deleted,
      fromComplete: fromComplete ?? this.fromComplete,
      fieldStamps: fieldStamps ?? this.fieldStamps,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (reminderId.present) {
      map['reminder_id'] = Variable<String>(reminderId.value);
    }
    if (amountCents.present) {
      map['amount_cents'] = Variable<int>(amountCents.value);
    }
    if (date.present) {
      map['date'] = Variable<String>(date.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (originDevice.present) {
      map['origin_device'] = Variable<String>(originDevice.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (fromComplete.present) {
      map['from_complete'] = Variable<bool>(fromComplete.value);
    }
    if (fieldStamps.present) {
      map['field_stamps'] = Variable<String>(fieldStamps.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PaymentsCompanion(')
          ..write('id: $id, ')
          ..write('reminderId: $reminderId, ')
          ..write('amountCents: $amountCents, ')
          ..write('date: $date, ')
          ..write('note: $note, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('originDevice: $originDevice, ')
          ..write('deleted: $deleted, ')
          ..write('fromComplete: $fromComplete, ')
          ..write('fieldStamps: $fieldStamps, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DevicesTable extends Devices with TableInfo<$DevicesTable, DeviceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DevicesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _platformMeta = const VerificationMeta(
    'platform',
  );
  @override
  late final GeneratedColumn<String> platform = GeneratedColumn<String>(
    'platform',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _isThisDeviceMeta = const VerificationMeta(
    'isThisDevice',
  );
  @override
  late final GeneratedColumn<bool> isThisDevice = GeneratedColumn<bool>(
    'is_this_device',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_this_device" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _publicKeyMeta = const VerificationMeta(
    'publicKey',
  );
  @override
  late final GeneratedColumn<String> publicKey = GeneratedColumn<String>(
    'public_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pairedAtMeta = const VerificationMeta(
    'pairedAt',
  );
  @override
  late final GeneratedColumn<int> pairedAt = GeneratedColumn<int>(
    'paired_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSyncAtMeta = const VerificationMeta(
    'lastSyncAt',
  );
  @override
  late final GeneratedColumn<int> lastSyncAt = GeneratedColumn<int>(
    'last_sync_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    platform,
    isThisDevice,
    publicKey,
    pairedAt,
    lastSyncAt,
    updatedAt,
    deleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'devices';
  @override
  VerificationContext validateIntegrity(
    Insertable<DeviceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    }
    if (data.containsKey('platform')) {
      context.handle(
        _platformMeta,
        platform.isAcceptableOrUnknown(data['platform']!, _platformMeta),
      );
    }
    if (data.containsKey('is_this_device')) {
      context.handle(
        _isThisDeviceMeta,
        isThisDevice.isAcceptableOrUnknown(
          data['is_this_device']!,
          _isThisDeviceMeta,
        ),
      );
    }
    if (data.containsKey('public_key')) {
      context.handle(
        _publicKeyMeta,
        publicKey.isAcceptableOrUnknown(data['public_key']!, _publicKeyMeta),
      );
    }
    if (data.containsKey('paired_at')) {
      context.handle(
        _pairedAtMeta,
        pairedAt.isAcceptableOrUnknown(data['paired_at']!, _pairedAtMeta),
      );
    }
    if (data.containsKey('last_sync_at')) {
      context.handle(
        _lastSyncAtMeta,
        lastSyncAt.isAcceptableOrUnknown(
          data['last_sync_at']!,
          _lastSyncAtMeta,
        ),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DeviceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DeviceRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      platform: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}platform'],
      )!,
      isThisDevice: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_this_device'],
      )!,
      publicKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}public_key'],
      ),
      pairedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paired_at'],
      ),
      lastSyncAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_sync_at'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
    );
  }

  @override
  $DevicesTable createAlias(String alias) {
    return $DevicesTable(attachedDatabase, alias);
  }
}

class DeviceRow extends DataClass implements Insertable<DeviceRow> {
  final String id;
  final String name;

  /// "android" o "windows".
  final String platform;
  final bool isThisDevice;

  /// Clave pública X25519 del emparejamiento (fase 3), en base64.
  final String? publicKey;

  /// Milisegundos UTC.
  final int? pairedAt;
  final int? lastSyncAt;
  final int updatedAt;
  final bool deleted;
  const DeviceRow({
    required this.id,
    required this.name,
    required this.platform,
    required this.isThisDevice,
    this.publicKey,
    this.pairedAt,
    this.lastSyncAt,
    required this.updatedAt,
    required this.deleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['platform'] = Variable<String>(platform);
    map['is_this_device'] = Variable<bool>(isThisDevice);
    if (!nullToAbsent || publicKey != null) {
      map['public_key'] = Variable<String>(publicKey);
    }
    if (!nullToAbsent || pairedAt != null) {
      map['paired_at'] = Variable<int>(pairedAt);
    }
    if (!nullToAbsent || lastSyncAt != null) {
      map['last_sync_at'] = Variable<int>(lastSyncAt);
    }
    map['updated_at'] = Variable<int>(updatedAt);
    map['deleted'] = Variable<bool>(deleted);
    return map;
  }

  DevicesCompanion toCompanion(bool nullToAbsent) {
    return DevicesCompanion(
      id: Value(id),
      name: Value(name),
      platform: Value(platform),
      isThisDevice: Value(isThisDevice),
      publicKey: publicKey == null && nullToAbsent
          ? const Value.absent()
          : Value(publicKey),
      pairedAt: pairedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(pairedAt),
      lastSyncAt: lastSyncAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSyncAt),
      updatedAt: Value(updatedAt),
      deleted: Value(deleted),
    );
  }

  factory DeviceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DeviceRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      platform: serializer.fromJson<String>(json['platform']),
      isThisDevice: serializer.fromJson<bool>(json['isThisDevice']),
      publicKey: serializer.fromJson<String?>(json['publicKey']),
      pairedAt: serializer.fromJson<int?>(json['pairedAt']),
      lastSyncAt: serializer.fromJson<int?>(json['lastSyncAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deleted: serializer.fromJson<bool>(json['deleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'platform': serializer.toJson<String>(platform),
      'isThisDevice': serializer.toJson<bool>(isThisDevice),
      'publicKey': serializer.toJson<String?>(publicKey),
      'pairedAt': serializer.toJson<int?>(pairedAt),
      'lastSyncAt': serializer.toJson<int?>(lastSyncAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deleted': serializer.toJson<bool>(deleted),
    };
  }

  DeviceRow copyWith({
    String? id,
    String? name,
    String? platform,
    bool? isThisDevice,
    Value<String?> publicKey = const Value.absent(),
    Value<int?> pairedAt = const Value.absent(),
    Value<int?> lastSyncAt = const Value.absent(),
    int? updatedAt,
    bool? deleted,
  }) => DeviceRow(
    id: id ?? this.id,
    name: name ?? this.name,
    platform: platform ?? this.platform,
    isThisDevice: isThisDevice ?? this.isThisDevice,
    publicKey: publicKey.present ? publicKey.value : this.publicKey,
    pairedAt: pairedAt.present ? pairedAt.value : this.pairedAt,
    lastSyncAt: lastSyncAt.present ? lastSyncAt.value : this.lastSyncAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
  );
  DeviceRow copyWithCompanion(DevicesCompanion data) {
    return DeviceRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      platform: data.platform.present ? data.platform.value : this.platform,
      isThisDevice: data.isThisDevice.present
          ? data.isThisDevice.value
          : this.isThisDevice,
      publicKey: data.publicKey.present ? data.publicKey.value : this.publicKey,
      pairedAt: data.pairedAt.present ? data.pairedAt.value : this.pairedAt,
      lastSyncAt: data.lastSyncAt.present
          ? data.lastSyncAt.value
          : this.lastSyncAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DeviceRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('platform: $platform, ')
          ..write('isThisDevice: $isThisDevice, ')
          ..write('publicKey: $publicKey, ')
          ..write('pairedAt: $pairedAt, ')
          ..write('lastSyncAt: $lastSyncAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deleted: $deleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    platform,
    isThisDevice,
    publicKey,
    pairedAt,
    lastSyncAt,
    updatedAt,
    deleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DeviceRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.platform == this.platform &&
          other.isThisDevice == this.isThisDevice &&
          other.publicKey == this.publicKey &&
          other.pairedAt == this.pairedAt &&
          other.lastSyncAt == this.lastSyncAt &&
          other.updatedAt == this.updatedAt &&
          other.deleted == this.deleted);
}

class DevicesCompanion extends UpdateCompanion<DeviceRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> platform;
  final Value<bool> isThisDevice;
  final Value<String?> publicKey;
  final Value<int?> pairedAt;
  final Value<int?> lastSyncAt;
  final Value<int> updatedAt;
  final Value<bool> deleted;
  final Value<int> rowid;
  const DevicesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.platform = const Value.absent(),
    this.isThisDevice = const Value.absent(),
    this.publicKey = const Value.absent(),
    this.pairedAt = const Value.absent(),
    this.lastSyncAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DevicesCompanion.insert({
    required String id,
    this.name = const Value.absent(),
    this.platform = const Value.absent(),
    this.isThisDevice = const Value.absent(),
    this.publicKey = const Value.absent(),
    this.pairedAt = const Value.absent(),
    this.lastSyncAt = const Value.absent(),
    required int updatedAt,
    this.deleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       updatedAt = Value(updatedAt);
  static Insertable<DeviceRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? platform,
    Expression<bool>? isThisDevice,
    Expression<String>? publicKey,
    Expression<int>? pairedAt,
    Expression<int>? lastSyncAt,
    Expression<int>? updatedAt,
    Expression<bool>? deleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (platform != null) 'platform': platform,
      if (isThisDevice != null) 'is_this_device': isThisDevice,
      if (publicKey != null) 'public_key': publicKey,
      if (pairedAt != null) 'paired_at': pairedAt,
      if (lastSyncAt != null) 'last_sync_at': lastSyncAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deleted != null) 'deleted': deleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DevicesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? platform,
    Value<bool>? isThisDevice,
    Value<String?>? publicKey,
    Value<int?>? pairedAt,
    Value<int?>? lastSyncAt,
    Value<int>? updatedAt,
    Value<bool>? deleted,
    Value<int>? rowid,
  }) {
    return DevicesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      platform: platform ?? this.platform,
      isThisDevice: isThisDevice ?? this.isThisDevice,
      publicKey: publicKey ?? this.publicKey,
      pairedAt: pairedAt ?? this.pairedAt,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deleted: deleted ?? this.deleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (platform.present) {
      map['platform'] = Variable<String>(platform.value);
    }
    if (isThisDevice.present) {
      map['is_this_device'] = Variable<bool>(isThisDevice.value);
    }
    if (publicKey.present) {
      map['public_key'] = Variable<String>(publicKey.value);
    }
    if (pairedAt.present) {
      map['paired_at'] = Variable<int>(pairedAt.value);
    }
    if (lastSyncAt.present) {
      map['last_sync_at'] = Variable<int>(lastSyncAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DevicesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('platform: $platform, ')
          ..write('isThisDevice: $isThisDevice, ')
          ..write('publicKey: $publicKey, ')
          ..write('pairedAt: $pairedAt, ')
          ..write('lastSyncAt: $lastSyncAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deleted: $deleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSettingsTable extends LocalSettings
    with TableInfo<$LocalSettingsTable, SettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<SettingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  SettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SettingRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $LocalSettingsTable createAlias(String alias) {
    return $LocalSettingsTable(attachedDatabase, alias);
  }
}

class SettingRow extends DataClass implements Insertable<SettingRow> {
  final String key;
  final String value;
  const SettingRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  LocalSettingsCompanion toCompanion(bool nullToAbsent) {
    return LocalSettingsCompanion(key: Value(key), value: Value(value));
  }

  factory SettingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SettingRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  SettingRow copyWith({String? key, String? value}) =>
      SettingRow(key: key ?? this.key, value: value ?? this.value);
  SettingRow copyWithCompanion(LocalSettingsCompanion data) {
    return SettingRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SettingRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SettingRow &&
          other.key == this.key &&
          other.value == this.value);
}

class LocalSettingsCompanion extends UpdateCompanion<SettingRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const LocalSettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<SettingRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return LocalSettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DoseLogTable extends DoseLog with TableInfo<$DoseLogTable, DoseRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DoseLogTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reminderIdMeta = const VerificationMeta(
    'reminderId',
  );
  @override
  late final GeneratedColumn<String> reminderId = GeneratedColumn<String>(
    'reminder_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<String> at = GeneratedColumn<String>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _unitsMeta = const VerificationMeta('units');
  @override
  late final GeneratedColumn<int> units = GeneratedColumn<int>(
    'units',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originDeviceMeta = const VerificationMeta(
    'originDevice',
  );
  @override
  late final GeneratedColumn<String> originDevice = GeneratedColumn<String>(
    'origin_device',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _prevDueMeta = const VerificationMeta(
    'prevDue',
  );
  @override
  late final GeneratedColumn<String> prevDue = GeneratedColumn<String>(
    'prev_due',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _prevAllDayMeta = const VerificationMeta(
    'prevAllDay',
  );
  @override
  late final GeneratedColumn<bool> prevAllDay = GeneratedColumn<bool>(
    'prev_all_day',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("prev_all_day" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _prevAnchorDueMeta = const VerificationMeta(
    'prevAnchorDue',
  );
  @override
  late final GeneratedColumn<String> prevAnchorDue = GeneratedColumn<String>(
    'prev_anchor_due',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _prevAnchorAllDayMeta = const VerificationMeta(
    'prevAnchorAllDay',
  );
  @override
  late final GeneratedColumn<bool> prevAnchorAllDay = GeneratedColumn<bool>(
    'prev_anchor_all_day',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("prev_anchor_all_day" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _fieldStampsMeta = const VerificationMeta(
    'fieldStamps',
  );
  @override
  late final GeneratedColumn<String> fieldStamps = GeneratedColumn<String>(
    'field_stamps',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    reminderId,
    at,
    kind,
    units,
    updatedAt,
    originDevice,
    deleted,
    prevDue,
    prevAllDay,
    prevAnchorDue,
    prevAnchorAllDay,
    fieldStamps,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'dose_log';
  @override
  VerificationContext validateIntegrity(
    Insertable<DoseRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('reminder_id')) {
      context.handle(
        _reminderIdMeta,
        reminderId.isAcceptableOrUnknown(data['reminder_id']!, _reminderIdMeta),
      );
    } else if (isInserting) {
      context.missing(_reminderIdMeta);
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('units')) {
      context.handle(
        _unitsMeta,
        units.isAcceptableOrUnknown(data['units']!, _unitsMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('origin_device')) {
      context.handle(
        _originDeviceMeta,
        originDevice.isAcceptableOrUnknown(
          data['origin_device']!,
          _originDeviceMeta,
        ),
      );
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    if (data.containsKey('prev_due')) {
      context.handle(
        _prevDueMeta,
        prevDue.isAcceptableOrUnknown(data['prev_due']!, _prevDueMeta),
      );
    }
    if (data.containsKey('prev_all_day')) {
      context.handle(
        _prevAllDayMeta,
        prevAllDay.isAcceptableOrUnknown(
          data['prev_all_day']!,
          _prevAllDayMeta,
        ),
      );
    }
    if (data.containsKey('prev_anchor_due')) {
      context.handle(
        _prevAnchorDueMeta,
        prevAnchorDue.isAcceptableOrUnknown(
          data['prev_anchor_due']!,
          _prevAnchorDueMeta,
        ),
      );
    }
    if (data.containsKey('prev_anchor_all_day')) {
      context.handle(
        _prevAnchorAllDayMeta,
        prevAnchorAllDay.isAcceptableOrUnknown(
          data['prev_anchor_all_day']!,
          _prevAnchorAllDayMeta,
        ),
      );
    }
    if (data.containsKey('field_stamps')) {
      context.handle(
        _fieldStampsMeta,
        fieldStamps.isAcceptableOrUnknown(
          data['field_stamps']!,
          _fieldStampsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DoseRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DoseRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      reminderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reminder_id'],
      )!,
      at: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}at'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      units: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}units'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      originDevice: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}origin_device'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
      prevDue: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}prev_due'],
      ),
      prevAllDay: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}prev_all_day'],
      )!,
      prevAnchorDue: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}prev_anchor_due'],
      ),
      prevAnchorAllDay: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}prev_anchor_all_day'],
      )!,
      fieldStamps: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}field_stamps'],
      )!,
    );
  }

  @override
  $DoseLogTable createAlias(String alias) {
    return $DoseLogTable(attachedDatabase, alias);
  }
}

class DoseRow extends DataClass implements Insertable<DoseRow> {
  final String id;

  /// Sin clave foránea: al sincronizar puede llegar antes que la medicina.
  final String reminderId;

  /// Hora programada de la toma (o cuándo se cargó el stock), hora de pared.
  final String at;

  /// Nombre de `DoseKind`.
  final String kind;
  final int units;
  final int updatedAt;
  final String originDevice;
  final bool deleted;
  final String? prevDue;
  final bool prevAllDay;
  final String? prevAnchorDue;
  final bool prevAnchorAllDay;
  final String fieldStamps;
  const DoseRow({
    required this.id,
    required this.reminderId,
    required this.at,
    required this.kind,
    required this.units,
    required this.updatedAt,
    required this.originDevice,
    required this.deleted,
    this.prevDue,
    required this.prevAllDay,
    this.prevAnchorDue,
    required this.prevAnchorAllDay,
    required this.fieldStamps,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['reminder_id'] = Variable<String>(reminderId);
    map['at'] = Variable<String>(at);
    map['kind'] = Variable<String>(kind);
    map['units'] = Variable<int>(units);
    map['updated_at'] = Variable<int>(updatedAt);
    map['origin_device'] = Variable<String>(originDevice);
    map['deleted'] = Variable<bool>(deleted);
    if (!nullToAbsent || prevDue != null) {
      map['prev_due'] = Variable<String>(prevDue);
    }
    map['prev_all_day'] = Variable<bool>(prevAllDay);
    if (!nullToAbsent || prevAnchorDue != null) {
      map['prev_anchor_due'] = Variable<String>(prevAnchorDue);
    }
    map['prev_anchor_all_day'] = Variable<bool>(prevAnchorAllDay);
    map['field_stamps'] = Variable<String>(fieldStamps);
    return map;
  }

  DoseLogCompanion toCompanion(bool nullToAbsent) {
    return DoseLogCompanion(
      id: Value(id),
      reminderId: Value(reminderId),
      at: Value(at),
      kind: Value(kind),
      units: Value(units),
      updatedAt: Value(updatedAt),
      originDevice: Value(originDevice),
      deleted: Value(deleted),
      prevDue: prevDue == null && nullToAbsent
          ? const Value.absent()
          : Value(prevDue),
      prevAllDay: Value(prevAllDay),
      prevAnchorDue: prevAnchorDue == null && nullToAbsent
          ? const Value.absent()
          : Value(prevAnchorDue),
      prevAnchorAllDay: Value(prevAnchorAllDay),
      fieldStamps: Value(fieldStamps),
    );
  }

  factory DoseRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DoseRow(
      id: serializer.fromJson<String>(json['id']),
      reminderId: serializer.fromJson<String>(json['reminderId']),
      at: serializer.fromJson<String>(json['at']),
      kind: serializer.fromJson<String>(json['kind']),
      units: serializer.fromJson<int>(json['units']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      originDevice: serializer.fromJson<String>(json['originDevice']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      prevDue: serializer.fromJson<String?>(json['prevDue']),
      prevAllDay: serializer.fromJson<bool>(json['prevAllDay']),
      prevAnchorDue: serializer.fromJson<String?>(json['prevAnchorDue']),
      prevAnchorAllDay: serializer.fromJson<bool>(json['prevAnchorAllDay']),
      fieldStamps: serializer.fromJson<String>(json['fieldStamps']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'reminderId': serializer.toJson<String>(reminderId),
      'at': serializer.toJson<String>(at),
      'kind': serializer.toJson<String>(kind),
      'units': serializer.toJson<int>(units),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'originDevice': serializer.toJson<String>(originDevice),
      'deleted': serializer.toJson<bool>(deleted),
      'prevDue': serializer.toJson<String?>(prevDue),
      'prevAllDay': serializer.toJson<bool>(prevAllDay),
      'prevAnchorDue': serializer.toJson<String?>(prevAnchorDue),
      'prevAnchorAllDay': serializer.toJson<bool>(prevAnchorAllDay),
      'fieldStamps': serializer.toJson<String>(fieldStamps),
    };
  }

  DoseRow copyWith({
    String? id,
    String? reminderId,
    String? at,
    String? kind,
    int? units,
    int? updatedAt,
    String? originDevice,
    bool? deleted,
    Value<String?> prevDue = const Value.absent(),
    bool? prevAllDay,
    Value<String?> prevAnchorDue = const Value.absent(),
    bool? prevAnchorAllDay,
    String? fieldStamps,
  }) => DoseRow(
    id: id ?? this.id,
    reminderId: reminderId ?? this.reminderId,
    at: at ?? this.at,
    kind: kind ?? this.kind,
    units: units ?? this.units,
    updatedAt: updatedAt ?? this.updatedAt,
    originDevice: originDevice ?? this.originDevice,
    deleted: deleted ?? this.deleted,
    prevDue: prevDue.present ? prevDue.value : this.prevDue,
    prevAllDay: prevAllDay ?? this.prevAllDay,
    prevAnchorDue: prevAnchorDue.present
        ? prevAnchorDue.value
        : this.prevAnchorDue,
    prevAnchorAllDay: prevAnchorAllDay ?? this.prevAnchorAllDay,
    fieldStamps: fieldStamps ?? this.fieldStamps,
  );
  DoseRow copyWithCompanion(DoseLogCompanion data) {
    return DoseRow(
      id: data.id.present ? data.id.value : this.id,
      reminderId: data.reminderId.present
          ? data.reminderId.value
          : this.reminderId,
      at: data.at.present ? data.at.value : this.at,
      kind: data.kind.present ? data.kind.value : this.kind,
      units: data.units.present ? data.units.value : this.units,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      originDevice: data.originDevice.present
          ? data.originDevice.value
          : this.originDevice,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      prevDue: data.prevDue.present ? data.prevDue.value : this.prevDue,
      prevAllDay: data.prevAllDay.present
          ? data.prevAllDay.value
          : this.prevAllDay,
      prevAnchorDue: data.prevAnchorDue.present
          ? data.prevAnchorDue.value
          : this.prevAnchorDue,
      prevAnchorAllDay: data.prevAnchorAllDay.present
          ? data.prevAnchorAllDay.value
          : this.prevAnchorAllDay,
      fieldStamps: data.fieldStamps.present
          ? data.fieldStamps.value
          : this.fieldStamps,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DoseRow(')
          ..write('id: $id, ')
          ..write('reminderId: $reminderId, ')
          ..write('at: $at, ')
          ..write('kind: $kind, ')
          ..write('units: $units, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('originDevice: $originDevice, ')
          ..write('deleted: $deleted, ')
          ..write('prevDue: $prevDue, ')
          ..write('prevAllDay: $prevAllDay, ')
          ..write('prevAnchorDue: $prevAnchorDue, ')
          ..write('prevAnchorAllDay: $prevAnchorAllDay, ')
          ..write('fieldStamps: $fieldStamps')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    reminderId,
    at,
    kind,
    units,
    updatedAt,
    originDevice,
    deleted,
    prevDue,
    prevAllDay,
    prevAnchorDue,
    prevAnchorAllDay,
    fieldStamps,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DoseRow &&
          other.id == this.id &&
          other.reminderId == this.reminderId &&
          other.at == this.at &&
          other.kind == this.kind &&
          other.units == this.units &&
          other.updatedAt == this.updatedAt &&
          other.originDevice == this.originDevice &&
          other.deleted == this.deleted &&
          other.prevDue == this.prevDue &&
          other.prevAllDay == this.prevAllDay &&
          other.prevAnchorDue == this.prevAnchorDue &&
          other.prevAnchorAllDay == this.prevAnchorAllDay &&
          other.fieldStamps == this.fieldStamps);
}

class DoseLogCompanion extends UpdateCompanion<DoseRow> {
  final Value<String> id;
  final Value<String> reminderId;
  final Value<String> at;
  final Value<String> kind;
  final Value<int> units;
  final Value<int> updatedAt;
  final Value<String> originDevice;
  final Value<bool> deleted;
  final Value<String?> prevDue;
  final Value<bool> prevAllDay;
  final Value<String?> prevAnchorDue;
  final Value<bool> prevAnchorAllDay;
  final Value<String> fieldStamps;
  final Value<int> rowid;
  const DoseLogCompanion({
    this.id = const Value.absent(),
    this.reminderId = const Value.absent(),
    this.at = const Value.absent(),
    this.kind = const Value.absent(),
    this.units = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.originDevice = const Value.absent(),
    this.deleted = const Value.absent(),
    this.prevDue = const Value.absent(),
    this.prevAllDay = const Value.absent(),
    this.prevAnchorDue = const Value.absent(),
    this.prevAnchorAllDay = const Value.absent(),
    this.fieldStamps = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DoseLogCompanion.insert({
    required String id,
    required String reminderId,
    required String at,
    required String kind,
    this.units = const Value.absent(),
    required int updatedAt,
    this.originDevice = const Value.absent(),
    this.deleted = const Value.absent(),
    this.prevDue = const Value.absent(),
    this.prevAllDay = const Value.absent(),
    this.prevAnchorDue = const Value.absent(),
    this.prevAnchorAllDay = const Value.absent(),
    this.fieldStamps = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       reminderId = Value(reminderId),
       at = Value(at),
       kind = Value(kind),
       updatedAt = Value(updatedAt);
  static Insertable<DoseRow> custom({
    Expression<String>? id,
    Expression<String>? reminderId,
    Expression<String>? at,
    Expression<String>? kind,
    Expression<int>? units,
    Expression<int>? updatedAt,
    Expression<String>? originDevice,
    Expression<bool>? deleted,
    Expression<String>? prevDue,
    Expression<bool>? prevAllDay,
    Expression<String>? prevAnchorDue,
    Expression<bool>? prevAnchorAllDay,
    Expression<String>? fieldStamps,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (reminderId != null) 'reminder_id': reminderId,
      if (at != null) 'at': at,
      if (kind != null) 'kind': kind,
      if (units != null) 'units': units,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (originDevice != null) 'origin_device': originDevice,
      if (deleted != null) 'deleted': deleted,
      if (prevDue != null) 'prev_due': prevDue,
      if (prevAllDay != null) 'prev_all_day': prevAllDay,
      if (prevAnchorDue != null) 'prev_anchor_due': prevAnchorDue,
      if (prevAnchorAllDay != null) 'prev_anchor_all_day': prevAnchorAllDay,
      if (fieldStamps != null) 'field_stamps': fieldStamps,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DoseLogCompanion copyWith({
    Value<String>? id,
    Value<String>? reminderId,
    Value<String>? at,
    Value<String>? kind,
    Value<int>? units,
    Value<int>? updatedAt,
    Value<String>? originDevice,
    Value<bool>? deleted,
    Value<String?>? prevDue,
    Value<bool>? prevAllDay,
    Value<String?>? prevAnchorDue,
    Value<bool>? prevAnchorAllDay,
    Value<String>? fieldStamps,
    Value<int>? rowid,
  }) {
    return DoseLogCompanion(
      id: id ?? this.id,
      reminderId: reminderId ?? this.reminderId,
      at: at ?? this.at,
      kind: kind ?? this.kind,
      units: units ?? this.units,
      updatedAt: updatedAt ?? this.updatedAt,
      originDevice: originDevice ?? this.originDevice,
      deleted: deleted ?? this.deleted,
      prevDue: prevDue ?? this.prevDue,
      prevAllDay: prevAllDay ?? this.prevAllDay,
      prevAnchorDue: prevAnchorDue ?? this.prevAnchorDue,
      prevAnchorAllDay: prevAnchorAllDay ?? this.prevAnchorAllDay,
      fieldStamps: fieldStamps ?? this.fieldStamps,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (reminderId.present) {
      map['reminder_id'] = Variable<String>(reminderId.value);
    }
    if (at.present) {
      map['at'] = Variable<String>(at.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (units.present) {
      map['units'] = Variable<int>(units.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (originDevice.present) {
      map['origin_device'] = Variable<String>(originDevice.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (prevDue.present) {
      map['prev_due'] = Variable<String>(prevDue.value);
    }
    if (prevAllDay.present) {
      map['prev_all_day'] = Variable<bool>(prevAllDay.value);
    }
    if (prevAnchorDue.present) {
      map['prev_anchor_due'] = Variable<String>(prevAnchorDue.value);
    }
    if (prevAnchorAllDay.present) {
      map['prev_anchor_all_day'] = Variable<bool>(prevAnchorAllDay.value);
    }
    if (fieldStamps.present) {
      map['field_stamps'] = Variable<String>(fieldStamps.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DoseLogCompanion(')
          ..write('id: $id, ')
          ..write('reminderId: $reminderId, ')
          ..write('at: $at, ')
          ..write('kind: $kind, ')
          ..write('units: $units, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('originDevice: $originDevice, ')
          ..write('deleted: $deleted, ')
          ..write('prevDue: $prevDue, ')
          ..write('prevAllDay: $prevAllDay, ')
          ..write('prevAnchorDue: $prevAnchorDue, ')
          ..write('prevAnchorAllDay: $prevAnchorAllDay, ')
          ..write('fieldStamps: $fieldStamps, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AttachmentsTable extends Attachments
    with TableInfo<$AttachmentsTable, AttachmentRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AttachmentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reminderIdMeta = const VerificationMeta(
    'reminderId',
  );
  @override
  late final GeneratedColumn<String> reminderId = GeneratedColumn<String>(
    'reminder_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mimeMeta = const VerificationMeta('mime');
  @override
  late final GeneratedColumn<String> mime = GeneratedColumn<String>(
    'mime',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _dataMeta = const VerificationMeta('data');
  @override
  late final GeneratedColumn<Uint8List> data = GeneratedColumn<Uint8List>(
    'data',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originDeviceMeta = const VerificationMeta(
    'originDevice',
  );
  @override
  late final GeneratedColumn<String> originDevice = GeneratedColumn<String>(
    'origin_device',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _fieldStampsMeta = const VerificationMeta(
    'fieldStamps',
  );
  @override
  late final GeneratedColumn<String> fieldStamps = GeneratedColumn<String>(
    'field_stamps',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    reminderId,
    mime,
    data,
    createdAt,
    updatedAt,
    originDevice,
    deleted,
    fieldStamps,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'attachments';
  @override
  VerificationContext validateIntegrity(
    Insertable<AttachmentRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('reminder_id')) {
      context.handle(
        _reminderIdMeta,
        reminderId.isAcceptableOrUnknown(data['reminder_id']!, _reminderIdMeta),
      );
    } else if (isInserting) {
      context.missing(_reminderIdMeta);
    }
    if (data.containsKey('mime')) {
      context.handle(
        _mimeMeta,
        mime.isAcceptableOrUnknown(data['mime']!, _mimeMeta),
      );
    }
    if (data.containsKey('data')) {
      context.handle(
        _dataMeta,
        this.data.isAcceptableOrUnknown(data['data']!, _dataMeta),
      );
    } else if (isInserting) {
      context.missing(_dataMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('origin_device')) {
      context.handle(
        _originDeviceMeta,
        originDevice.isAcceptableOrUnknown(
          data['origin_device']!,
          _originDeviceMeta,
        ),
      );
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    if (data.containsKey('field_stamps')) {
      context.handle(
        _fieldStampsMeta,
        fieldStamps.isAcceptableOrUnknown(
          data['field_stamps']!,
          _fieldStampsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AttachmentRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AttachmentRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      reminderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reminder_id'],
      )!,
      mime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime'],
      )!,
      data: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}data'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      originDevice: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}origin_device'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
      fieldStamps: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}field_stamps'],
      )!,
    );
  }

  @override
  $AttachmentsTable createAlias(String alias) {
    return $AttachmentsTable(attachedDatabase, alias);
  }
}

class AttachmentRow extends DataClass implements Insertable<AttachmentRow> {
  final String id;
  final String reminderId;
  final String mime;

  /// Contenido de la imagen; vacío en una lápida.
  final Uint8List data;

  /// Milisegundos UTC.
  final int createdAt;
  final int updatedAt;
  final String originDevice;
  final bool deleted;
  final String fieldStamps;
  const AttachmentRow({
    required this.id,
    required this.reminderId,
    required this.mime,
    required this.data,
    required this.createdAt,
    required this.updatedAt,
    required this.originDevice,
    required this.deleted,
    required this.fieldStamps,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['reminder_id'] = Variable<String>(reminderId);
    map['mime'] = Variable<String>(mime);
    map['data'] = Variable<Uint8List>(data);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['origin_device'] = Variable<String>(originDevice);
    map['deleted'] = Variable<bool>(deleted);
    map['field_stamps'] = Variable<String>(fieldStamps);
    return map;
  }

  AttachmentsCompanion toCompanion(bool nullToAbsent) {
    return AttachmentsCompanion(
      id: Value(id),
      reminderId: Value(reminderId),
      mime: Value(mime),
      data: Value(data),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      originDevice: Value(originDevice),
      deleted: Value(deleted),
      fieldStamps: Value(fieldStamps),
    );
  }

  factory AttachmentRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AttachmentRow(
      id: serializer.fromJson<String>(json['id']),
      reminderId: serializer.fromJson<String>(json['reminderId']),
      mime: serializer.fromJson<String>(json['mime']),
      data: serializer.fromJson<Uint8List>(json['data']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      originDevice: serializer.fromJson<String>(json['originDevice']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      fieldStamps: serializer.fromJson<String>(json['fieldStamps']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'reminderId': serializer.toJson<String>(reminderId),
      'mime': serializer.toJson<String>(mime),
      'data': serializer.toJson<Uint8List>(data),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'originDevice': serializer.toJson<String>(originDevice),
      'deleted': serializer.toJson<bool>(deleted),
      'fieldStamps': serializer.toJson<String>(fieldStamps),
    };
  }

  AttachmentRow copyWith({
    String? id,
    String? reminderId,
    String? mime,
    Uint8List? data,
    int? createdAt,
    int? updatedAt,
    String? originDevice,
    bool? deleted,
    String? fieldStamps,
  }) => AttachmentRow(
    id: id ?? this.id,
    reminderId: reminderId ?? this.reminderId,
    mime: mime ?? this.mime,
    data: data ?? this.data,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    originDevice: originDevice ?? this.originDevice,
    deleted: deleted ?? this.deleted,
    fieldStamps: fieldStamps ?? this.fieldStamps,
  );
  AttachmentRow copyWithCompanion(AttachmentsCompanion data) {
    return AttachmentRow(
      id: data.id.present ? data.id.value : this.id,
      reminderId: data.reminderId.present
          ? data.reminderId.value
          : this.reminderId,
      mime: data.mime.present ? data.mime.value : this.mime,
      data: data.data.present ? data.data.value : this.data,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      originDevice: data.originDevice.present
          ? data.originDevice.value
          : this.originDevice,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      fieldStamps: data.fieldStamps.present
          ? data.fieldStamps.value
          : this.fieldStamps,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AttachmentRow(')
          ..write('id: $id, ')
          ..write('reminderId: $reminderId, ')
          ..write('mime: $mime, ')
          ..write('data: $data, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('originDevice: $originDevice, ')
          ..write('deleted: $deleted, ')
          ..write('fieldStamps: $fieldStamps')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    reminderId,
    mime,
    $driftBlobEquality.hash(data),
    createdAt,
    updatedAt,
    originDevice,
    deleted,
    fieldStamps,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AttachmentRow &&
          other.id == this.id &&
          other.reminderId == this.reminderId &&
          other.mime == this.mime &&
          $driftBlobEquality.equals(other.data, this.data) &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.originDevice == this.originDevice &&
          other.deleted == this.deleted &&
          other.fieldStamps == this.fieldStamps);
}

class AttachmentsCompanion extends UpdateCompanion<AttachmentRow> {
  final Value<String> id;
  final Value<String> reminderId;
  final Value<String> mime;
  final Value<Uint8List> data;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<String> originDevice;
  final Value<bool> deleted;
  final Value<String> fieldStamps;
  final Value<int> rowid;
  const AttachmentsCompanion({
    this.id = const Value.absent(),
    this.reminderId = const Value.absent(),
    this.mime = const Value.absent(),
    this.data = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.originDevice = const Value.absent(),
    this.deleted = const Value.absent(),
    this.fieldStamps = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AttachmentsCompanion.insert({
    required String id,
    required String reminderId,
    this.mime = const Value.absent(),
    required Uint8List data,
    required int createdAt,
    required int updatedAt,
    this.originDevice = const Value.absent(),
    this.deleted = const Value.absent(),
    this.fieldStamps = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       reminderId = Value(reminderId),
       data = Value(data),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<AttachmentRow> custom({
    Expression<String>? id,
    Expression<String>? reminderId,
    Expression<String>? mime,
    Expression<Uint8List>? data,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<String>? originDevice,
    Expression<bool>? deleted,
    Expression<String>? fieldStamps,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (reminderId != null) 'reminder_id': reminderId,
      if (mime != null) 'mime': mime,
      if (data != null) 'data': data,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (originDevice != null) 'origin_device': originDevice,
      if (deleted != null) 'deleted': deleted,
      if (fieldStamps != null) 'field_stamps': fieldStamps,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AttachmentsCompanion copyWith({
    Value<String>? id,
    Value<String>? reminderId,
    Value<String>? mime,
    Value<Uint8List>? data,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<String>? originDevice,
    Value<bool>? deleted,
    Value<String>? fieldStamps,
    Value<int>? rowid,
  }) {
    return AttachmentsCompanion(
      id: id ?? this.id,
      reminderId: reminderId ?? this.reminderId,
      mime: mime ?? this.mime,
      data: data ?? this.data,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      originDevice: originDevice ?? this.originDevice,
      deleted: deleted ?? this.deleted,
      fieldStamps: fieldStamps ?? this.fieldStamps,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (reminderId.present) {
      map['reminder_id'] = Variable<String>(reminderId.value);
    }
    if (mime.present) {
      map['mime'] = Variable<String>(mime.value);
    }
    if (data.present) {
      map['data'] = Variable<Uint8List>(data.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (originDevice.present) {
      map['origin_device'] = Variable<String>(originDevice.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (fieldStamps.present) {
      map['field_stamps'] = Variable<String>(fieldStamps.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AttachmentsCompanion(')
          ..write('id: $id, ')
          ..write('reminderId: $reminderId, ')
          ..write('mime: $mime, ')
          ..write('data: $data, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('originDevice: $originDevice, ')
          ..write('deleted: $deleted, ')
          ..write('fieldStamps: $fieldStamps, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$RemiDatabase extends GeneratedDatabase {
  _$RemiDatabase(QueryExecutor e) : super(e);
  $RemiDatabaseManager get managers => $RemiDatabaseManager(this);
  late final $RemindersTable reminders = $RemindersTable(this);
  late final $PeopleTable people = $PeopleTable(this);
  late final $PaymentsTable payments = $PaymentsTable(this);
  late final $DevicesTable devices = $DevicesTable(this);
  late final $LocalSettingsTable localSettings = $LocalSettingsTable(this);
  late final $DoseLogTable doseLog = $DoseLogTable(this);
  late final $AttachmentsTable attachments = $AttachmentsTable(this);
  late final Index remindersDue = Index(
    'reminders_due',
    'CREATE INDEX reminders_due ON reminders (due)',
  );
  late final Index remindersSpawnedFrom = Index(
    'reminders_spawned_from',
    'CREATE INDEX reminders_spawned_from ON reminders (spawned_from)',
  );
  late final Index paymentsReminder = Index(
    'payments_reminder',
    'CREATE INDEX payments_reminder ON payments (reminder_id)',
  );
  late final Index doseLogReminder = Index(
    'dose_log_reminder',
    'CREATE INDEX dose_log_reminder ON dose_log (reminder_id)',
  );
  late final Index attachmentsReminder = Index(
    'attachments_reminder',
    'CREATE INDEX attachments_reminder ON attachments (reminder_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    reminders,
    people,
    payments,
    devices,
    localSettings,
    doseLog,
    attachments,
    remindersDue,
    remindersSpawnedFrom,
    paymentsReminder,
    doseLogReminder,
    attachmentsReminder,
  ];
}

typedef $$RemindersTableCreateCompanionBuilder = RemindersCompanion Function({
  required String id,
  required String type,
  required String title,
  Value<String> notes,
  Value<String> listName,
  required String due,
  Value<String> timeZone,
  Value<bool> allDay,
  Value<String> repeatFreq,
  Value<int> repeatInterval,
  Value<String> repeatWeekdays,
  Value<int?> repeatDayOfMonth,
  Value<String?> repeatUntil,
  Value<String?> alertOffsets,
  Value<String> status,
  Value<String?> personId,
  Value<int?> amountCents,
  Value<String> currency,
  required int updatedAt,
  Value<String> originDevice,
  Value<bool> deleted,
  Value<String?> spawnedFrom,
  Value<String?> anchorDue,
  Value<bool> anchorAllDay,
  Value<String> fieldStamps,
  Value<String> doseTimes,
  Value<int> doseUnits,
  Value<int> stockWarnDays,
  Value<String?> lentOn,
  Value<int> rowid,
});
typedef $$RemindersTableUpdateCompanionBuilder = RemindersCompanion Function({
  Value<String> id,
  Value<String> type,
  Value<String> title,
  Value<String> notes,
  Value<String> listName,
  Value<String> due,
  Value<String> timeZone,
  Value<bool> allDay,
  Value<String> repeatFreq,
  Value<int> repeatInterval,
  Value<String> repeatWeekdays,
  Value<int?> repeatDayOfMonth,
  Value<String?> repeatUntil,
  Value<String?> alertOffsets,
  Value<String> status,
  Value<String?> personId,
  Value<int?> amountCents,
  Value<String> currency,
  Value<int> updatedAt,
  Value<String> originDevice,
  Value<bool> deleted,
  Value<String?> spawnedFrom,
  Value<String?> anchorDue,
  Value<bool> anchorAllDay,
  Value<String> fieldStamps,
  Value<String> doseTimes,
  Value<int> doseUnits,
  Value<int> stockWarnDays,
  Value<String?> lentOn,
  Value<int> rowid,
});

class $$RemindersTableFilterComposer
    extends Composer<_$RemiDatabase, $RemindersTable> {
  $$RemindersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get listName => $composableBuilder(
    column: $table.listName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get due => $composableBuilder(
    column: $table.due,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timeZone => $composableBuilder(
    column: $table.timeZone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allDay => $composableBuilder(
    column: $table.allDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get repeatFreq => $composableBuilder(
    column: $table.repeatFreq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get repeatInterval => $composableBuilder(
    column: $table.repeatInterval,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get repeatWeekdays => $composableBuilder(
    column: $table.repeatWeekdays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get repeatDayOfMonth => $composableBuilder(
    column: $table.repeatDayOfMonth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get repeatUntil => $composableBuilder(
    column: $table.repeatUntil,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get alertOffsets => $composableBuilder(
    column: $table.alertOffsets,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get personId => $composableBuilder(
    column: $table.personId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountCents => $composableBuilder(
    column: $table.amountCents,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get spawnedFrom => $composableBuilder(
    column: $table.spawnedFrom,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get anchorDue => $composableBuilder(
    column: $table.anchorDue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get anchorAllDay => $composableBuilder(
    column: $table.anchorAllDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get doseTimes => $composableBuilder(
    column: $table.doseTimes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get doseUnits => $composableBuilder(
    column: $table.doseUnits,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stockWarnDays => $composableBuilder(
    column: $table.stockWarnDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lentOn => $composableBuilder(
    column: $table.lentOn,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RemindersTableOrderingComposer
    extends Composer<_$RemiDatabase, $RemindersTable> {
  $$RemindersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get listName => $composableBuilder(
    column: $table.listName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get due => $composableBuilder(
    column: $table.due,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timeZone => $composableBuilder(
    column: $table.timeZone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allDay => $composableBuilder(
    column: $table.allDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get repeatFreq => $composableBuilder(
    column: $table.repeatFreq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get repeatInterval => $composableBuilder(
    column: $table.repeatInterval,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get repeatWeekdays => $composableBuilder(
    column: $table.repeatWeekdays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get repeatDayOfMonth => $composableBuilder(
    column: $table.repeatDayOfMonth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get repeatUntil => $composableBuilder(
    column: $table.repeatUntil,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get alertOffsets => $composableBuilder(
    column: $table.alertOffsets,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get personId => $composableBuilder(
    column: $table.personId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountCents => $composableBuilder(
    column: $table.amountCents,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get spawnedFrom => $composableBuilder(
    column: $table.spawnedFrom,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get anchorDue => $composableBuilder(
    column: $table.anchorDue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get anchorAllDay => $composableBuilder(
    column: $table.anchorAllDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get doseTimes => $composableBuilder(
    column: $table.doseTimes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get doseUnits => $composableBuilder(
    column: $table.doseUnits,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stockWarnDays => $composableBuilder(
    column: $table.stockWarnDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lentOn => $composableBuilder(
    column: $table.lentOn,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RemindersTableAnnotationComposer
    extends Composer<_$RemiDatabase, $RemindersTable> {
  $$RemindersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<String> get listName =>
      $composableBuilder(column: $table.listName, builder: (column) => column);

  GeneratedColumn<String> get due =>
      $composableBuilder(column: $table.due, builder: (column) => column);

  GeneratedColumn<String> get timeZone =>
      $composableBuilder(column: $table.timeZone, builder: (column) => column);

  GeneratedColumn<bool> get allDay =>
      $composableBuilder(column: $table.allDay, builder: (column) => column);

  GeneratedColumn<String> get repeatFreq => $composableBuilder(
    column: $table.repeatFreq,
    builder: (column) => column,
  );

  GeneratedColumn<int> get repeatInterval => $composableBuilder(
    column: $table.repeatInterval,
    builder: (column) => column,
  );

  GeneratedColumn<String> get repeatWeekdays => $composableBuilder(
    column: $table.repeatWeekdays,
    builder: (column) => column,
  );

  GeneratedColumn<int> get repeatDayOfMonth => $composableBuilder(
    column: $table.repeatDayOfMonth,
    builder: (column) => column,
  );

  GeneratedColumn<String> get repeatUntil => $composableBuilder(
    column: $table.repeatUntil,
    builder: (column) => column,
  );

  GeneratedColumn<String> get alertOffsets => $composableBuilder(
    column: $table.alertOffsets,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get personId =>
      $composableBuilder(column: $table.personId, builder: (column) => column);

  GeneratedColumn<int> get amountCents => $composableBuilder(
    column: $table.amountCents,
    builder: (column) => column,
  );

  GeneratedColumn<String> get currency =>
      $composableBuilder(column: $table.currency, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get spawnedFrom => $composableBuilder(
    column: $table.spawnedFrom,
    builder: (column) => column,
  );

  GeneratedColumn<String> get anchorDue =>
      $composableBuilder(column: $table.anchorDue, builder: (column) => column);

  GeneratedColumn<bool> get anchorAllDay => $composableBuilder(
    column: $table.anchorAllDay,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => column,
  );

  GeneratedColumn<String> get doseTimes =>
      $composableBuilder(column: $table.doseTimes, builder: (column) => column);

  GeneratedColumn<int> get doseUnits =>
      $composableBuilder(column: $table.doseUnits, builder: (column) => column);

  GeneratedColumn<int> get stockWarnDays => $composableBuilder(
    column: $table.stockWarnDays,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lentOn =>
      $composableBuilder(column: $table.lentOn, builder: (column) => column);
}

class $$RemindersTableTableManager
    extends
        RootTableManager<
          _$RemiDatabase,
          $RemindersTable,
          ReminderRow,
          $$RemindersTableFilterComposer,
          $$RemindersTableOrderingComposer,
          $$RemindersTableAnnotationComposer,
          $$RemindersTableCreateCompanionBuilder,
          $$RemindersTableUpdateCompanionBuilder,
          (
            ReminderRow,
            BaseReferences<_$RemiDatabase, $RemindersTable, ReminderRow>,
          ),
          ReminderRow,
          PrefetchHooks Function()
        > {
  $$RemindersTableTableManager(_$RemiDatabase db, $RemindersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RemindersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RemindersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RemindersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> notes = const Value.absent(),
                Value<String> listName = const Value.absent(),
                Value<String> due = const Value.absent(),
                Value<String> timeZone = const Value.absent(),
                Value<bool> allDay = const Value.absent(),
                Value<String> repeatFreq = const Value.absent(),
                Value<int> repeatInterval = const Value.absent(),
                Value<String> repeatWeekdays = const Value.absent(),
                Value<int?> repeatDayOfMonth = const Value.absent(),
                Value<String?> repeatUntil = const Value.absent(),
                Value<String?> alertOffsets = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> personId = const Value.absent(),
                Value<int?> amountCents = const Value.absent(),
                Value<String> currency = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<String> originDevice = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> spawnedFrom = const Value.absent(),
                Value<String?> anchorDue = const Value.absent(),
                Value<bool> anchorAllDay = const Value.absent(),
                Value<String> fieldStamps = const Value.absent(),
                Value<String> doseTimes = const Value.absent(),
                Value<int> doseUnits = const Value.absent(),
                Value<int> stockWarnDays = const Value.absent(),
                Value<String?> lentOn = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RemindersCompanion(
                id: id,
                type: type,
                title: title,
                notes: notes,
                listName: listName,
                due: due,
                timeZone: timeZone,
                allDay: allDay,
                repeatFreq: repeatFreq,
                repeatInterval: repeatInterval,
                repeatWeekdays: repeatWeekdays,
                repeatDayOfMonth: repeatDayOfMonth,
                repeatUntil: repeatUntil,
                alertOffsets: alertOffsets,
                status: status,
                personId: personId,
                amountCents: amountCents,
                currency: currency,
                updatedAt: updatedAt,
                originDevice: originDevice,
                deleted: deleted,
                spawnedFrom: spawnedFrom,
                anchorDue: anchorDue,
                anchorAllDay: anchorAllDay,
                fieldStamps: fieldStamps,
                doseTimes: doseTimes,
                doseUnits: doseUnits,
                stockWarnDays: stockWarnDays,
                lentOn: lentOn,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String type,
                required String title,
                Value<String> notes = const Value.absent(),
                Value<String> listName = const Value.absent(),
                required String due,
                Value<String> timeZone = const Value.absent(),
                Value<bool> allDay = const Value.absent(),
                Value<String> repeatFreq = const Value.absent(),
                Value<int> repeatInterval = const Value.absent(),
                Value<String> repeatWeekdays = const Value.absent(),
                Value<int?> repeatDayOfMonth = const Value.absent(),
                Value<String?> repeatUntil = const Value.absent(),
                Value<String?> alertOffsets = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> personId = const Value.absent(),
                Value<int?> amountCents = const Value.absent(),
                Value<String> currency = const Value.absent(),
                required int updatedAt,
                Value<String> originDevice = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> spawnedFrom = const Value.absent(),
                Value<String?> anchorDue = const Value.absent(),
                Value<bool> anchorAllDay = const Value.absent(),
                Value<String> fieldStamps = const Value.absent(),
                Value<String> doseTimes = const Value.absent(),
                Value<int> doseUnits = const Value.absent(),
                Value<int> stockWarnDays = const Value.absent(),
                Value<String?> lentOn = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RemindersCompanion.insert(
                id: id,
                type: type,
                title: title,
                notes: notes,
                listName: listName,
                due: due,
                timeZone: timeZone,
                allDay: allDay,
                repeatFreq: repeatFreq,
                repeatInterval: repeatInterval,
                repeatWeekdays: repeatWeekdays,
                repeatDayOfMonth: repeatDayOfMonth,
                repeatUntil: repeatUntil,
                alertOffsets: alertOffsets,
                status: status,
                personId: personId,
                amountCents: amountCents,
                currency: currency,
                updatedAt: updatedAt,
                originDevice: originDevice,
                deleted: deleted,
                spawnedFrom: spawnedFrom,
                anchorDue: anchorDue,
                anchorAllDay: anchorAllDay,
                fieldStamps: fieldStamps,
                doseTimes: doseTimes,
                doseUnits: doseUnits,
                stockWarnDays: stockWarnDays,
                lentOn: lentOn,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RemindersTable, ReminderRow>(table),
                  BaseReferences<_$RemiDatabase, $RemindersTable, ReminderRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RemindersTableProcessedTableManager =
    ProcessedTableManager<
      _$RemiDatabase,
      $RemindersTable,
      ReminderRow,
      $$RemindersTableFilterComposer,
      $$RemindersTableOrderingComposer,
      $$RemindersTableAnnotationComposer,
      $$RemindersTableCreateCompanionBuilder,
      $$RemindersTableUpdateCompanionBuilder,
      (
        ReminderRow,
        BaseReferences<_$RemiDatabase, $RemindersTable, ReminderRow>,
      ),
      ReminderRow,
      PrefetchHooks Function()
    >;
typedef $$PeopleTableCreateCompanionBuilder = PeopleCompanion Function({
  required String id,
  required String name,
  Value<String> phone,
  Value<String> notes,
  required int updatedAt,
  Value<String> originDevice,
  Value<bool> deleted,
  Value<String> fieldStamps,
  Value<int> rowid,
});
typedef $$PeopleTableUpdateCompanionBuilder = PeopleCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> phone,
  Value<String> notes,
  Value<int> updatedAt,
  Value<String> originDevice,
  Value<bool> deleted,
  Value<String> fieldStamps,
  Value<int> rowid,
});

class $$PeopleTableFilterComposer
    extends Composer<_$RemiDatabase, $PeopleTable> {
  $$PeopleTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get phone => $composableBuilder(
    column: $table.phone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PeopleTableOrderingComposer
    extends Composer<_$RemiDatabase, $PeopleTable> {
  $$PeopleTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get phone => $composableBuilder(
    column: $table.phone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PeopleTableAnnotationComposer
    extends Composer<_$RemiDatabase, $PeopleTable> {
  $$PeopleTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get phone =>
      $composableBuilder(column: $table.phone, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => column,
  );
}

class $$PeopleTableTableManager
    extends
        RootTableManager<
          _$RemiDatabase,
          $PeopleTable,
          PersonRow,
          $$PeopleTableFilterComposer,
          $$PeopleTableOrderingComposer,
          $$PeopleTableAnnotationComposer,
          $$PeopleTableCreateCompanionBuilder,
          $$PeopleTableUpdateCompanionBuilder,
          (PersonRow, BaseReferences<_$RemiDatabase, $PeopleTable, PersonRow>),
          PersonRow,
          PrefetchHooks Function()
        > {
  $$PeopleTableTableManager(_$RemiDatabase db, $PeopleTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PeopleTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PeopleTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PeopleTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> phone = const Value.absent(),
                Value<String> notes = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<String> originDevice = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> fieldStamps = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PeopleCompanion(
                id: id,
                name: name,
                phone: phone,
                notes: notes,
                updatedAt: updatedAt,
                originDevice: originDevice,
                deleted: deleted,
                fieldStamps: fieldStamps,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String> phone = const Value.absent(),
                Value<String> notes = const Value.absent(),
                required int updatedAt,
                Value<String> originDevice = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> fieldStamps = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PeopleCompanion.insert(
                id: id,
                name: name,
                phone: phone,
                notes: notes,
                updatedAt: updatedAt,
                originDevice: originDevice,
                deleted: deleted,
                fieldStamps: fieldStamps,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PeopleTable, PersonRow>(table),
                  BaseReferences<_$RemiDatabase, $PeopleTable, PersonRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PeopleTableProcessedTableManager =
    ProcessedTableManager<
      _$RemiDatabase,
      $PeopleTable,
      PersonRow,
      $$PeopleTableFilterComposer,
      $$PeopleTableOrderingComposer,
      $$PeopleTableAnnotationComposer,
      $$PeopleTableCreateCompanionBuilder,
      $$PeopleTableUpdateCompanionBuilder,
      (PersonRow, BaseReferences<_$RemiDatabase, $PeopleTable, PersonRow>),
      PersonRow,
      PrefetchHooks Function()
    >;
typedef $$PaymentsTableCreateCompanionBuilder = PaymentsCompanion Function({
  required String id,
  required String reminderId,
  required int amountCents,
  required String date,
  Value<String> note,
  required int updatedAt,
  Value<String> originDevice,
  Value<bool> deleted,
  Value<bool> fromComplete,
  Value<String> fieldStamps,
  Value<int> rowid,
});
typedef $$PaymentsTableUpdateCompanionBuilder = PaymentsCompanion Function({
  Value<String> id,
  Value<String> reminderId,
  Value<int> amountCents,
  Value<String> date,
  Value<String> note,
  Value<int> updatedAt,
  Value<String> originDevice,
  Value<bool> deleted,
  Value<bool> fromComplete,
  Value<String> fieldStamps,
  Value<int> rowid,
});

class $$PaymentsTableFilterComposer
    extends Composer<_$RemiDatabase, $PaymentsTable> {
  $$PaymentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reminderId => $composableBuilder(
    column: $table.reminderId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountCents => $composableBuilder(
    column: $table.amountCents,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get fromComplete => $composableBuilder(
    column: $table.fromComplete,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PaymentsTableOrderingComposer
    extends Composer<_$RemiDatabase, $PaymentsTable> {
  $$PaymentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reminderId => $composableBuilder(
    column: $table.reminderId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountCents => $composableBuilder(
    column: $table.amountCents,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get fromComplete => $composableBuilder(
    column: $table.fromComplete,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PaymentsTableAnnotationComposer
    extends Composer<_$RemiDatabase, $PaymentsTable> {
  $$PaymentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get reminderId => $composableBuilder(
    column: $table.reminderId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get amountCents => $composableBuilder(
    column: $table.amountCents,
    builder: (column) => column,
  );

  GeneratedColumn<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<bool> get fromComplete => $composableBuilder(
    column: $table.fromComplete,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => column,
  );
}

class $$PaymentsTableTableManager
    extends
        RootTableManager<
          _$RemiDatabase,
          $PaymentsTable,
          PaymentRow,
          $$PaymentsTableFilterComposer,
          $$PaymentsTableOrderingComposer,
          $$PaymentsTableAnnotationComposer,
          $$PaymentsTableCreateCompanionBuilder,
          $$PaymentsTableUpdateCompanionBuilder,
          (
            PaymentRow,
            BaseReferences<_$RemiDatabase, $PaymentsTable, PaymentRow>,
          ),
          PaymentRow,
          PrefetchHooks Function()
        > {
  $$PaymentsTableTableManager(_$RemiDatabase db, $PaymentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PaymentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PaymentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PaymentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> reminderId = const Value.absent(),
                Value<int> amountCents = const Value.absent(),
                Value<String> date = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<String> originDevice = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<bool> fromComplete = const Value.absent(),
                Value<String> fieldStamps = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PaymentsCompanion(
                id: id,
                reminderId: reminderId,
                amountCents: amountCents,
                date: date,
                note: note,
                updatedAt: updatedAt,
                originDevice: originDevice,
                deleted: deleted,
                fromComplete: fromComplete,
                fieldStamps: fieldStamps,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String reminderId,
                required int amountCents,
                required String date,
                Value<String> note = const Value.absent(),
                required int updatedAt,
                Value<String> originDevice = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<bool> fromComplete = const Value.absent(),
                Value<String> fieldStamps = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PaymentsCompanion.insert(
                id: id,
                reminderId: reminderId,
                amountCents: amountCents,
                date: date,
                note: note,
                updatedAt: updatedAt,
                originDevice: originDevice,
                deleted: deleted,
                fromComplete: fromComplete,
                fieldStamps: fieldStamps,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PaymentsTable, PaymentRow>(table),
                  BaseReferences<_$RemiDatabase, $PaymentsTable, PaymentRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PaymentsTableProcessedTableManager =
    ProcessedTableManager<
      _$RemiDatabase,
      $PaymentsTable,
      PaymentRow,
      $$PaymentsTableFilterComposer,
      $$PaymentsTableOrderingComposer,
      $$PaymentsTableAnnotationComposer,
      $$PaymentsTableCreateCompanionBuilder,
      $$PaymentsTableUpdateCompanionBuilder,
      (PaymentRow, BaseReferences<_$RemiDatabase, $PaymentsTable, PaymentRow>),
      PaymentRow,
      PrefetchHooks Function()
    >;
typedef $$DevicesTableCreateCompanionBuilder = DevicesCompanion Function({
  required String id,
  Value<String> name,
  Value<String> platform,
  Value<bool> isThisDevice,
  Value<String?> publicKey,
  Value<int?> pairedAt,
  Value<int?> lastSyncAt,
  required int updatedAt,
  Value<bool> deleted,
  Value<int> rowid,
});
typedef $$DevicesTableUpdateCompanionBuilder = DevicesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> platform,
  Value<bool> isThisDevice,
  Value<String?> publicKey,
  Value<int?> pairedAt,
  Value<int?> lastSyncAt,
  Value<int> updatedAt,
  Value<bool> deleted,
  Value<int> rowid,
});

class $$DevicesTableFilterComposer
    extends Composer<_$RemiDatabase, $DevicesTable> {
  $$DevicesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get platform => $composableBuilder(
    column: $table.platform,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isThisDevice => $composableBuilder(
    column: $table.isThisDevice,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get publicKey => $composableBuilder(
    column: $table.publicKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pairedAt => $composableBuilder(
    column: $table.pairedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastSyncAt => $composableBuilder(
    column: $table.lastSyncAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DevicesTableOrderingComposer
    extends Composer<_$RemiDatabase, $DevicesTable> {
  $$DevicesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get platform => $composableBuilder(
    column: $table.platform,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isThisDevice => $composableBuilder(
    column: $table.isThisDevice,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get publicKey => $composableBuilder(
    column: $table.publicKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pairedAt => $composableBuilder(
    column: $table.pairedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastSyncAt => $composableBuilder(
    column: $table.lastSyncAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DevicesTableAnnotationComposer
    extends Composer<_$RemiDatabase, $DevicesTable> {
  $$DevicesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get platform =>
      $composableBuilder(column: $table.platform, builder: (column) => column);

  GeneratedColumn<bool> get isThisDevice => $composableBuilder(
    column: $table.isThisDevice,
    builder: (column) => column,
  );

  GeneratedColumn<String> get publicKey =>
      $composableBuilder(column: $table.publicKey, builder: (column) => column);

  GeneratedColumn<int> get pairedAt =>
      $composableBuilder(column: $table.pairedAt, builder: (column) => column);

  GeneratedColumn<int> get lastSyncAt => $composableBuilder(
    column: $table.lastSyncAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);
}

class $$DevicesTableTableManager
    extends
        RootTableManager<
          _$RemiDatabase,
          $DevicesTable,
          DeviceRow,
          $$DevicesTableFilterComposer,
          $$DevicesTableOrderingComposer,
          $$DevicesTableAnnotationComposer,
          $$DevicesTableCreateCompanionBuilder,
          $$DevicesTableUpdateCompanionBuilder,
          (DeviceRow, BaseReferences<_$RemiDatabase, $DevicesTable, DeviceRow>),
          DeviceRow,
          PrefetchHooks Function()
        > {
  $$DevicesTableTableManager(_$RemiDatabase db, $DevicesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DevicesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DevicesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DevicesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> platform = const Value.absent(),
                Value<bool> isThisDevice = const Value.absent(),
                Value<String?> publicKey = const Value.absent(),
                Value<int?> pairedAt = const Value.absent(),
                Value<int?> lastSyncAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DevicesCompanion(
                id: id,
                name: name,
                platform: platform,
                isThisDevice: isThisDevice,
                publicKey: publicKey,
                pairedAt: pairedAt,
                lastSyncAt: lastSyncAt,
                updatedAt: updatedAt,
                deleted: deleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> name = const Value.absent(),
                Value<String> platform = const Value.absent(),
                Value<bool> isThisDevice = const Value.absent(),
                Value<String?> publicKey = const Value.absent(),
                Value<int?> pairedAt = const Value.absent(),
                Value<int?> lastSyncAt = const Value.absent(),
                required int updatedAt,
                Value<bool> deleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DevicesCompanion.insert(
                id: id,
                name: name,
                platform: platform,
                isThisDevice: isThisDevice,
                publicKey: publicKey,
                pairedAt: pairedAt,
                lastSyncAt: lastSyncAt,
                updatedAt: updatedAt,
                deleted: deleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DevicesTable, DeviceRow>(table),
                  BaseReferences<_$RemiDatabase, $DevicesTable, DeviceRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DevicesTableProcessedTableManager =
    ProcessedTableManager<
      _$RemiDatabase,
      $DevicesTable,
      DeviceRow,
      $$DevicesTableFilterComposer,
      $$DevicesTableOrderingComposer,
      $$DevicesTableAnnotationComposer,
      $$DevicesTableCreateCompanionBuilder,
      $$DevicesTableUpdateCompanionBuilder,
      (DeviceRow, BaseReferences<_$RemiDatabase, $DevicesTable, DeviceRow>),
      DeviceRow,
      PrefetchHooks Function()
    >;
typedef $$LocalSettingsTableCreateCompanionBuilder =
    LocalSettingsCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$LocalSettingsTableUpdateCompanionBuilder =
    LocalSettingsCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$LocalSettingsTableFilterComposer
    extends Composer<_$RemiDatabase, $LocalSettingsTable> {
  $$LocalSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalSettingsTableOrderingComposer
    extends Composer<_$RemiDatabase, $LocalSettingsTable> {
  $$LocalSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalSettingsTableAnnotationComposer
    extends Composer<_$RemiDatabase, $LocalSettingsTable> {
  $$LocalSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$LocalSettingsTableTableManager
    extends
        RootTableManager<
          _$RemiDatabase,
          $LocalSettingsTable,
          SettingRow,
          $$LocalSettingsTableFilterComposer,
          $$LocalSettingsTableOrderingComposer,
          $$LocalSettingsTableAnnotationComposer,
          $$LocalSettingsTableCreateCompanionBuilder,
          $$LocalSettingsTableUpdateCompanionBuilder,
          (
            SettingRow,
            BaseReferences<_$RemiDatabase, $LocalSettingsTable, SettingRow>,
          ),
          SettingRow,
          PrefetchHooks Function()
        > {
  $$LocalSettingsTableTableManager(_$RemiDatabase db, $LocalSettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => LocalSettingsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => LocalSettingsCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalSettingsTable, SettingRow>(table),
                  BaseReferences<
                    _$RemiDatabase,
                    $LocalSettingsTable,
                    SettingRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$RemiDatabase,
      $LocalSettingsTable,
      SettingRow,
      $$LocalSettingsTableFilterComposer,
      $$LocalSettingsTableOrderingComposer,
      $$LocalSettingsTableAnnotationComposer,
      $$LocalSettingsTableCreateCompanionBuilder,
      $$LocalSettingsTableUpdateCompanionBuilder,
      (
        SettingRow,
        BaseReferences<_$RemiDatabase, $LocalSettingsTable, SettingRow>,
      ),
      SettingRow,
      PrefetchHooks Function()
    >;
typedef $$DoseLogTableCreateCompanionBuilder = DoseLogCompanion Function({
  required String id,
  required String reminderId,
  required String at,
  required String kind,
  Value<int> units,
  required int updatedAt,
  Value<String> originDevice,
  Value<bool> deleted,
  Value<String?> prevDue,
  Value<bool> prevAllDay,
  Value<String?> prevAnchorDue,
  Value<bool> prevAnchorAllDay,
  Value<String> fieldStamps,
  Value<int> rowid,
});
typedef $$DoseLogTableUpdateCompanionBuilder = DoseLogCompanion Function({
  Value<String> id,
  Value<String> reminderId,
  Value<String> at,
  Value<String> kind,
  Value<int> units,
  Value<int> updatedAt,
  Value<String> originDevice,
  Value<bool> deleted,
  Value<String?> prevDue,
  Value<bool> prevAllDay,
  Value<String?> prevAnchorDue,
  Value<bool> prevAnchorAllDay,
  Value<String> fieldStamps,
  Value<int> rowid,
});

class $$DoseLogTableFilterComposer
    extends Composer<_$RemiDatabase, $DoseLogTable> {
  $$DoseLogTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reminderId => $composableBuilder(
    column: $table.reminderId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get units => $composableBuilder(
    column: $table.units,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get prevDue => $composableBuilder(
    column: $table.prevDue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get prevAllDay => $composableBuilder(
    column: $table.prevAllDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get prevAnchorDue => $composableBuilder(
    column: $table.prevAnchorDue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get prevAnchorAllDay => $composableBuilder(
    column: $table.prevAnchorAllDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DoseLogTableOrderingComposer
    extends Composer<_$RemiDatabase, $DoseLogTable> {
  $$DoseLogTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reminderId => $composableBuilder(
    column: $table.reminderId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get units => $composableBuilder(
    column: $table.units,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get prevDue => $composableBuilder(
    column: $table.prevDue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get prevAllDay => $composableBuilder(
    column: $table.prevAllDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get prevAnchorDue => $composableBuilder(
    column: $table.prevAnchorDue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get prevAnchorAllDay => $composableBuilder(
    column: $table.prevAnchorAllDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DoseLogTableAnnotationComposer
    extends Composer<_$RemiDatabase, $DoseLogTable> {
  $$DoseLogTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get reminderId => $composableBuilder(
    column: $table.reminderId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get at =>
      $composableBuilder(column: $table.at, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get units =>
      $composableBuilder(column: $table.units, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get prevDue =>
      $composableBuilder(column: $table.prevDue, builder: (column) => column);

  GeneratedColumn<bool> get prevAllDay => $composableBuilder(
    column: $table.prevAllDay,
    builder: (column) => column,
  );

  GeneratedColumn<String> get prevAnchorDue => $composableBuilder(
    column: $table.prevAnchorDue,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get prevAnchorAllDay => $composableBuilder(
    column: $table.prevAnchorAllDay,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => column,
  );
}

class $$DoseLogTableTableManager
    extends
        RootTableManager<
          _$RemiDatabase,
          $DoseLogTable,
          DoseRow,
          $$DoseLogTableFilterComposer,
          $$DoseLogTableOrderingComposer,
          $$DoseLogTableAnnotationComposer,
          $$DoseLogTableCreateCompanionBuilder,
          $$DoseLogTableUpdateCompanionBuilder,
          (DoseRow, BaseReferences<_$RemiDatabase, $DoseLogTable, DoseRow>),
          DoseRow,
          PrefetchHooks Function()
        > {
  $$DoseLogTableTableManager(_$RemiDatabase db, $DoseLogTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DoseLogTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DoseLogTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DoseLogTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> reminderId = const Value.absent(),
                Value<String> at = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int> units = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<String> originDevice = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> prevDue = const Value.absent(),
                Value<bool> prevAllDay = const Value.absent(),
                Value<String?> prevAnchorDue = const Value.absent(),
                Value<bool> prevAnchorAllDay = const Value.absent(),
                Value<String> fieldStamps = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DoseLogCompanion(
                id: id,
                reminderId: reminderId,
                at: at,
                kind: kind,
                units: units,
                updatedAt: updatedAt,
                originDevice: originDevice,
                deleted: deleted,
                prevDue: prevDue,
                prevAllDay: prevAllDay,
                prevAnchorDue: prevAnchorDue,
                prevAnchorAllDay: prevAnchorAllDay,
                fieldStamps: fieldStamps,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String reminderId,
                required String at,
                required String kind,
                Value<int> units = const Value.absent(),
                required int updatedAt,
                Value<String> originDevice = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> prevDue = const Value.absent(),
                Value<bool> prevAllDay = const Value.absent(),
                Value<String?> prevAnchorDue = const Value.absent(),
                Value<bool> prevAnchorAllDay = const Value.absent(),
                Value<String> fieldStamps = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DoseLogCompanion.insert(
                id: id,
                reminderId: reminderId,
                at: at,
                kind: kind,
                units: units,
                updatedAt: updatedAt,
                originDevice: originDevice,
                deleted: deleted,
                prevDue: prevDue,
                prevAllDay: prevAllDay,
                prevAnchorDue: prevAnchorDue,
                prevAnchorAllDay: prevAnchorAllDay,
                fieldStamps: fieldStamps,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DoseLogTable, DoseRow>(table),
                  BaseReferences<_$RemiDatabase, $DoseLogTable, DoseRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DoseLogTableProcessedTableManager =
    ProcessedTableManager<
      _$RemiDatabase,
      $DoseLogTable,
      DoseRow,
      $$DoseLogTableFilterComposer,
      $$DoseLogTableOrderingComposer,
      $$DoseLogTableAnnotationComposer,
      $$DoseLogTableCreateCompanionBuilder,
      $$DoseLogTableUpdateCompanionBuilder,
      (DoseRow, BaseReferences<_$RemiDatabase, $DoseLogTable, DoseRow>),
      DoseRow,
      PrefetchHooks Function()
    >;
typedef $$AttachmentsTableCreateCompanionBuilder =
    AttachmentsCompanion Function({
      required String id,
      required String reminderId,
      Value<String> mime,
      required Uint8List data,
      required int createdAt,
      required int updatedAt,
      Value<String> originDevice,
      Value<bool> deleted,
      Value<String> fieldStamps,
      Value<int> rowid,
    });
typedef $$AttachmentsTableUpdateCompanionBuilder =
    AttachmentsCompanion Function({
      Value<String> id,
      Value<String> reminderId,
      Value<String> mime,
      Value<Uint8List> data,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<String> originDevice,
      Value<bool> deleted,
      Value<String> fieldStamps,
      Value<int> rowid,
    });

class $$AttachmentsTableFilterComposer
    extends Composer<_$RemiDatabase, $AttachmentsTable> {
  $$AttachmentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reminderId => $composableBuilder(
    column: $table.reminderId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mime => $composableBuilder(
    column: $table.mime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get data => $composableBuilder(
    column: $table.data,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AttachmentsTableOrderingComposer
    extends Composer<_$RemiDatabase, $AttachmentsTable> {
  $$AttachmentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reminderId => $composableBuilder(
    column: $table.reminderId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mime => $composableBuilder(
    column: $table.mime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get data => $composableBuilder(
    column: $table.data,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AttachmentsTableAnnotationComposer
    extends Composer<_$RemiDatabase, $AttachmentsTable> {
  $$AttachmentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get reminderId => $composableBuilder(
    column: $table.reminderId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mime =>
      $composableBuilder(column: $table.mime, builder: (column) => column);

  GeneratedColumn<Uint8List> get data =>
      $composableBuilder(column: $table.data, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get originDevice => $composableBuilder(
    column: $table.originDevice,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get fieldStamps => $composableBuilder(
    column: $table.fieldStamps,
    builder: (column) => column,
  );
}

class $$AttachmentsTableTableManager
    extends
        RootTableManager<
          _$RemiDatabase,
          $AttachmentsTable,
          AttachmentRow,
          $$AttachmentsTableFilterComposer,
          $$AttachmentsTableOrderingComposer,
          $$AttachmentsTableAnnotationComposer,
          $$AttachmentsTableCreateCompanionBuilder,
          $$AttachmentsTableUpdateCompanionBuilder,
          (
            AttachmentRow,
            BaseReferences<_$RemiDatabase, $AttachmentsTable, AttachmentRow>,
          ),
          AttachmentRow,
          PrefetchHooks Function()
        > {
  $$AttachmentsTableTableManager(_$RemiDatabase db, $AttachmentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AttachmentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AttachmentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AttachmentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> reminderId = const Value.absent(),
                Value<String> mime = const Value.absent(),
                Value<Uint8List> data = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<String> originDevice = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> fieldStamps = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AttachmentsCompanion(
                id: id,
                reminderId: reminderId,
                mime: mime,
                data: data,
                createdAt: createdAt,
                updatedAt: updatedAt,
                originDevice: originDevice,
                deleted: deleted,
                fieldStamps: fieldStamps,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String reminderId,
                Value<String> mime = const Value.absent(),
                required Uint8List data,
                required int createdAt,
                required int updatedAt,
                Value<String> originDevice = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> fieldStamps = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AttachmentsCompanion.insert(
                id: id,
                reminderId: reminderId,
                mime: mime,
                data: data,
                createdAt: createdAt,
                updatedAt: updatedAt,
                originDevice: originDevice,
                deleted: deleted,
                fieldStamps: fieldStamps,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AttachmentsTable, AttachmentRow>(table),
                  BaseReferences<
                    _$RemiDatabase,
                    $AttachmentsTable,
                    AttachmentRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AttachmentsTableProcessedTableManager =
    ProcessedTableManager<
      _$RemiDatabase,
      $AttachmentsTable,
      AttachmentRow,
      $$AttachmentsTableFilterComposer,
      $$AttachmentsTableOrderingComposer,
      $$AttachmentsTableAnnotationComposer,
      $$AttachmentsTableCreateCompanionBuilder,
      $$AttachmentsTableUpdateCompanionBuilder,
      (
        AttachmentRow,
        BaseReferences<_$RemiDatabase, $AttachmentsTable, AttachmentRow>,
      ),
      AttachmentRow,
      PrefetchHooks Function()
    >;

class $RemiDatabaseManager {
  final _$RemiDatabase _db;
  $RemiDatabaseManager(this._db);
  $$RemindersTableTableManager get reminders =>
      $$RemindersTableTableManager(_db, _db.reminders);
  $$PeopleTableTableManager get people =>
      $$PeopleTableTableManager(_db, _db.people);
  $$PaymentsTableTableManager get payments =>
      $$PaymentsTableTableManager(_db, _db.payments);
  $$DevicesTableTableManager get devices =>
      $$DevicesTableTableManager(_db, _db.devices);
  $$LocalSettingsTableTableManager get localSettings =>
      $$LocalSettingsTableTableManager(_db, _db.localSettings);
  $$DoseLogTableTableManager get doseLog =>
      $$DoseLogTableTableManager(_db, _db.doseLog);
  $$AttachmentsTableTableManager get attachments =>
      $$AttachmentsTableTableManager(_db, _db.attachments);
}
