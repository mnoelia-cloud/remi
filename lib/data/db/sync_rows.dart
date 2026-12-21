import '../../sync/merge.dart';
import '../sync_mapping.dart';
import 'database.dart';
import 'money_mapping.dart';
import 'reminder_mapping.dart';

/// Campos de una fila de la base (misma codificación que la sincronización).
Map<String, Object?> reminderRowFields(ReminderRow row) =>
    reminderFields(reminderFromRow(row), spawnedFrom: row.spawnedFrom);

Map<String, Object?> personRowFields(PersonRow row) => personFields(personFromRow(row));

Map<String, Object?> paymentRowFields(PaymentRow row) => paymentFields(paymentFromRow(row));

/// Sellos de la fila: los de `field_stamps` y, donde falten, su `updated_at`.
Map<String, int> _stamps(Map<String, Object?> fields, String json, int updatedAt) =>
    fillStamps(fields, decodeStamps(json), updatedAt);

SyncRow reminderSyncRow(ReminderRow row) {
  final f = reminderRowFields(row);
  return SyncRow(
    kind: SyncKind.reminder,
    id: row.id,
    fields: f,
    stamps: _stamps(f, row.fieldStamps, row.updatedAt),
    originDevice: row.originDevice,
  );
}

SyncRow personSyncRow(PersonRow row) {
  final f = personRowFields(row);
  return SyncRow(
    kind: SyncKind.person,
    id: row.id,
    fields: f,
    stamps: _stamps(f, row.fieldStamps, row.updatedAt),
    originDevice: row.originDevice,
  );
}

SyncRow paymentSyncRow(PaymentRow row) {
  final f = paymentRowFields(row);
  return SyncRow(
    kind: SyncKind.payment,
    id: row.id,
    fields: f,
    stamps: _stamps(f, row.fieldStamps, row.updatedAt),
    originDevice: row.originDevice,
  );
}
