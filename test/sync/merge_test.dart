// Fusión pura de filas: commutativa, asociativa, idempotente y campo por campo.
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/sync/merge.dart';

final DateTime now = DateTime.utc(2026, 12, 21, 12);
final int nowMs = now.millisecondsSinceEpoch;

SyncRow person(
  String name, {
  int stamp = 1000,
  Map<String, int>? stamps,
  String origin = 'a',
  bool deleted = false,
  String phone = '',
  String notes = '',
  String id = 'p1',
}) =>
    SyncRow(
      kind: SyncKind.person,
      id: id,
      fields: {'name': name, 'phone': phone, 'notes': notes, 'deleted': deleted},
      stamps: stamps ?? {'name': stamp, 'phone': stamp, 'notes': stamp, 'deleted': stamp},
      originDevice: origin,
    );

SyncRow m(SyncRow a, SyncRow b) => mergeRows(a, b, now: now);

void main() {
  group('mergeRows: campo por campo', () {
    test('cada campo lo gana el sello más reciente, aunque vengan de lados distintos', () {
      final a = person('Ana', stamps: {'name': 2000, 'phone': 1000, 'notes': 1000, 'deleted': 1000}, phone: '111');
      final b = person('Beto', stamps: {'name': 1500, 'phone': 3000, 'notes': 1000, 'deleted': 1000}, phone: '222', origin: 'b');
      final r = m(a, b);
      expect(r.fields['name'], 'Ana');
      expect(r.fields['phone'], '222');
      expect(r.stamps['name'], 2000);
      expect(r.stamps['phone'], 3000);
      expect(r.originDevice, 'b', reason: 'el cambio más reciente de la fila fue de b');
      expect(r.updatedAt, 3000);
    });

    test('empate de sello: gana siempre el mismo valor, sin importar el orden', () {
      final a = person('Ana', origin: 'a');
      final b = person('Beto', origin: 'b');
      expect(m(a, b), m(b, a));
      expect(m(a, b).fields['name'], 'Beto');
      expect(m(a, b).originDevice, 'b', reason: 'en empate, el dispositivo con id mayor');
    });

    test('borrar y editar: gana el más reciente de cada uno', () {
      final base = person('Ana', stamp: 1000);
      final edited = person('Ana Maria', stamps: {'name': 2000, 'phone': 1000, 'notes': 1000, 'deleted': 1000}, origin: 'b');
      final deletedLater = person('Ana', stamps: {'name': 1000, 'phone': 1000, 'notes': 1000, 'deleted': 3000}, deleted: true);
      final r = m(m(base, edited), deletedLater);
      expect(r.fields['deleted'], isTrue, reason: 'el borrado más nuevo gana');
      expect(r.fields['name'], 'Ana Maria', reason: 'la edición se conserva dentro de la lápida');

      final deletedEarlier = person('Ana', stamps: {'name': 1000, 'phone': 1000, 'notes': 1000, 'deleted': 1500}, deleted: true);
      final editedLater = person('Ana Maria', stamps: {'name': 4000, 'phone': 1000, 'notes': 1000, 'deleted': 4000}, origin: 'b');
      expect(m(deletedEarlier, editedLater).fields['deleted'], isFalse, reason: 'editar después de borrar la revive');
    });

    test('un campo que solo tiene un lado se toma; lo desconocido se descarta', () {
      final a = SyncRow(kind: SyncKind.person, id: 'p1', fields: {'name': 'Ana', 'raro': 1}, stamps: {'name': 5, 'raro': 9}, originDevice: 'a');
      final b = SyncRow(kind: SyncKind.person, id: 'p1', fields: {'phone': '1'}, stamps: {'phone': 7}, originDevice: 'b');
      final r = m(a, b);
      expect(r.fields, {'name': 'Ana', 'phone': '1'});
      expect(r.originDevice, 'b');
    });

    test('filas distintas no se fusionan', () {
      expect(() => m(person('a', id: 'x'), person('a', id: 'y')), throwsArgumentError);
      final pay = SyncRow(kind: SyncKind.payment, id: 'p1', fields: const {}, stamps: const {}, originDevice: 'a');
      expect(() => m(person('a'), pay), throwsArgumentError);
    });
  });

  group('mergeRows: reloj', () {
    test('un sello más de 5 minutos en el futuro se recorta', () {
      final future = nowMs + const Duration(days: 365).inMilliseconds;
      final a = person('Reloj mal puesto', stamp: future, origin: 'a');
      final r = m(a, person('Normal', stamp: 1000, origin: 'b'));
      expect(r.stamps['name'], nowMs + kMaxFutureStampMs);
      expect(r.fields['name'], 'Reloj mal puesto', reason: 'sigue ganando, pero recortado');
    });

    test('con el tiempo, un reloj mal puesto deja de ganar', () {
      final future = nowMs + const Duration(days: 365).inMilliseconds;
      final stuck = person('Viejo', stamp: future);
      final clamped = m(stuck, stuck);
      // Un cambio real hecho 10 minutos después supera al sello recortado.
      final later = person('Nuevo', stamp: nowMs + const Duration(minutes: 10).inMilliseconds, origin: 'b');
      final r = mergeRows(clamped, later, now: now.add(const Duration(minutes: 10)));
      expect(r.fields['name'], 'Nuevo');
    });

    test('un sello dentro de los 5 minutos no se toca', () {
      final ok = person('x', stamp: nowMs + const Duration(minutes: 4).inMilliseconds);
      expect(m(ok, ok).stamps['name'], ok.stamps['name']);
    });
  });

  group('mergeRows: propiedades (aleatorias, con muchos empates)', () {
    final rnd = Random(42);
    const names = ['A', 'B', 'C'];
    const origins = ['a', 'b', 'c'];

    SyncRow random() {
      final stamp = [1000, 1000, 2000, 3000];
      int s() => stamp[rnd.nextInt(stamp.length)];
      return SyncRow(
        kind: SyncKind.person,
        id: 'p1',
        fields: {
          'name': names[rnd.nextInt(3)],
          'phone': names[rnd.nextInt(3)],
          'notes': names[rnd.nextInt(3)],
          'deleted': rnd.nextBool(),
        },
        stamps: {'name': s(), 'phone': s(), 'notes': s(), 'deleted': s()},
        originDevice: origins[rnd.nextInt(3)],
      );
    }

    test('commutativa, asociativa e idempotente', () {
      for (var i = 0; i < 400; i++) {
        final a = random(), b = random(), c = random();
        expect(m(a, b), m(b, a), reason: 'commutativa');
        expect(m(m(a, b), c), m(a, m(b, c)), reason: 'asociativa');
        expect(m(a, a), a, reason: 'idempotente');
        expect(m(m(a, b), b), m(a, b), reason: 'aplicar dos veces lo mismo');
        expect(m(m(a, b), a), m(a, b), reason: 'absorción');
      }
    });

    test('el orden en que llegan tres versiones no cambia el resultado', () {
      for (var i = 0; i < 100; i++) {
        final rows = [random(), random(), random()];
        final results = <SyncRow>{};
        for (final p in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]) {
          results.add(p.map((k) => rows[k]).reduce(m));
        }
        expect(results, hasLength(1));
      }
    });

    test('con sellos recortados también cumple las propiedades', () {
      final far = nowMs + const Duration(days: 30).inMilliseconds;
      for (var i = 0; i < 100; i++) {
        final a = random(), b = random();
        final fa = SyncRow(kind: a.kind, id: a.id, fields: a.fields, stamps: {...a.stamps, 'name': far}, originDevice: a.originDevice);
        expect(m(fa, b), m(b, fa));
        expect(m(m(fa, b), b), m(fa, b));
      }
    });
  });

  group('SyncRow JSON', () {
    test('ida y vuelta con claves estables', () {
      final r = person('Ana', phone: '11', stamps: {'name': 5, 'phone': 6, 'notes': 7, 'deleted': 8}, origin: 'dev');
      final json = r.toJson();
      expect(json.keys.toSet(), {'k', 'id', 'f', 's', 'o'});
      expect(json['k'], 'person');
      expect(json['o'], 'dev');
      expect(SyncRow.fromJson(jsonDecode(jsonEncode(json))), r);
    });

    test('las claves de campo son las de kSyncFields (no cambiar)', () {
      expect(kSyncFields[SyncKind.person], ['name', 'phone', 'notes', 'deleted']);
      expect(kSyncFields[SyncKind.payment], ['reminderId', 'amountCents', 'date', 'note', 'deleted', 'fromComplete']);
      expect(kSyncFields[SyncKind.reminder], containsAll(['title', 'due', 'status', 'amountCents', 'deleted', 'spawnedFrom', 'anchorDue']));
      expect(SyncKind.values.map((k) => k.wire), ['reminder', 'person', 'payment', 'dose', 'attachment']);
      expect(kSyncFields[SyncKind.reminder], containsAll(['doseTimes', 'doseUnits', 'stockWarnDays', 'lentOn']));
      expect(kSyncFields[SyncKind.attachment], ['reminderId', 'mime', 'data', 'createdAt', 'deleted']);
    });

    test('ignora campos desconocidos y rechaza lo mal formado', () {
      final ok = {
        'k': 'person', 'id': 'p', 'o': 'a',
        'f': {'name': 'x', 'futuro': 1},
        's': {'name': 3, 'futuro': 3},
      };
      expect(SyncRow.fromJson(ok).fields.keys, ['name']);

      Map<String, Object?> with_(String k, Object? v) => {...ok, k: v};
      for (final bad in <Object?>[
        null,
        'texto',
        with_('k', 'otro'),
        with_('id', ''),
        with_('id', 5),
        with_('o', null),
        with_('f', []),
        with_('s', {'name': 'x'}),
        with_('s', {'name': -1}),
        with_('s', {}),
        with_('f', {'name': [1]}),
        with_('f', {'name': 1.5}),
      ]) {
        expect(() => SyncRow.fromJson(bad), throwsFormatException, reason: '$bad');
      }
    });

    test('toString no muestra valores', () {
      expect(person('Secreto').toString(), isNot(contains('Secreto')));
    });
  });
}
