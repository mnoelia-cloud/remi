import 'package:drift/drift.dart';

import '../../domain/models.dart';
import '../wall_clock.dart';
import 'database.dart';

/// Fila de la base → `DoseEntry`.
DoseEntry doseFromRow(DoseRow row) => DoseEntry(
      id: row.id,
      reminderId: row.reminderId,
      at: parseWallClock(row.at),
      kind: DoseKind.values.asNameMap()[row.kind] ?? DoseKind.salteada,
      units: row.units,
      updatedAt: utcMillis(row.updatedAt),
      originDevice: row.originDevice,
      deleted: row.deleted,
      prevDue: _date(row.prevDue),
      prevAllDay: row.prevAllDay,
      prevAnchorDue: _date(row.prevAnchorDue),
      prevAnchorAllDay: row.prevAnchorAllDay,
    );

DoseLogCompanion doseToCompanion(DoseEntry d, {required String fieldStamps}) => DoseLogCompanion(
      id: Value(d.id),
      reminderId: Value(d.reminderId),
      at: Value(formatWallClock(d.at)),
      kind: Value(d.kind.name),
      units: Value(d.units),
      updatedAt: Value(d.updatedAt?.millisecondsSinceEpoch ?? 0),
      originDevice: Value(d.originDevice),
      deleted: Value(d.deleted),
      prevDue: Value(_text(d.prevDue)),
      prevAllDay: Value(d.prevAllDay),
      prevAnchorDue: Value(_text(d.prevAnchorDue)),
      prevAnchorAllDay: Value(d.prevAnchorAllDay),
      fieldStamps: Value(fieldStamps),
    );

/// Fila de la base → `Attachment`.
Attachment attachmentFromRow(AttachmentRow row) => Attachment(
      id: row.id,
      reminderId: row.reminderId,
      mime: row.mime,
      bytes: row.data,
      createdAt: utcMillis(row.createdAt),
      updatedAt: utcMillis(row.updatedAt),
      originDevice: row.originDevice,
      deleted: row.deleted,
    );

AttachmentsCompanion attachmentToCompanion(Attachment a, {required String fieldStamps}) =>
    AttachmentsCompanion(
      id: Value(a.id),
      reminderId: Value(a.reminderId),
      mime: Value(a.mime),
      data: Value(a.bytes),
      createdAt: Value(a.createdAt.millisecondsSinceEpoch),
      updatedAt: Value(a.updatedAt?.millisecondsSinceEpoch ?? 0),
      originDevice: Value(a.originDevice),
      deleted: Value(a.deleted),
      fieldStamps: Value(fieldStamps),
    );

DateTime? _date(String? s) => s == null ? null : parseWallClock(s);

String? _text(DateTime? t) => t == null ? null : formatWallClock(t);
