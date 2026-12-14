// Repositorio falso propio de las pruebas de la UI (no depende de lib/data).
import 'dart:async';

import 'package:remi/domain/models.dart';
import 'package:remi/domain/recurrence.dart';
import 'package:remi/domain/repository.dart';

class FakeReminderRepository implements ReminderRepository {
  FakeReminderRepository([Iterable<Reminder> initial = const []]) {
    for (final r in initial) {
      _items[r.id] = r;
    }
  }

  final Map<String, Reminder> _items = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  int _next = 0;

  /// Registro de llamadas, para comprobar qué hizo la UI.
  final List<String> calls = [];

  /// Si es true, `save` falla (para probar los mensajes de error).
  bool failSaves = false;

  /// Si no es null, `save` espera a que se complete (para probar un bloqueo
  /// que llega mientras se guarda).
  Completer<void>? holdSaves;

  List<Reminder> get items => _items.values.toList();

  Reminder? item(String id) => _items[id];

  List<Reminder> _sorted(bool Function(Reminder) keep) =>
      _items.values.where(keep).toList()..sort((a, b) => a.due.compareTo(b.due));

  Stream<List<Reminder>> _watch(bool Function(Reminder) keep) {
    late final StreamController<List<Reminder>> out;
    StreamSubscription<void>? sub;
    out = StreamController<List<Reminder>>(
      onListen: () {
        out.add(_sorted(keep));
        sub = _changes.stream.listen((_) => out.add(_sorted(keep)));
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  void _changed() => _changes.add(null);

  @override
  Stream<List<Reminder>> watchAll() => _watch((r) => !r.deleted);

  @override
  Stream<List<Reminder>> watchActive() => _watch((r) => r.isActive);

  @override
  Future<Reminder?> byId(String id) async {
    final r = _items[id];
    return r == null || r.deleted ? null : r;
  }

  @override
  Future<Reminder> save(Reminder reminder) async {
    calls.add('save:${reminder.id}');
    final hold = holdSaves;
    if (hold != null) await hold.future;
    if (failSaves) throw StateError('falla de prueba');
    final saved = reminder.copyWith(updatedAt: DateTime.utc(2026, 12, 12), originDevice: 'prueba');
    _items[saved.id] = saved;
    _changed();
    return saved;
  }

  @override
  Future<void> delete(String id) async {
    calls.add('delete:$id');
    final r = _items[id];
    if (r == null) return;
    _items[id] = r.copyWith(deleted: true);
    _changed();
  }

  @override
  Future<Reminder?> complete(String id) async {
    calls.add('complete:$id');
    final r = _items[id];
    if (r == null) return null;
    _items[id] = r.copyWith(status: ReminderStatus.hecho);
    Reminder? created;
    // Como el repositorio real: el siguiente sale del ancla si se pospuso.
    final nextDue = nextSeriesDue(r);
    if (nextDue != null) {
      created = r.copyWith(
        id: '$id-sig${_next++}',
        due: nextDue,
        allDay: r.seriesAllDay,
        clearAnchor: true,
        status: ReminderStatus.activo,
      );
      _items[created.id] = created;
    }
    _changed();
    return created;
  }

  @override
  Future<void> undoComplete(String id, {String? createdNextId}) async {
    calls.add('undoComplete:$id:${createdNextId ?? '-'}');
    final r = _items[id];
    if (r != null) _items[id] = r.copyWith(status: ReminderStatus.activo);
    if (createdNextId != null) _items.remove(createdNextId);
    _changed();
  }

  @override
  Future<void> close() async {
    await _changes.close();
  }
}
