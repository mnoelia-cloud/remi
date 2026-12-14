import 'dart:async';

import '../domain/models.dart';
import '../domain/money.dart';
import 'repository_rules.dart';

/// Repositorio en memoria, con la misma conducta que [DriftReminderRepository]
/// (borrado lógico, `updatedAt`/`originDevice`, "Hecho" que crea el siguiente y
/// "Deshacer", personas, pagos y preferencias). Sirve para pruebas, para la
/// maqueta y para la UI sin base.
class InMemoryReminderRepository implements RemiStore {
  InMemoryReminderRepository({
    String deviceId = 'memoria',
    Iterable<Reminder> initial = const [],
    Iterable<Person> people = const [],
    Iterable<Payment> payments = const [],
    DateTime Function()? clock,
    String Function()? localTimeZone,
  }) : _rules = RepositoryRules(deviceId: deviceId, clock: clock, localTimeZone: localTimeZone) {
    for (final r in initial) {
      _items[r.id] = r;
    }
    for (final p in people) {
      _people[p.id] = p;
    }
    for (final p in payments) {
      _payments[p.id] = p;
    }
  }

  final RepositoryRules _rules;
  final Map<String, Reminder> _items = {};
  final Map<String, Person> _people = {};
  final Map<String, Payment> _payments = {};
  final Map<String, String> _settings = {};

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
    var r = _rules.prepareForSave(reminder);
    _items[r.id] = r;
    if (!r.deleted && _rules.paymentCompletes(r, balanceCents(r, _paymentsOf(r.id)))) {
      _complete(r);
      r = _items[r.id]!;
    }
    _notify();
    return r;
  }

  @override
  Future<void> delete(String id) async {
    _checkOpen();
    final r = _items[id];
    if (r == null || r.deleted) return;
    _items[id] = _rules.tombstone(r);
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
      _payments[p.id] = p;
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
      _items[id] = _rules.reopen(r);
      // Quita el pago con el que "Hecho" saldó la deuda.
      for (final p in _paymentsOf(id).toList()) {
        if (p.fromComplete) _payments[p.id] = _rules.tombstonePayment(p);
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
    _people[p.id] = p;
    _notify();
    return p;
  }

  @override
  Future<void> deletePerson(String id) async {
    _checkOpen();
    final p = _people[id];
    if (p == null || p.deleted) return;
    _people[id] = _rules.tombstonePerson(p);
    for (final r in _items.values.toList()) {
      if (r.personId == id && !r.deleted) _items[r.id] = _rules.unlinkPerson(r);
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
    _payments[p.id] = p;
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
    _payments[id] = _rules.tombstonePayment(p);
    if (r != null && _rules.paymentReopens(r, before, balanceCents(r, _paymentsOf(r.id)))) {
      _items[r.id] = _rules.reopen(r);
      // Los pagos que quedan ya no son "de Hecho": un "Deshacer" posterior no los toca.
      for (final q in _paymentsOf(r.id).toList()) {
        if (q.fromComplete) _payments[q.id] = _rules.releaseSettlement(q);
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

  // ---- Interno ----

  /// Marca hecho y crea el siguiente si se repite (lo devuelve), salvo que ya
  /// haya uno vivo creado por un "Hecho" anterior de [r].
  Reminder? _complete(Reminder r) {
    final hasLiveNext =
        _spawnedFrom.entries.any((e) => e.value == r.id && !(_items[e.key]?.deleted ?? true));
    final c = _rules.completion(r, hasLiveNext: hasLiveNext);
    _items[r.id] = c.done;
    final next = c.next;
    if (next != null) {
      _items[next.id] = next;
      _spawnedFrom[next.id] = r.id;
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
      _items[nextId] = _rules.tombstone(next);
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
