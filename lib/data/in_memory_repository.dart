import 'dart:async';

import '../domain/models.dart';
import '../domain/money.dart';
import '../domain/repository.dart';
import 'repository_rules.dart';
import 'sync_mapping.dart';
import 'sync_store.dart';

/// Repositorio en memoria, con la misma conducta que [DriftReminderRepository]
/// (borrado lógico, `updatedAt`/`originDevice`, "Hecho" que crea el siguiente y
/// "Deshacer", personas, pagos y preferencias). Sirve para pruebas, para la
/// maqueta y para la UI sin base.
class InMemoryReminderRepository implements RemiStore, BatchReminderRepository {
  InMemoryReminderRepository({
    String deviceId = 'memoria',
    Iterable<Reminder> initial = const [],
    Iterable<Person> people = const [],
    Iterable<Payment> payments = const [],
    DateTime Function()? clock,
    String Function()? localTimeZone,
  }) : _rules = RepositoryRules(deviceId: deviceId, clock: clock, localTimeZone: localTimeZone) {
    for (final r in initial) {
      _putReminder(r);
    }
    for (final p in people) {
      _putPerson(p);
    }
    for (final p in payments) {
      _putPayment(p);
    }
  }

  final RepositoryRules _rules;
  final Map<String, Reminder> _items = {};
  final Map<String, Person> _people = {};
  final Map<String, Payment> _payments = {};
  final Map<String, String> _settings = {};

  /// Sello de cada campo por fila (clave: 	ipo:id), como ield_stamps en la base.
  final Map<String, Map<String, int>> _stamps = {};

  /// id del creado por "Hecho" → id del que se completó.
  final Map<String, String> _spawnedFrom = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();

  // ---- Recordatorios ----

  @override
  Stream<List<Reminder>> watchAll() => _watch(() => _snapshot((r) => !r.deleted));

  @override
  Stream<List<Reminder>> watchActive() => _watch(() => _snapshot((r) => r.isActive));

  @override
  Future<List<Reminder>> allIncludingDeleted() async => _snapshot((_) => true);

  @override
  Future<Reminder?> byId(String id) async {
    final r = _items[id];
    return (r == null || r.deleted) ? null : r;
  }

  /// Una deuda activa que queda saldada al guardarla (p. ej. se bajó el monto
  /// a lo ya pagado) se completa y devuelve hecha.
  @override
  Future<Reminder> save(Reminder reminder) async {
    _checkOpen();
    final r = _save(reminder);
    _notify();
    return r;
  }

  @override
  Future<List<Reminder>> saveAll(List<Reminder> reminders) async {
    _checkOpen();
    // Copia de lo que [_save] puede tocar, para volver atrás si uno falla.
    final items = Map.of(_items);
    final payments = Map.of(_payments);
    final stamps = Map.of(_stamps);
    final spawned = Map.of(_spawnedFrom);
    try {
      final saved = [for (final r in reminders) _save(r)];
      if (saved.isNotEmpty) _notify();
      return saved;
    } catch (_) {
      _restore(_items, items);
      _restore(_payments, payments);
      _restore(_stamps, stamps);
      _restore(_spawnedFrom, spawned);
      rethrow;
    }
  }

  void _restore<V>(Map<String, V> target, Map<String, V> copy) => target
    ..clear()
    ..addAll(copy);

  Reminder _save(Reminder reminder) {
    final r = _rules.prepareForSave(reminder);
    _putReminder(r);
    if (r.deleted || !_rules.paymentCompletes(r, balanceCents(r, _paymentsOf(r.id)))) return r;
    _complete(r);
    return _items[r.id]!;
  }

  @override
  Future<void> delete(String id) async {
    _checkOpen();
    final r = _items[id];
    if (r == null || r.deleted) return;
    _putReminder(_rules.tombstone(r));
    _notify();
  }

  @override
  Future<Reminder?> complete(String id) async {
    _checkOpen();
    final r = _items[id];
    if (r == null || !r.isActive) return null;
    final left = _rules.settlementCents(r, _paymentsOf(id));
    if (left > 0) {
      final p = _rules.settlement(r, left);
      _putPayment(p);
    }
    final next = _complete(r);
    _notify();
    return next;
  }

  @override
  Future<void> undoComplete(String id, {String? createdNextId}) async {
    _checkOpen();
    final r = _items[id];
    if (r == null || r.deleted) return;
    final wasDone = r.status == ReminderStatus.hecho;
    if (wasDone) {
      _putReminder(_rules.reopen(r));
      // Quita el pago con el que "Hecho" saldó la deuda.
      for (final p in _paymentsOf(id).toList()) {
        if (p.fromComplete) _putPayment(_rules.tombstonePayment(p));
      }
    }
    _dropNext(r, createdNextId: createdNextId, wasDone: wasDone);
    _notify();
  }

  // ---- Personas ----

  @override
  Stream<List<Person>> watchPeople() => _watch(() => List.unmodifiable(
        _people.values.where((p) => !p.deleted).toList()..sort(comparePeople),
      ));

  @override
  Future<Person?> personById(String id) async {
    final p = _people[id];
    return (p == null || p.deleted) ? null : p;
  }

  @override
  Future<Person> savePerson(Person person) async {
    _checkOpen();
    final p = _rules.preparePerson(person);
    _putPerson(p);
    _notify();
    return p;
  }

  @override
  Future<void> deletePerson(String id) async {
    _checkOpen();
    final p = _people[id];
    if (p == null || p.deleted) return;
    _putPerson(_rules.tombstonePerson(p));
    for (final r in _items.values.toList()) {
      if (r.personId == id && !r.deleted) _putReminder(_rules.unlinkPerson(r));
    }
    _notify();
  }

  @override
  Future<List<Person>> allPeopleIncludingDeleted() async =>
      List.unmodifiable(_people.values.toList()..sort(comparePeople));

  // ---- Pagos ----

  @override
  Stream<List<Payment>> watchPayments({String? reminderId}) => _watch(() => List.unmodifiable(
        _payments.values
            .where((p) => !p.deleted && (reminderId == null || p.reminderId == reminderId))
            .toList()
          ..sort(comparePayments),
      ));

  @override
  Future<PaymentResult> addPayment(Payment payment) async {
    _checkOpen();
    final r = _items[payment.reminderId];
    if (r == null || r.deleted) throw ArgumentError('La deuda del pago no existe.');
    final p = _rules.preparePayment(payment);
    _putPayment(p);
    var completed = false;
    Reminder? next;
    if (_rules.paymentCompletes(r, balanceCents(r, _paymentsOf(r.id)))) {
      completed = true;
      next = _complete(r);
    }
    _notify();
    return PaymentResult(payment: p, completed: completed, createdNextId: next?.id);
  }

  /// Si la deuda se reabre, el siguiente que creó su "Hecho" se borra solo si
  /// nadie lo tocó ([RepositoryRules.nextUntouched]); por eso no hace falta
  /// pasar su id.
  @override
  Future<void> deletePayment(String id) async {
    _checkOpen();
    final p = _payments[id];
    if (p == null || p.deleted) return;
    final r = _items[p.reminderId];
    final before = r == null ? 0 : balanceCents(r, _paymentsOf(r.id));
    _putPayment(_rules.tombstonePayment(p));
    if (r != null && _rules.paymentReopens(r, before, balanceCents(r, _paymentsOf(r.id)))) {
      _putReminder(_rules.reopen(r));
      // Los pagos que quedan ya no son "de Hecho": un "Deshacer" posterior no los toca.
      for (final q in _paymentsOf(r.id).toList()) {
        if (q.fromComplete) _putPayment(_rules.releaseSettlement(q));
      }
      _dropNext(r, wasDone: true);
    }
    _notify();
  }

  @override
  Future<List<Payment>> allPaymentsIncludingDeleted() async =>
      List.unmodifiable(_payments.values.toList()..sort(comparePayments));

  // ---- Preferencias de este dispositivo ----

  @override
  Future<String?> readSetting(String key) async => _settings[key];

  @override
  Future<void> writeSetting(String key, String value) async {
    _checkOpen();
    _settings[key] = value;
  }

  @override
  Future<void> close() async {
    if (!_changes.isClosed) await _changes.close();
  }

  // ---- Sincronización (SyncStore) ----

  @override
  Future<List<SyncRow>> exportAll() async => List.unmodifiable(clampRows([
        for (final r in _items.values) _reminderRow(r),
        for (final p in _people.values) _personRow(p),
        for (final p in _payments.values) _paymentRow(p),
      ], _rules.clock()));

  @override
  Future<Map<String, int>> versionVector() async => versionVectorOf(await exportAll());

  @override
  Future<List<SyncRow>> rowsNewerThan(Map<String, int> vector) async =>
      rowsNewerThanOf(await exportAll(), vector);

  @override
  Future<SyncApplyResult> applyRows(List<SyncRow> rows) async {
    _checkOpen();
    final now = _rules.clock();
    // Todo se valida antes de tocar nada: una fila mala no deja nada a medias.
    final incoming = foldIncoming(rows, canonicalRow, now);
    var applied = 0;
    final debts = <String>{};
    final paymentsChanged = <String>{};
    for (final row in incoming) {
      final existing = _syncRow(row.kind, row.id);
      final merged = mergeRows(existing ?? row, row, now: now);
      if (existing != null && merged == existing) continue;
      _writeSyncRow(merged);
      applied++;
      if (merged.kind == SyncKind.reminder) debts.add(merged.id);
      if (merged.kind == SyncKind.payment) {
        final debt = merged.fields['reminderId'] as String;
        debts.add(debt);
        paymentsChanged.add(debt);
      }
    }
    for (final id in debts) {
      final r = _items[id];
      if (r == null || r.deleted) continue;
      final fixed = _rules.reconcileWithBalance(r, balanceCents(r, _paymentsOf(id)),
          paymentsChanged: paymentsChanged.contains(id));
      if (fixed != null) _putReminder(fixed);
    }
    if (applied > 0) _notify();
    return SyncApplyResult(sent: rows.length, applied: applied);
  }

  SyncRow? _syncRow(SyncKind kind, String id) => switch (kind) {
        SyncKind.reminder => _items[id] == null ? null : _reminderRow(_items[id]!),
        SyncKind.person => _people[id] == null ? null : _personRow(_people[id]!),
        SyncKind.payment => _payments[id] == null ? null : _paymentRow(_payments[id]!),
      };

  SyncRow _reminderRow(Reminder r) {
    final f = reminderFields(r, spawnedFrom: _spawnedFrom[r.id]);
    return SyncRow(
      kind: SyncKind.reminder,
      id: r.id,
      fields: f,
      stamps: fillStamps(f, _stamps['reminder:${r.id}'] ?? const {}, r.updatedAt.millisecondsSinceEpoch),
      originDevice: r.originDevice,
    );
  }

  SyncRow _personRow(Person p) {
    final f = personFields(p);
    return SyncRow(
      kind: SyncKind.person,
      id: p.id,
      fields: f,
      stamps: fillStamps(f, _stamps['person:${p.id}'] ?? const {}, p.updatedAt?.millisecondsSinceEpoch ?? 0),
      originDevice: p.originDevice,
    );
  }

  SyncRow _paymentRow(Payment p) {
    final f = paymentFields(p);
    return SyncRow(
      kind: SyncKind.payment,
      id: p.id,
      fields: f,
      stamps: fillStamps(f, _stamps['payment:${p.id}'] ?? const {}, p.updatedAt?.millisecondsSinceEpoch ?? 0),
      originDevice: p.originDevice,
    );
  }

  /// Guarda una fila ya fusionada tal cual (con sus sellos).
  void _writeSyncRow(SyncRow row) {
    final ms = row.updatedAt;
    _stamps['${row.kind.name}:${row.id}'] = Map.of(row.stamps);
    switch (row.kind) {
      case SyncKind.reminder:
        final from = row.fields['spawnedFrom'] as String?;
        if (from == null) {
          _spawnedFrom.remove(row.id);
        } else {
          _spawnedFrom[row.id] = from;
        }
        _items[row.id] = reminderFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice);
      case SyncKind.person:
        _people[row.id] = personFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice);
      case SyncKind.payment:
        _payments[row.id] = paymentFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice);
    }
  }

  // ---- Interno ----

  /// Guardan sellando solo los campos que cambiaron (como `field_stamps`).
  void _putReminder(Reminder r) {
    final old = _items[r.id];
    final oldFields = old == null ? null : reminderFields(old, spawnedFrom: _spawnedFrom[r.id]);
    _stamps['reminder:${r.id}'] = sealStamps(
      oldFields: oldFields,
      oldStamps: old == null
          ? const {}
          : fillStamps(oldFields!, _stamps['reminder:${r.id}'] ?? const {}, old.updatedAt.millisecondsSinceEpoch),
      newFields: reminderFields(r, spawnedFrom: _spawnedFrom[r.id]),
      at: r.updatedAt.millisecondsSinceEpoch,
    );
    _items[r.id] = r;
  }

  void _putPerson(Person p) {
    final old = _people[p.id];
    final oldFields = old == null ? null : personFields(old);
    _stamps['person:${p.id}'] = sealStamps(
      oldFields: oldFields,
      oldStamps: old == null
          ? const {}
          : fillStamps(oldFields!, _stamps['person:${p.id}'] ?? const {}, old.updatedAt?.millisecondsSinceEpoch ?? 0),
      newFields: personFields(p),
      at: p.updatedAt?.millisecondsSinceEpoch ?? 0,
    );
    _people[p.id] = p;
  }

  void _putPayment(Payment p) {
    final old = _payments[p.id];
    final oldFields = old == null ? null : paymentFields(old);
    _stamps['payment:${p.id}'] = sealStamps(
      oldFields: oldFields,
      oldStamps: old == null
          ? const {}
          : fillStamps(oldFields!, _stamps['payment:${p.id}'] ?? const {}, old.updatedAt?.millisecondsSinceEpoch ?? 0),
      newFields: paymentFields(p),
      at: p.updatedAt?.millisecondsSinceEpoch ?? 0,
    );
    _payments[p.id] = p;
  }
  /// Marca hecho y crea el siguiente si se repite (lo devuelve), salvo que ya
  /// haya uno vivo creado por un "Hecho" anterior de [r].
  Reminder? _complete(Reminder r) {
    final hasLiveNext =
        _spawnedFrom.entries.any((e) => e.value == r.id && !(_items[e.key]?.deleted ?? true));
    final c = _rules.completion(r, hasLiveNext: hasLiveNext);
    _putReminder(c.done);
    final next = c.next;
    if (next != null) {
      _spawnedFrom[next.id] = r.id;
      _putReminder(next);
    }
    return next;
  }

  /// Al reabrir [parent] (leído antes de reabrirlo), borra lo que creó su
  /// "Hecho" y nadie tocó: [createdNextId] o, si no se da y estaba hecho, los
  /// siguientes que creó.
  void _dropNext(Reminder parent, {String? createdNextId, required bool wasDone}) {
    final candidates = createdNextId != null
        ? [createdNextId]
        : (wasDone
            ? [for (final e in _spawnedFrom.entries) if (e.value == parent.id) e.key]
            : const <String>[]);
    for (final nextId in candidates) {
      final next = _items[nextId];
      if (next == null || next.deleted || _spawnedFrom[nextId] != parent.id) continue;
      if (!_rules.nextUntouched(parent, next, _paymentsOf(nextId))) continue;
      _putReminder(_rules.tombstone(next));
    }
  }

  Iterable<Payment> _paymentsOf(String reminderId) =>
      _payments.values.where((p) => p.reminderId == reminderId && !p.deleted);

  Stream<List<T>> _watch<T>(List<T> Function() snapshot) {
    return Stream<List<T>>.multi((controller) {
      controller.add(snapshot());
      if (_changes.isClosed) {
        controller.close();
        return;
      }
      final sub = _changes.stream.listen(
        (_) => controller.add(snapshot()),
        onDone: controller.close,
      );
      controller.onCancel = sub.cancel;
    });
  }

  List<Reminder> _snapshot(bool Function(Reminder) where) =>
      List.unmodifiable(_items.values.where(where).toList()..sort(compareByDue));

  void _notify() => _changes.add(null);

  void _checkOpen() {
    if (_changes.isClosed) throw StateError('El repositorio está cerrado.');
  }
}
