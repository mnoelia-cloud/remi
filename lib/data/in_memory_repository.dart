import 'dart:async';

import '../domain/models.dart';
import 'repository_rules.dart';

/// Repositorio en memoria, con la misma conducta que [DriftReminderRepository]
/// (borrado lógico, `updatedAt`/`originDevice`, "Hecho" que crea el siguiente y
/// "Deshacer"). Sirve para pruebas, para la maqueta y para la UI sin base.
class InMemoryReminderRepository implements ReminderStore {
  InMemoryReminderRepository({
    String deviceId = 'memoria',
    Iterable<Reminder> initial = const [],
    DateTime Function()? clock,
  }) : _rules = RepositoryRules(deviceId: deviceId, clock: clock) {
    for (final r in initial) {
      _items[r.id] = r;
    }
  }

  final RepositoryRules _rules;
  final Map<String, Reminder> _items = {};

  /// id del creado por "Hecho" → id del que se completó.
  final Map<String, String> _spawnedFrom = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();

  @override
  Stream<List<Reminder>> watchAll() => _watch((r) => !r.deleted);

  @override
  Stream<List<Reminder>> watchActive() => _watch((r) => r.isActive);

  @override
  Future<List<Reminder>> allIncludingDeleted() async => _snapshot((_) => true);

  @override
  Future<Reminder?> byId(String id) async {
    final r = _items[id];
    return (r == null || r.deleted) ? null : r;
  }

  @override
  Future<Reminder> save(Reminder reminder) async {
    _checkOpen();
    final r = _rules.prepareForSave(reminder);
    _items[r.id] = r;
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
    _items[id] = _rules.markDone(r);
    final next = _rules.nextAfterComplete(r);
    if (next != null) {
      _items[next.id] = next;
      _spawnedFrom[next.id] = id;
    }
    _notify();
    return next;
  }

  @override
  Future<void> undoComplete(String id, {String? createdNextId}) async {
    _checkOpen();
    final r = _items[id];
    if (r == null || r.deleted) return;
    final wasDone = r.status == ReminderStatus.hecho;
    if (wasDone) _items[id] = _rules.reopen(r);
    // Solo se borra lo que creó "Hecho" en este recordatorio.
    final candidates = createdNextId != null
        ? [createdNextId]
        : (wasDone
            ? [
                for (final e in _spawnedFrom.entries)
                  if (e.value == id && (_items[e.key]?.isActive ?? false)) e.key,
              ]
            : const <String>[]);
    for (final nextId in candidates) {
      final next = _items[nextId];
      if (next != null && !next.deleted && _spawnedFrom[nextId] == id) {
        _items[nextId] = _rules.tombstone(next);
      }
    }
    _notify();
  }

  @override
  Future<void> close() async {
    if (!_changes.isClosed) await _changes.close();
  }

  Stream<List<Reminder>> _watch(bool Function(Reminder) where) {
    return Stream<List<Reminder>>.multi((controller) {
      controller.add(_snapshot(where));
      if (_changes.isClosed) {
        controller.close();
        return;
      }
      final sub = _changes.stream.listen(
        (_) => controller.add(_snapshot(where)),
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
