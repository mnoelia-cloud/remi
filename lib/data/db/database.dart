import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../ids.dart';
import '../sync_mapping.dart' show encodeStamps;
import 'sync_rows.dart';
import 'tables.dart';

export 'tables.dart';

part 'database.g.dart';

/// Base de Remi (drift). En la app se abre cifrada con [openRemiDatabase]
/// (lib/data/db/open_database.dart); nunca con el constructor directo.
@DriftDatabase(tables: [Reminders, People, Payments, Devices, LocalSettings])
class RemiDatabase extends _$RemiDatabase {
  RemiDatabase(super.e);

  /// Base en memoria y sin cifrar, **solo para pruebas**.
  RemiDatabase.inMemory() : super(NativeDatabase.memory());

  /// 1: primera versión. 2: ancla de posponer (`anchor_due`, `anchor_all_day`).
  /// 3: dinero (`payments.from_complete` y la tabla local `local_settings`).
  /// 4: sincronización (`field_stamps` en recordatorios, personas y pagos).
  @override
  int get schemaVersion => 4;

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
          if (from < 4) {
            await _addColumnIfMissing(m, reminders, reminders.fieldStamps);
            await _addColumnIfMissing(m, people, people.fieldStamps);
            await _addColumnIfMissing(m, payments, payments.fieldStamps);
            await _backfillFieldStamps();
          }
        },
      );

  /// Esquema 4: a cada fila sin sellos le pone, en todos sus campos, su
  /// `updated_at` actual. Solo toca las que están en `'{}'`, así que repetirlo
  /// (migración interrumpida) no pisa sellos ya escritos.
  Future<void> _backfillFieldStamps() async {
    String stamps(Map<String, Object?> fields, int at) =>
        encodeStamps({for (final f in fields.keys) f: at});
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
