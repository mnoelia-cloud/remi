import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../ids.dart';
import '../sync_mapping.dart' show decodeStamps, encodeStamps;
import 'sync_rows.dart';
import 'tables.dart';

export 'tables.dart';

part 'database.g.dart';

/// Base de Remi (drift). En la app se abre cifrada con [openRemiDatabase]
/// (lib/data/db/open_database.dart); nunca con el constructor directo.
@DriftDatabase(tables: [Reminders, People, Payments, Devices, LocalSettings, DoseLog, Attachments])
class RemiDatabase extends _$RemiDatabase {
  RemiDatabase(super.e);

  /// Base en memoria y sin cifrar, **solo para pruebas**.
  RemiDatabase.inMemory() : super(NativeDatabase.memory());

  /// 1: primera versión. 2: ancla de posponer (`anchor_due`, `anchor_all_day`).
  /// 3: dinero (`payments.from_complete` y la tabla local `local_settings`).
  /// 4: sincronización (`field_stamps` en recordatorios, personas y pagos).
  /// 5: medicinas, documentos y prestados (columnas nuevas en `reminders` y las
  /// tablas `dose_log` y `attachments`).
  @override
  int get schemaVersion => 5;

  /// Cada paso es idempotente: si Remi se cierra a mitad de una migración (con
  /// la versión todavía vieja), al abrir de nuevo se repite sin fallar por una
  /// columna o tabla que ya existe.
  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await _addColumnIfMissing(m, reminders, reminders.anchorDue);
            await _addColumnIfMissing(m, reminders, reminders.anchorAllDay);
          }
          if (from < 3) {
            await _addColumnIfMissing(m, payments, payments.fromComplete);
            await _createTableIfMissing(m, localSettings);
          }
          // Las columnas del esquema 5 van antes del relleno del 4, que lee las
          // filas completas.
          if (from < 5) {
            await _addColumnIfMissing(m, reminders, reminders.doseTimes);
            await _addColumnIfMissing(m, reminders, reminders.doseUnits);
            await _addColumnIfMissing(m, reminders, reminders.stockWarnDays);
            await _addColumnIfMissing(m, reminders, reminders.lentOn);
            await _createTableIfMissing(m, doseLog);
            await _createIndexIfMissing(m, doseLogReminder);
            await _createTableIfMissing(m, attachments);
            await _createIndexIfMissing(m, attachmentsReminder);
          }
          if (from < 4) {
            await _addColumnIfMissing(m, reminders, reminders.fieldStamps);
            await _addColumnIfMissing(m, people, people.fieldStamps);
            await _addColumnIfMissing(m, payments, payments.fieldStamps);
            await _backfillFieldStamps();
          }
          if (from < 5) await _zeroNewStamps();
        },
      );

  /// Esquema 4: a cada fila sin sellos le pone, en todos sus campos, su
  /// `updated_at` actual. Solo toca las que están en `'{}'`, así que repetirlo
  /// (migración interrumpida) no pisa sellos ya escritos.
  Future<void> _backfillFieldStamps() async {
    String stamps(Map<String, Object?> fields, int at) => encodeStamps({
          for (final f in fields.keys)
            if (!_schema5Fields.contains(f)) f: at,
        });
    for (final r in await (select(reminders)..where((t) => t.fieldStamps.equals('{}'))).get()) {
      await (update(reminders)..where((t) => t.id.equals(r.id)))
          .write(RemindersCompanion(fieldStamps: Value(stamps(reminderRowFields(r), r.updatedAt))));
    }
    for (final p in await (select(people)..where((t) => t.fieldStamps.equals('{}'))).get()) {
      await (update(people)..where((t) => t.id.equals(p.id)))
          .write(PeopleCompanion(fieldStamps: Value(stamps(personRowFields(p), p.updatedAt))));
    }
    for (final p in await (select(payments)..where((t) => t.fieldStamps.equals('{}'))).get()) {
      await (update(payments)..where((t) => t.id.equals(p.id)))
          .write(PaymentsCompanion(fieldStamps: Value(stamps(paymentRowFields(p), p.updatedAt))));
    }
  }

  static const _schema5Fields = {'doseTimes', 'doseUnits', 'stockWarnDays', 'lentOn'};

  /// Esquema 5: en las filas que ya existían, los campos nuevos llevan sello 0
  /// (nunca se cambiaron). Sin esto tomarían el `updated_at` de la fila y su
  /// valor por omisión pisaría al de un equipo actualizado antes. Solo agrega las
  /// claves que faltan.
  Future<void> _zeroNewStamps() async {
    for (final r in await select(reminders).get()) {
      final stamps = decodeStamps(r.fieldStamps);
      if (_schema5Fields.every(stamps.containsKey)) continue;
      for (final f in _schema5Fields) {
        stamps.putIfAbsent(f, () => 0);
      }
      await (update(reminders)..where((t) => t.id.equals(r.id)))
          .write(RemindersCompanion(fieldStamps: Value(encodeStamps(stamps))));
    }
  }

  Future<void> _createIndexIfMissing(Migrator m, Index index) async {
    if (await _exists('index', index.entityName)) return;
    await m.createIndex(index);
  }

  Future<bool> _exists(String type, String name) async {
    final rows = await customSelect(
      'SELECT 1 FROM sqlite_master WHERE type = ? AND name = ?',
      variables: [Variable.withString(type), Variable.withString(name)],
    ).get();
    return rows.isNotEmpty;
  }

  Future<void> _addColumnIfMissing(Migrator m, TableInfo<Table, dynamic> table, GeneratedColumn column) async {
    final cols = await customSelect('PRAGMA table_info("${table.actualTableName}")').get();
    if (cols.any((c) => c.read<String>('name') == column.name)) return;
    await m.addColumn(table, column);
  }

  Future<void> _createTableIfMissing(Migrator m, TableInfo<Table, dynamic> table) async {
    if (await _exists('table', table.actualTableName)) return;
    await m.createTable(table);
  }

  /// Id persistente de este dispositivo (para `originDevice`). Lo crea la
  /// primera vez y luego devuelve siempre el mismo.
  Future<String> ensureThisDevice({String name = '', String platform = ''}) {
    return transaction(() async {
      final existing = await (select(devices)
            ..where((d) => d.isThisDevice.equals(true) & d.deleted.equals(false))
            ..limit(1))
          .getSingleOrNull();
      if (existing != null) return existing.id;
      final id = newId();
      await into(devices).insert(DevicesCompanion.insert(
        id: id,
        name: Value(name),
        platform: Value(platform),
        isThisDevice: const Value(true),
        updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
      ));
      return id;
    });
  }
}
