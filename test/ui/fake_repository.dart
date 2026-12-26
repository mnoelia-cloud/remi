// Repositorio falso propio de las pruebas de la UI (no depende de lib/data).
// También guarda personas, pagos y ajustes, con las reglas de la fase 2:
// completar una deuda con saldo registra un pago "Pagado" por el resto, y un
// pago que deja el saldo en cero completa la deuda.
import 'dart:async';
import 'dart:typed_data';

import 'package:remi/domain/doses.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/domain/recurrence.dart';
import 'package:remi/domain/repository.dart';

class FakeReminderRepository
    implements BatchReminderRepository, MoneyRepository, SettingsStore, MedicineRepository, AttachmentRepository {
  FakeReminderRepository([
    Iterable<Reminder> initial = const [],
    Iterable<Person> people = const [],
    Iterable<Payment> payments = const [],
  ]) {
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

  final Map<String, Person> _people = {};
  final Map<String, Payment> _payments = {};

  /// Ajustes guardados (SettingsStore).
  final Map<String, String> settings = {};

  /// Si no es null, `readSetting` espera a que se complete (lectura lenta).
  Completer<void>? holdSettings;

  /// Si es true, `readSetting` falla.
  bool failSettings = false;

  /// Pagos que completaron su deuda (para reactivarla si se borran).
  final Set<String> _completedBy = {};

  /// Pago "Pagado" que registró `complete` en cada deuda (para `undoComplete`).
  final Map<String, String> _autoPayment = {};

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

  Stream<List<T>> _watchList<T>(List<T> Function() read) {
    late final StreamController<List<T>> out;
    StreamSubscription<void>? sub;
    out = StreamController<List<T>>(
      onListen: () {
        out.add(read());
        sub = _changes.stream.listen((_) => out.add(read()));
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  List<Person> get people => [for (final p in _people.values) if (!p.deleted) p];

  List<Payment> get payments => [for (final p in _payments.values) if (!p.deleted) p];

  List<Payment> _paymentsOf(String reminderId) =>
      [for (final p in payments) if (p.reminderId == reminderId) p]..sort((a, b) => a.date.compareTo(b.date));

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

  /// Todos o ninguno, con un solo aviso al final.
  @override
  Future<List<Reminder>> saveAll(List<Reminder> reminders) async {
    calls.add('saveAll:${reminders.length}');
    final hold = holdSaves;
    if (hold != null) await hold.future;
    if (failSaves) throw StateError('falla de prueba');
    final saved = [
      for (final r in reminders) r.copyWith(updatedAt: DateTime.utc(2026, 12, 12), originDevice: 'prueba'),
    ];
    for (final r in saved) {
      _items[r.id] = r;
    }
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
    // Deuda con saldo: se registra un pago por el resto.
    if (r.type.isDebt && r.isActive) {
      final left = balanceCents(r, _paymentsOf(id));
      if (left > 0) {
        final p = Payment(id: 'pago-auto-${_next++}', reminderId: id, amountCents: left, date: DateTime(2026, 12, 12, 8), note: 'Pagado');
        _payments[p.id] = p;
        _autoPayment[id] = p.id;
      }
    }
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
    final auto = _autoPayment.remove(id);
    if (auto != null) _payments.remove(auto);
    _changed();
  }

  // ---- MoneyRepository ----

  @override
  Stream<List<Person>> watchPeople() =>
      _watchList(() => people..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));

  @override
  Future<Person?> personById(String id) async {
    final p = _people[id];
    return p == null || p.deleted ? null : p;
  }

  @override
  Future<Person> savePerson(Person person) async {
    calls.add('savePerson:${person.id}');
    if (failSaves) throw StateError('falla de prueba');
    _people[person.id] = person;
    _changed();
    return person;
  }

  @override
  Future<void> deletePerson(String id) async {
    calls.add('deletePerson:$id');
    final p = _people[id];
    if (p == null) return;
    _people[id] = p.copyWith(deleted: true);
    for (final r in _items.values.toList()) {
      if (r.personId == id) _items[r.id] = _withoutPerson(r);
    }
    _changed();
  }

  Reminder _withoutPerson(Reminder r) => r.copyWith(clearPerson: true);

  @override
  Stream<List<Payment>> watchPayments({String? reminderId}) => _watchList(
    () => reminderId == null
        ? (payments..sort((a, b) => a.date.compareTo(b.date)))
        : _paymentsOf(reminderId),
  );

  @override
  Future<PaymentResult> addPayment(Payment payment) async {
    calls.add('addPayment:${payment.reminderId}:${payment.amountCents}');
    if (failSaves) throw StateError('falla de prueba');
    _payments[payment.id] = payment;
    var completed = false;
    final r = _items[payment.reminderId];
    if (r != null && r.isActive && r.type.isDebt && balanceCents(r, _paymentsOf(r.id)) == 0) {
      _items[r.id] = r.copyWith(status: ReminderStatus.hecho);
      _completedBy.add(payment.id);
      completed = true;
    }
    _changed();
    return PaymentResult(payment: payment, completed: completed);
  }

  @override
  Future<void> deletePayment(String id) async {
    calls.add('deletePayment:$id');
    final p = _payments[id];
    if (p == null) return;
    _payments[id] = p.copyWith(deleted: true);
    if (_completedBy.remove(id)) {
      final r = _items[p.reminderId];
      if (r != null) _items[r.id] = r.copyWith(status: ReminderStatus.activo);
    }
    _changed();
  }

  // ---- Medicinas (fase 5), con las reglas básicas del repositorio real ----

  /// Hora de las anotaciones (la de las pruebas).
  DateTime Function() clock = () => DateTime(2026, 12, 12, 8);

  final Map<String, DoseEntry> doses = {};
  final Map<String, Reminder> _beforeDose = {};

  List<DoseEntry> _dosesOf(String? id) =>
      [for (final d in doses.values) if (!d.deleted && (id == null || d.reminderId == id)) d]
        ..sort((a, b) => a.at.compareTo(b.at));

  @override
  Stream<List<DoseEntry>> watchDoses({String? reminderId}) => _watchList(() => _dosesOf(reminderId));

  DoseEntry? _record(String id, DoseKind kind, DateTime? at) {
    final r = _items[id];
    if (r == null || r.deleted) return null;
    final slot = at ?? pendingDoseSlot(r, clock());
    final key = doseId(id, slot);
    final old = doses[key];
    if (old != null && !old.deleted && old.kind == kind) return null;
    final entry = DoseEntry(
      id: key,
      reminderId: id,
      at: slot,
      kind: kind,
      units: kind == DoseKind.tomada ? r.doseUnits : 0,
      updatedAt: clock(),
    );
    doses[key] = entry;
    if (r.isActive && !slot.isBefore(r.seriesDue)) {
      _beforeDose[key] = r;
      final next = nextDoseAfter(r, slot);
      _items[id] = r.copyWith(
        due: next ?? slot,
        clearAnchor: true,
        status: next == null ? ReminderStatus.hecho : null,
      );
    }
    _changed();
    return entry;
  }

  @override
  Future<DoseEntry?> takeDose(String reminderId, {DateTime? at}) async {
    calls.add('takeDose:$reminderId');
    if (failSaves) throw StateError('falla de prueba');
    return _record(reminderId, DoseKind.tomada, at);
  }

  @override
  Future<DoseEntry?> skipDose(String reminderId, {DateTime? at}) async {
    calls.add('skipDose:$reminderId');
    return _record(reminderId, DoseKind.salteada, at);
  }

  @override
  Future<void> undoDose(String doseId) async {
    calls.add('undoDose:$doseId');
    final d = doses[doseId];
    if (d == null) return;
    doses[doseId] = d.copyWith(deleted: true);
    final before = _beforeDose.remove(doseId);
    if (before != null) _items[before.id] = before;
    _changed();
  }

  int _stockSeq = 0;

  DoseEntry _stock(String id, DoseKind kind, int units) {
    final e = DoseEntry(
      id: 'stock-${_stockSeq++}',
      reminderId: id,
      at: clock(),
      kind: kind,
      units: units,
      updatedAt: clock(),
    );
    doses[e.id] = e;
    _changed();
    return e;
  }

  @override
  Future<DoseEntry> addStock(String reminderId, int units) async {
    calls.add('addStock:$reminderId:$units');
    return _stock(reminderId, DoseKind.carga, units);
  }

  @override
  Future<DoseEntry> setStock(String reminderId, int units) async {
    calls.add('setStock:$reminderId:$units');
    return _stock(reminderId, DoseKind.ajuste, units - (stockRemaining(reminderId, _dosesOf(reminderId)) ?? 0));
  }

  // ---- Fotos (fase 5) ----

  final Map<String, Attachment> photos = {};
  int _photoSeq = 0;

  List<Attachment> _photosOf(String? id) =>
      [for (final a in photos.values) if (!a.deleted && (id == null || a.reminderId == id)) a];

  @override
  Stream<List<Attachment>> watchAttachments({String? reminderId}) => _watchList(() => _photosOf(reminderId));

  @override
  Future<Attachment> addAttachment({
    required String reminderId,
    required List<int> bytes,
    String mime = 'image/jpeg',
  }) async {
    calls.add('addAttachment:$reminderId:${bytes.length}');
    if (_photosOf(reminderId).length >= kMaxPhotosPerReminder || bytes.length > kMaxPhotoBytes) {
      throw ArgumentError('foto no válida');
    }
    final a = Attachment(
      id: 'foto-${_photoSeq++}',
      reminderId: reminderId,
      mime: mime,
      bytes: Uint8List.fromList(bytes),
      createdAt: clock(),
    );
    photos[a.id] = a;
    _changed();
    return a;
  }

  @override
  Future<void> deleteAttachment(String id) async {
    calls.add('deleteAttachment:$id');
    final a = photos[id];
    if (a == null) return;
    photos[id] = a.copyWith(deleted: true, bytes: Uint8List(0));
    _changed();
  }

  // ---- SettingsStore ----

  @override
  Future<String?> readSetting(String key) async {
    // El valor es el de cuando se pidió (la lectura ya salió, solo tarda).
    final value = settings[key];
    final hold = holdSettings;
    if (hold != null) await hold.future;
    if (failSettings) throw StateError('falla de prueba');
    return value;
  }

  @override
  Future<void> writeSetting(String key, String value) async {
    calls.add('setting:$key=$value');
    settings[key] = value;
  }

  @override
  Future<void> close() async {
    await _changes.close();
  }
}
