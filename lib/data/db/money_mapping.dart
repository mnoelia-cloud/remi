import 'package:drift/drift.dart';

import '../../domain/models.dart';
import '../wall_clock.dart';
import 'database.dart';

/// Fila de la base → `Person`.
Person personFromRow(PersonRow row) => Person(
      id: row.id,
      name: row.name,
      phone: row.phone,
      notes: row.notes,
      updatedAt: utcMillis(row.updatedAt),
      originDevice: row.originDevice,
      deleted: row.deleted,
    );

/// `Person` → fila completa. Una persona sin `updatedAt` se guarda con 0 (no
/// pasa en el repositorio, que siempre la sella).
PeopleCompanion personToCompanion(Person p, {String? fieldStamps}) => PeopleCompanion(
      fieldStamps: fieldStamps == null ? const Value.absent() : Value(fieldStamps),
      id: Value(p.id),
      name: Value(p.name),
      phone: Value(p.phone),
      notes: Value(p.notes),
      updatedAt: Value(p.updatedAt?.millisecondsSinceEpoch ?? 0),
      originDevice: Value(p.originDevice),
      deleted: Value(p.deleted),
    );

/// Fila de la base → `Payment`.
Payment paymentFromRow(PaymentRow row) => Payment(
      id: row.id,
      reminderId: row.reminderId,
      amountCents: row.amountCents,
      date: parseWallClock(row.date),
      note: row.note,
      updatedAt: utcMillis(row.updatedAt),
      originDevice: row.originDevice,
      deleted: row.deleted,
      fromComplete: row.fromComplete,
    );

/// `Payment` → fila completa (con `from_complete`, que se sincroniza).
PaymentsCompanion paymentToCompanion(Payment p, {String? fieldStamps}) => PaymentsCompanion(
      fieldStamps: fieldStamps == null ? const Value.absent() : Value(fieldStamps),
      id: Value(p.id),
      reminderId: Value(p.reminderId),
      amountCents: Value(p.amountCents),
      date: Value(formatWallClock(p.date)),
      note: Value(p.note),
      updatedAt: Value(p.updatedAt?.millisecondsSinceEpoch ?? 0),
      originDevice: Value(p.originDevice),
      deleted: Value(p.deleted),
      fromComplete: Value(p.fromComplete),
    );
