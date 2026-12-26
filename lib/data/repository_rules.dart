import 'dart:typed_data';

import '../domain/doses.dart';
import '../domain/models.dart';
import '../domain/money.dart';
import '../domain/recurrence.dart';
import '../domain/repository.dart';
import 'ids.dart';
import 'sync_store.dart';
import 'wall_clock.dart';

/// Lo que la sincronización (fase 3) necesita además de [ReminderRepository]:
/// ver también los borrados (lápidas) para no revivirlos.
abstract interface class ReminderStore implements ReminderRepository {
  /// Todos, incluidos los borrados, ordenados por vencimiento.
  Future<List<Reminder>> allIncludingDeleted();
}

/// El repositorio completo de un dispositivo: recordatorios, dinero (personas
/// y pagos), medicinas, fotos y preferencias locales. Lo implementan [DriftReminderRepository]
/// (la base cifrada) e [InMemoryReminderRepository].
abstract interface class RemiStore
    implements
        ReminderStore,
        MoneyRepository,
        SettingsStore,
        SyncStore,
        MedicineRepository,
        AttachmentRepository {
  /// Todas las personas, incluidas las borradas (para la sincronización).
  Future<List<Person>> allPeopleIncludingDeleted();

  /// Todos los pagos, incluidos los borrados (para la sincronización).
  Future<List<Payment>> allPaymentsIncludingDeleted();
}

/// Nota del pago que registra "Hecho" en una deuda con saldo.
const String kSettlementNote = 'Pagado';

/// Reglas que comparten [DriftReminderRepository] e [InMemoryReminderRepository]
/// para que se comporten igual: sellos de cambio, "Hecho" que crea el siguiente,
/// pagos que completan o reabren deudas y normalización de fechas.
class RepositoryRules {
  RepositoryRules({required this.deviceId, DateTime Function()? clock, this.localTimeZone})
      : clock = clock ?? DateTime.now;

  /// Dispositivo que hace los cambios (`originDevice`).
  final String deviceId;

  /// Reloj (inyectable en pruebas).
  final DateTime Function() clock;

  /// Zona IANA de este dispositivo (p. ej. "America/Argentina/Buenos_Aires")
  /// para completar [Reminder.timeZone] cuando llega vacío. Null: se deja vacío.
  final String Function()? localTimeZone;

  /// `updatedAt`: ahora, en UTC y con milisegundos (lo que guarda la base).
  DateTime stamp() => utcMillis(clock().millisecondsSinceEpoch);

  /// La zona de [localTimeZone], o null si no hay, está vacía o falla.
  String? zone() {
    final f = localTimeZone;
    if (f == null) return null;
    try {
      final z = f().trim();
      return z.isEmpty ? null : z;
    } catch (_) {
      return null;
    }
  }

  /// Lo que se guarda en [ReminderRepository.save]: id nuevo si viene vacío,
  /// fechas en hora local de pared, la zona de este dispositivo si no tiene,
  /// `updatedAt` y `originDevice`. El ancla de posponer ([Reminder.anchorDue])
  /// se guarda tal cual la trae [r]; una zona ya puesta no se cambia.
  Reminder prepareForSave(Reminder r) {
    final until = r.repeat.until;
    final anchor = r.anchorDue;
    final times = normalizeDoseTimes(r.doseTimes);
    final lent = r.lentOn;
    var due = normalizeWallClock(r.due);
    var allDay = r.allDay;
    if (r.type == ReminderType.medicina && times.isNotEmpty && anchor == null) {
      due = _snapToDose(r.copyWith(doseTimes: times), due);
      allDay = false;
    }
    return r.copyWith(
      id: r.id.isEmpty ? newId() : null,
      timeZone: r.timeZone.isEmpty ? zone() : null,
      due: due,
      allDay: allDay,
      doseTimes: times,
      doseUnits: r.doseUnits < 1 ? 1 : r.doseUnits,
      stockWarnDays: r.stockWarnDays < 0 ? 0 : r.stockWarnDays,
      lentOn: lent == null ? null : DateTime(lent.year, lent.month, lent.day),
      anchorDue: anchor == null ? null : normalizeWallClock(anchor),
      repeat: until == null
          ? null
          : RepeatRule(
              freq: r.repeat.freq,
              interval: r.repeat.interval,
              weekdays: r.repeat.weekdays,
              dayOfMonth: r.repeat.dayOfMonth,
              until: normalizeWallClock(until),
            ),
      updatedAt: stamp(),
      originDevice: deviceId,
    );
  }

  /// [due] puesto en un horario de toma: igual si ya lo es; si no, la primera
  /// toma que le sigue (o la última del día si no hay ninguna).
  DateTime _snapToDose(Reminder r, DateTime due) {
    final minute = due.hour * 60 + due.minute;
    DateTime at(int m) => DateTime(due.year, due.month, due.day, m ~/ 60, m % 60);
    if (r.doseTimes.contains(minute)) return at(minute);
    return nextDoseAfter(r.copyWith(due: due, clearAnchor: true), due) ?? at(r.doseTimes.last);
  }

  /// [r] como hecho. Con [at], ese sello (el mismo que el del siguiente: ver
  /// [completion]).
  Reminder markDone(Reminder r, {DateTime? at}) => r.copyWith(
        status: ReminderStatus.hecho,
        updatedAt: at ?? stamp(),
        originDevice: deviceId,
      );

  /// "Hecho" en [r]: la versión hecha y el siguiente si se repite, los dos con
  /// el **mismo** `updatedAt`. Así, al reabrir [r], el siguiente que sigue con
  /// ese sello no se tocó desde que se creó ([nextUntouched]). Con
  /// [hasLiveNext] (ya hay uno vivo creado por un "Hecho" anterior de [r]) no
  /// se crea otro.
  ({Reminder done, Reminder? next}) completion(Reminder r, {bool hasLiveNext = false}) {
    final at = stamp();
    return (done: markDone(r, at: at), next: hasLiveNext ? null : nextAfterComplete(r, at: at));
  }

  /// Al reabrir [parent] (hecho), lo que creó su "Hecho" se borra solo si nadie
  /// lo tocó: sigue activo, no tiene pagos vivos y su `updatedAt` es el mismo
  /// que el de [parent] al completarse (se crearon juntos en [completion] y
  /// ninguno cambió). Si lo editaron, pospusieron, completaron o le pagaron,
  /// se deja.
  bool nextUntouched(Reminder parent, Reminder next, Iterable<Payment> nextPayments) =>
      next.isActive &&
      next.updatedAt == parent.updatedAt &&
      !nextPayments.any((p) => p.reminderId == next.id && !p.deleted);

  Reminder reopen(Reminder r) => r.copyWith(
        status: ReminderStatus.activo,
        updatedAt: stamp(),
        originDevice: deviceId,
      );

  /// Borrado lógico: queda como lápida para que la sincronización no lo reviva.
  /// Se vacían los campos de contenido (título, notas, monto, persona): la lápida
  /// viaja y queda en los respaldos sin datos personales. "Deshacer" guarda de
  /// nuevo el recordatorio que tiene quien llama.
  Reminder tombstone(Reminder r) => r.copyWith(
        deleted: true,
        title: '',
        notes: '',
        clearAmount: true,
        clearPerson: true,
        doseTimes: const [],
        clearLentOn: true,
        updatedAt: stamp(),
        originDevice: deviceId,
      );

  /// El recordatorio que crea "Hecho" en [done] si se repite, o null.
  ///
  /// - La regla se guarda con `dayOfMonth` fijo ([pinDayOfMonth]) para no perder
  ///   el 29, 30 o 31 después de un mes corto.
  /// - Dinero (deudas y facturas): el siguiente vencimiento en orden, aunque ya
  ///   haya pasado; no se saltea ninguna factura.
  /// - Lo demás (tareas, medicinas, fechas…): se saltean los vencimientos de días
  ///   anteriores a hoy; una medicina diaria atrasada sigue desde hoy.
  /// - Si [done] se pospuso, el siguiente sale del ancla ([Reminder.seriesDue]),
  ///   con su hora y su "todo el día" originales, y nace sin ancla.
  Reminder? nextAfterComplete(Reminder done, {DateTime? at}) {
    if (!done.repeat.repeats) return null;
    final anchor = done.seriesDue;
    final rule = pinDayOfMonth(done.repeat, anchor);
    var next = nextOccurrence(rule, anchor);
    if (!done.type.hasAmount) {
      final now = clock();
      final today = DateTime(now.year, now.month, now.day);
      for (var i = 0; next != null && next.isBefore(today) && i < 100000; i++) {
        next = nextOccurrence(rule, next);
      }
    }
    if (next == null) return null;
    return done.copyWith(
      id: newId(),
      timeZone: done.timeZone.isEmpty ? zone() : null,
      due: normalizeWallClock(next),
      allDay: done.seriesAllDay,
      clearAnchor: true,
      repeat: rule,
      status: ReminderStatus.activo,
      deleted: false,
      updatedAt: at ?? stamp(),
      originDevice: deviceId,
    );
  }

  // ---- Medicinas (fase 5) ----

  /// "Tomada" o "Saltear" en la medicina [r]. [doses]: sus anotaciones vivas.
  /// Devuelve lo que hay que guardar (cada parte puede ser null).
  ({DoseEntry? entry, Reminder? reminder}) recordDose(
    Reminder r,
    DoseKind kind,
    List<DoseEntry> doses, {
    DateTime? at,
  }) {
    const nothing = (entry: null, reminder: null);
    if (r.deleted || r.type != ReminderType.medicina || (at == null && !r.isActive)) return nothing;
    final now = clock();
    var slot = at == null ? pendingDoseSlot(r, now) : normalizeWallClock(at);
    // Un aviso de una pospuesta puede traer la hora pospuesta: es la toma del
    // ancla, todavía pendiente o ya anotada. Nunca si esa hora es la de otra toma.
    if (at != null && !isScheduledDoseSlot(r, slot)) {
      if (r.isPostponed && slot == r.due) {
        slot = r.seriesDue;
      } else {
        final logged = doses
            .where((d) => !d.deleted && d.prevAnchorDue != null && d.prevDue == slot)
            .firstOrNull;
        if (logged != null) slot = logged.at;
      }
    }
    final id = doseId(r.id, slot);
    final existing = doses.where((d) => d.id == id && !d.deleted).firstOrNull;
    final advances = r.isActive && !slot.isBefore(r.seriesDue);
    final recorded = {for (final d in doses) if (!d.deleted) d.id, id};
    if (existing != null && existing.kind == kind) {
      return (entry: null, reminder: slot == r.seriesDue && r.isActive ? _advance(r, slot, recorded) : null);
    }
    final units = kind == DoseKind.tomada ? r.doseUnits : 0;
    final entry = existing != null && !advances
        ? existing.copyWith(kind: kind, units: units, updatedAt: stamp(), originDevice: deviceId)
        : DoseEntry(
            id: id,
            reminderId: r.id,
            at: slot,
            kind: kind,
            units: units,
            updatedAt: stamp(),
            originDevice: deviceId,
            prevDue: advances ? r.due : null,
            prevAllDay: advances && r.allDay,
            prevAnchorDue: advances ? r.anchorDue : null,
            prevAnchorAllDay: advances && r.anchorAllDay,
          );
    return (entry: entry, reminder: advances ? _advance(r, slot, recorded) : null);
  }

  /// [r] con `due` en la toma que sigue a [slot] (salteando días anteriores a
  /// hoy y tomas ya anotadas), o hecha si no queda ninguna.
  Reminder _advance(Reminder r, DateTime slot, Set<String> recorded) {
    final now = clock();
    final today = DateTime(now.year, now.month, now.day);
    var next = nextDoseAfter(r, slot);
    for (var i = 0;
        next != null && (next.isBefore(today) || recorded.contains(doseId(r.id, next))) && i < 100000;
        i++) {
      next = nextDoseAfter(r, next);
    }
    return r.copyWith(
      due: normalizeWallClock(next ?? slot),
      allDay: !usesDoseTimes(r) && r.seriesAllDay,
      clearAnchor: true,
      repeat: pinDayOfMonth(r.repeat, r.seriesDue),
      status: next == null ? ReminderStatus.hecho : null,
      updatedAt: stamp(),
      originDevice: deviceId,
    );
  }

  /// Tras fusionar con otro equipo: si la toma pendiente de [r] ya está anotada,
  /// `due` avanza. Devuelve null si ya está bien.
  Reminder? reconcileDoses(Reminder r, List<DoseEntry> doses) {
    if (!r.isActive || r.type != ReminderType.medicina) return null;
    final recorded = {for (final d in doses) if (!d.deleted) d.id};
    if (!recorded.contains(doseId(r.id, r.seriesDue))) return null;
    return _advance(r, r.seriesDue, recorded);
  }

  /// Se anotó hace poco (ventana de "Deshacer").
  bool _recent(DoseEntry d) {
    final at = d.updatedAt;
    return at != null && clock().difference(at) <= const Duration(hours: 24);
  }

  /// El recordatorio como estaba antes de [d], o null si no hay que moverlo.
  Reminder? restoreBeforeDose(Reminder r, DoseEntry d) {
    final prev = d.prevDue;
    if (prev == null || r.deleted || !_recent(d)) return null;
    final anchor = d.prevAnchorDue;
    return r.copyWith(
      status: ReminderStatus.activo,
      due: prev,
      allDay: d.prevAllDay,
      clearAnchor: anchor == null,
      anchorDue: anchor,
      anchorAllDay: anchor == null ? null : d.prevAnchorAllDay,
      updatedAt: stamp(),
      originDevice: deviceId,
    );
  }

  /// La anotación que revierte `undoComplete` en una medicina: la última que
  /// movió `due` en las últimas 24 horas, o null.
  DoseEntry? lastDose(Iterable<DoseEntry> doses) {
    DoseEntry? last;
    for (final d in doses) {
      if (d.deleted || d.prevDue == null || !_recent(d)) continue;
      if (last == null) {
        last = d;
        continue;
      }
      final c = d.updatedAt!.compareTo(last.updatedAt!);
      if (c > 0 || (c == 0 && d.at.isAfter(last.at))) last = d;
    }
    return last;
  }

  /// Un movimiento de stock ([units] es la diferencia).
  DoseEntry stockEntry(Reminder r, DoseKind kind, int units) => DoseEntry(
        id: newId(),
        reminderId: r.id,
        at: normalizeWallClock(clock()),
        kind: kind,
        units: units,
        updatedAt: stamp(),
        originDevice: deviceId,
      );

  DoseEntry tombstoneDose(DoseEntry d) => d.copyWith(
        deleted: true,
        units: 0,
        clearPrevious: true,
        updatedAt: stamp(),
        originDevice: deviceId,
      );

  /// Anotación o foto guardada de nuevo al deshacer el borrado de su recordatorio.
  DoseEntry reviveDose(DoseEntry d) =>
      d.copyWith(deleted: false, updatedAt: stamp(), originDevice: deviceId);

  // ---- Fotos (fase 5) ----

  /// Valida y arma una foto nueva. [alive]: cuántas tiene ya el recordatorio.
  Attachment prepareAttachment(String reminderId, List<int> bytes, String mime, int alive) {
    if (bytes.isEmpty || bytes.length > kMaxPhotoBytes) {
      throw ArgumentError('La foto está vacía o es demasiado grande.');
    }
    if (!mime.startsWith('image/') || mime.length > 64) {
      throw ArgumentError('Solo se guardan imágenes.');
    }
    if (alive >= kMaxPhotosPerReminder) {
      throw ArgumentError('Como máximo $kMaxPhotosPerReminder fotos.');
    }
    final at = stamp();
    return Attachment(
      id: newId(),
      reminderId: reminderId,
      mime: mime,
      bytes: Uint8List.fromList(bytes),
      createdAt: at,
      updatedAt: at,
      originDevice: deviceId,
    );
  }

  Attachment tombstoneAttachment(Attachment a) => a.copyWith(
        deleted: true,
        mime: '',
        bytes: Uint8List(0),
        updatedAt: stamp(),
        originDevice: deviceId,
      );

  Attachment reviveAttachment(Attachment a) =>
      a.copyWith(deleted: false, updatedAt: stamp(), originDevice: deviceId);

  // ---- Dinero (fase 2) ----

  /// Lo que se guarda en [MoneyRepository.savePerson]: id nuevo si viene vacío,
  /// nombre y teléfono sin espacios de más y sellos. El nombre es obligatorio.
  Person preparePerson(Person p) {
    final name = p.name.trim();
    if (name.isEmpty) throw ArgumentError('La persona necesita un nombre.');
    return p.copyWith(
      id: p.id.isEmpty ? newId() : null,
      name: name,
      phone: p.phone.trim(),
      updatedAt: stamp(),
      originDevice: deviceId,
      deleted: false,
    );
  }

  Person tombstonePerson(Person p) => p.copyWith(
      deleted: true, name: '', phone: '', notes: '', updatedAt: stamp(), originDevice: deviceId);

  /// Una deuda (o lo que sea) que nombraba a una persona borrada.
  Reminder unlinkPerson(Reminder r) =>
      r.copyWith(clearPerson: true, updatedAt: stamp(), originDevice: deviceId);

  /// Lo que se guarda en [MoneyRepository.addPayment]: id nuevo si viene
  /// vacío, fecha en hora local de pared y sellos. El monto debe ser positivo.
  Payment preparePayment(Payment p) {
    if (p.amountCents <= 0) throw ArgumentError('El pago debe ser mayor que cero.');
    return p.copyWith(
      id: p.id.isEmpty ? newId() : null,
      date: normalizeWallClock(p.date),
      updatedAt: stamp(),
      originDevice: deviceId,
      deleted: false,
    );
  }

  Payment tombstonePayment(Payment p) =>
      p.copyWith(deleted: true, amountCents: 0, note: '', updatedAt: stamp(), originDevice: deviceId);

  /// El pago que registra "Hecho" en una deuda a la que le faltan [cents].
  Payment settlement(Reminder debt, int cents) => Payment(
        id: newId(),
        reminderId: debt.id,
        amountCents: cents,
        date: normalizeWallClock(clock()),
        note: kSettlementNote,
        updatedAt: stamp(),
        originDevice: deviceId,
        fromComplete: true,
      );

  /// Un pago que deja de ser "de Hecho" (la deuda se reabrió al borrar otro
  /// pago): un "Deshacer" posterior ya no lo quita. Se sella para sincronizar.
  Payment releaseSettlement(Payment p) =>
      p.copyWith(fromComplete: false, updatedAt: stamp(), originDevice: deviceId);

  /// "Hecho" en [r] debe saldar primero este monto (0: nada). Solo deudas
  /// activas con saldo; las facturas no registran pagos.
  int settlementCents(Reminder r, Iterable<Payment> payments) =>
      isDebt(r) && r.isActive ? balanceCents(r, payments) : 0;

  /// Una deuda activa con monto queda saldada con [balance] en cero: un pago
  /// que la salda, o guardarla con un monto que ya está pagado, la completa
  /// (sin agregar pagos). Una hecha no se reactiva sola al subirle el monto.
  bool paymentCompletes(Reminder r, int balance) =>
      isDebt(r) && r.isActive && (r.amountCents ?? 0) > 0 && balance == 0;

  /// Tras fusionar con otro dispositivo, el saldo manda sobre el estado de la
  /// deuda [r] (con [balance] ya calculado): una activa con monto y saldo cero
  /// queda hecha; una hecha con saldo vuelve a activa solo si cambiaron sus pagos
  /// ([paymentsChanged]; subirle el monto a una hecha no la reabre, igual que al
  /// guardar). Devuelve la deuda corregida y sellada, o null si ya está bien.
  Reminder? reconcileWithBalance(Reminder r, int balance, {required bool paymentsChanged}) {
    if (!isDebt(r) || r.deleted || (r.amountCents ?? 0) <= 0) return null;
    if (r.status == ReminderStatus.activo && balance == 0) return markDone(r);
    if (r.status == ReminderStatus.hecho && balance > 0 && paymentsChanged) return reopen(r);
    return null;
  }

  /// Borrar un pago reabre la deuda [r] si estaba hecha y saldada, y deja de estarlo.
  bool paymentReopens(Reminder r, int balanceBefore, int balanceAfter) =>
      isDebt(r) &&
      !r.deleted &&
      r.status == ReminderStatus.hecho &&
      (r.amountCents ?? 0) > 0 &&
      balanceBefore == 0 &&
      balanceAfter > 0;
}

/// Orden de las listas: por vencimiento y luego por id (estable).
int compareByDue(Reminder a, Reminder b) {
  final c = a.due.compareTo(b.due);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Orden de las personas: por nombre (sin mayúsculas ni tildes; la ñ después
/// de la n) y luego por id.
int comparePeople(Person a, Person b) {
  final c = _nameKey(a.name).compareTo(_nameKey(b.name));
  return c != 0 ? c : a.id.compareTo(b.id);
}

String _nameKey(String name) {
  const plain = {'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a', 'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e',
    'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i', 'ó': 'o', 'ò': 'o', 'ö': 'o', 'ô': 'o',
    'ú': 'u', 'ù': 'u', 'ü': 'u', 'û': 'u', 'ç': 'c', 'ñ': 'n~'};
  final buf = StringBuffer();
  for (final ch in name.trim().toLowerCase().split('')) {
    buf.write(plain[ch] ?? ch);
  }
  return buf.toString();
}

/// Orden del historial de tomas: por hora, anotación e id.
int compareDoses(DoseEntry a, DoseEntry b) {
  var c = a.at.compareTo(b.at);
  if (c != 0) return c;
  c = (a.updatedAt?.millisecondsSinceEpoch ?? 0).compareTo(b.updatedAt?.millisecondsSinceEpoch ?? 0);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Orden de las fotos: de la más vieja a la más nueva.
int compareAttachments(Attachment a, Attachment b) {
  final c = a.createdAt.compareTo(b.createdAt);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Orden de los pagos: por fecha, luego por cuándo se anotaron y por id.
int comparePayments(Payment a, Payment b) {
  var c = a.date.compareTo(b.date);
  if (c != 0) return c;
  final ua = a.updatedAt?.millisecondsSinceEpoch ?? 0;
  final ub = b.updatedAt?.millisecondsSinceEpoch ?? 0;
  c = ua.compareTo(ub);
  return c != 0 ? c : a.id.compareTo(b.id);
}
