import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../ids.dart';
import 'tables.dart';

export 'tables.dart';

part 'database.g.dart';

/// Base de Remi (drift). En la app se abre cifrada con [openRemiDatabase]
/// (lib/data/db/open_database.dart); nunca con el constructor directo.
@DriftDatabase(tables: [Reminders, People, Payments, Devices])
class RemiDatabase extends _$RemiDatabase {
  RemiDatabase(super.e);

  /// Base en memoria y sin cifrar, **solo para pruebas**.
  RemiDatabase.inMemory() : super(NativeDatabase.memory());

  /// 1: primera versión. 2: ancla de posponer (`anchor_due`, `anchor_all_day`).
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(reminders, reminders.anchorDue);
            await m.addColumn(reminders, reminders.anchorAllDay);
          }
        },
      );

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
