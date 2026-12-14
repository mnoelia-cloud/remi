import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';

Reminder money(
  String id,
  ReminderType type,
  DateTime due, {
  int? amount,
  String currency = 'ARS',
  String? person,
  ReminderStatus status = ReminderStatus.activo,
  bool deleted = false,
}) =>
    Reminder(
      id: id,
      type: type,
      title: id,
      due: due,
      allDay: true,
      amountCents: amount,
      currency: currency,
      personId: person,
      status: status,
      deleted: deleted,
      updatedAt: DateTime.utc(2026),
    );

Payment pay(String id, String reminderId, int cents, {DateTime? date, bool deleted = false}) => Payment(
      id: id,
      reminderId: reminderId,
      amountCents: cents,
      date: date ?? DateTime(2026, 12, 1),
      deleted: deleted,
    );

void main() {
  final now = DateTime(2026, 12, 12, 10);
  final carla = money('carla', ReminderType.meDeben, DateTime(2026, 12, 10), amount: 30000, person: 'p-carla');

  group('saldos', () {
    test('sin pagos, el saldo es el monto', () {
      expect(balanceCents(carla, const []), 30000);
      expect(paidCents(carla, const []), 0);
      expect(paidFraction(carla, const []), 0);
    });

    test('pago parcial: saldo, pagado y porcentaje', () {
      final pays = [pay('a', 'carla', 10000)];
      expect(balanceCents(carla, pays), 20000);
      expect(paidCents(carla, pays), 10000);
      expect(paidFraction(carla, pays), closeTo(1 / 3, 1e-9));
    });

    test('los pagos de otras deudas no cuentan', () {
      final pays = [pay('a', 'otra', 10000), pay('b', 'carla', 5000)];
      expect(balanceCents(carla, pays), 25000);
    });

    test('los pagos borrados no cuentan', () {
      final pays = [pay('a', 'carla', 10000, deleted: true), pay('b', 'carla', 5000)];
      expect(balanceCents(carla, pays), 25000);
      expect(paidCents(carla, pays), 5000);
      expect(paidFraction(carla, pays), closeTo(5000 / 30000, 1e-9));
    });

    test('pagos de más: saldo 0 (nunca negativo) y 100 %', () {
      final pays = [pay('a', 'carla', 20000), pay('b', 'carla', 20000)];
      expect(balanceCents(carla, pays), 0);
      expect(paidCents(carla, pays), 40000);
      expect(paidFraction(carla, pays), 1.0);
    });

    test('sin monto: saldo 0 y 0 %', () {
      final pedro = money('pedro', ReminderType.meDeben, DateTime(2026, 12, 10));
      expect(balanceCents(pedro, [pay('a', 'pedro', 500)]), 0);
      expect(paidFraction(pedro, [pay('a', 'pedro', 500)]), 0);
      final zero = money('z', ReminderType.debo, DateTime(2026, 12, 10), amount: 0);
      expect(paidFraction(zero, const []), 0);
    });

    test('isDebt: solo "Me deben" y "Debo"', () {
      for (final t in ReminderType.values) {
        expect(isDebt(money('x', t, now)), t == ReminderType.meDeben || t == ReminderType.debo, reason: t.name);
      }
    });
  });

  group('summarizeMoney', () {
    test('totales por moneda, nunca sumados, en el orden de kCurrencies', () {
      final all = [
        money('usd', ReminderType.meDeben, DateTime(2026, 12, 20), amount: 20000, currency: 'USD', person: 'p-pedro'),
        carla,
        money('marcos', ReminderType.debo, DateTime(2026, 12, 21), amount: 12000, person: 'p-marcos'),
        money('usd-debo', ReminderType.debo, DateTime(2026, 12, 22), amount: 5000, currency: 'USD'),
      ];
      final s = summarizeMoney(all, [pay('a', 'carla', 10000), pay('b', 'usd', 2550)], now);
      expect([for (final t in s.totals) t.currency], ['ARS', 'USD']);
      final ars = s.totalsFor('ARS');
      expect(ars.owedToMeCents, 20000);
      expect(ars.iOweCents, 12000);
      final usd = s.totalsFor('USD');
      expect(usd.owedToMeCents, 17450);
      expect(usd.iOweCents, 5000);
    });

    test('sin nada en una moneda no hay entrada; totalsFor da ceros', () {
      final s = summarizeMoney([carla], const [], now);
      expect([for (final t in s.totals) t.currency], ['ARS']);
      final usd = s.totalsFor('USD');
      expect([usd.owedToMeCents, usd.iOweCents, usd.billsDueCents, usd.billsPaidCents], [0, 0, 0, 0]);
      expect(summarizeMoney(const [], const [], now).totals, isEmpty);
    });

    test('solo cuentan las deudas activas y no borradas', () {
      final all = [
        carla,
        money('hecha', ReminderType.meDeben, DateTime(2026, 12, 1), amount: 1000, status: ReminderStatus.hecho, person: 'p-carla'),
        money('arch', ReminderType.meDeben, DateTime(2026, 12, 1), amount: 1000, status: ReminderStatus.archivado, person: 'p-carla'),
        money('borr', ReminderType.meDeben, DateTime(2026, 12, 1), amount: 1000, deleted: true, person: 'p-carla'),
      ];
      final s = summarizeMoney(all, const [], now);
      expect(s.totalsFor('ARS').owedToMeCents, 30000);
      expect(s.people.single.reminderIds, ['carla']);
    });

    test('por persona y moneda, en los dos sentidos', () {
      final all = [
        carla,
        money('carla-usd', ReminderType.meDeben, DateTime(2026, 12, 15), amount: 5000, currency: 'USD', person: 'p-carla'),
        money('a-carla', ReminderType.debo, DateTime(2026, 12, 9), amount: 4000, person: 'p-carla'),
        money('juan', ReminderType.meDeben, DateTime(2026, 12, 18), amount: 15000, person: 'p-juan'),
      ];
      final s = summarizeMoney(all, [pay('a', 'carla', 10000)], now);
      final carlaArs = s.people.firstWhere((p) => p.personId == 'p-carla' && p.currency == 'ARS');
      expect(carlaArs.owedToMeCents, 20000);
      expect(carlaArs.iOweCents, 4000);
      expect(carlaArs.reminderIds, ['a-carla', 'carla'], reason: 'por vencimiento');
      final carlaUsd = s.people.firstWhere((p) => p.personId == 'p-carla' && p.currency == 'USD');
      expect(carlaUsd.owedToMeCents, 5000);
      expect(carlaUsd.reminderIds, ['carla-usd']);
      expect(s.people, hasLength(3));
    });

    test('orden: por moneda, de mayor a menor, y sin persona al final', () {
      final all = [
        money('chico', ReminderType.meDeben, now, amount: 1000, person: 'p-chico'),
        money('dolar', ReminderType.meDeben, now, amount: 999999, currency: 'USD', person: 'p-dolar'),
        money('suelta', ReminderType.meDeben, now, amount: 5000000),
        money('grande', ReminderType.debo, now, amount: 90000, person: 'p-grande'),
        money('medio', ReminderType.meDeben, now, amount: 50000, person: 'p-medio'),
      ];
      final s = summarizeMoney(all, const [], now);
      expect([for (final p in s.people) p.personId], ['p-grande', 'p-medio', 'p-chico', 'p-dolar', kNoPersonId]);
      expect(s.people.last.hasPerson, isFalse);
      expect(s.people.last.reminderIds, ['suelta']);
      expect(s.people.first.hasPerson, isTrue);
    });

    test('una deuda sin monto aparece con su persona y saldo 0', () {
      final s = summarizeMoney([money('pedro', ReminderType.meDeben, now, person: 'p-pedro')], const [], now);
      expect(s.people.single.personId, 'p-pedro');
      expect(s.people.single.owedToMeCents, 0);
      expect(s.totals, isEmpty);
    });

    test('facturas del mes: pendientes y pagadas, más las vencidas de antes', () {
      final all = [
        money('luz', ReminderType.factura, DateTime(2026, 12, 19), amount: 4000),
        money('gas', ReminderType.factura, DateTime(2026, 12, 5), amount: 1800, status: ReminderStatus.hecho),
        money('nov', ReminderType.factura, DateTime(2026, 11, 28), amount: 3000),
        money('nov-paga', ReminderType.factura, DateTime(2026, 11, 20), amount: 7000, status: ReminderStatus.hecho),
        money('ene', ReminderType.factura, DateTime(2027, 1, 1), amount: 9000),
        money('arch', ReminderType.factura, DateTime(2026, 12, 3), amount: 500, status: ReminderStatus.archivado),
        money('borr', ReminderType.factura, DateTime(2026, 12, 4), amount: 500, deleted: true),
        money('usd', ReminderType.factura, DateTime(2026, 12, 31, 23, 59), amount: 1500, currency: 'USD'),
        money('tarea', ReminderType.tarea, DateTime(2026, 12, 2)),
      ];
      final s = summarizeMoney(all, [pay('p', 'luz', 1000)], now);
      expect([for (final b in s.billsThisMonth) b.id], ['nov', 'gas', 'luz', 'usd']);
      final ars = s.totalsFor('ARS');
      expect(ars.billsDueCents, 3000 + 3000, reason: 'la luz tiene un pago de 10');
      expect(ars.billsPaidCents, 1800);
      expect(s.totalsFor('USD').billsDueCents, 1500);
      expect(s.people, isEmpty);
    });

    test('las facturas no entran en las deudas ni las deudas en las facturas', () {
      final s = summarizeMoney([carla, money('luz', ReminderType.factura, now, amount: 4000)], const [], now);
      expect(s.billsThisMonth.map((r) => r.id), ['luz']);
      expect(s.totalsFor('ARS').owedToMeCents, 30000);
      expect(s.totalsFor('ARS').billsDueCents, 4000);
    });

    test('otra moneda va después de las conocidas', () {
      final s = summarizeMoney([
        money('eur', ReminderType.meDeben, now, amount: 100, currency: 'EUR'),
        money('usd', ReminderType.meDeben, now, amount: 100, currency: 'USD'),
        carla,
      ], const [], now);
      expect([for (final t in s.totals) t.currency], ['ARS', 'USD', 'EUR']);
    });

    test('las listas que devuelve no se pueden modificar', () {
      final s = summarizeMoney([carla], const [], now);
      expect(() => s.people.add(s.people.first), throwsUnsupportedError);
      expect(() => s.totals.clear(), throwsUnsupportedError);
    });
  });

  group('moneyText', () {
    test('pesos: miles con punto, centavos con coma y sin ",00"', () {
      expect(moneyText(0, 'ARS'), '\$ 0');
      expect(moneyText(5, 'ARS'), '\$ 0,05');
      expect(moneyText(50, 'ARS'), '\$ 0,50');
      expect(moneyText(100, 'ARS'), '\$ 1');
      expect(moneyText(99999, 'ARS'), '\$ 999,99');
      expect(moneyText(123450, 'ARS'), '\$ 1.234,50');
      expect(moneyText(15000000, 'ARS'), '\$ 150.000');
      expect(moneyText(100000000000, 'ARS'), '\$ 1.000.000.000');
    });

    test('dólares y otras monedas', () {
      expect(moneyText(20000, 'USD'), 'US\$ 200');
      expect(moneyText(1999, 'USD'), 'US\$ 19,99');
      expect(moneyText(123456789, 'USD'), 'US\$ 1.234.567,89');
      expect(moneyText(1000, 'EUR'), 'EUR 10');
    });

    test('negativos con el signo menos', () {
      expect(moneyText(-5000, 'ARS'), '−\$ 50');
      expect(moneyText(-123450, 'USD'), '−US\$ 1.234,50');
      expect(moneyText(-1, 'ARS'), '−\$ 0,01');
    });
  });

  group('debtMessage', () {
    String msg(
      MessageTone tone, {
      String name = 'Carla',
      int cents = 20000,
      String currency = 'ARS',
      DateTime? due,
      DateTime? at,
      int? variant,
    }) =>
        debtMessage(
          tone: tone,
          personName: name,
          balanceCents: cents,
          currency: currency,
          due: due ?? DateTime(2026, 12, 9),
          now: at ?? now,
          variant: variant,
        );

    // Vencimientos que cubren todas las frases de "cuándo".
    final dues = {
      'futuro': DateTime(2026, 12, 20),
      'mañana': DateTime(2026, 12, 13, 18),
      'hoy': DateTime(2026, 12, 12, 23, 59),
      'ayer': DateTime(2026, 12, 11),
      'días': DateTime(2026, 12, 9),
      'hace mucho': DateTime(2026, 10, 10),
      'otro año': DateTime(2025, 11, 3),
    };

    test('ninguna plantilla deja {…} sin reemplazar; todas llevan nombre y monto', () {
      for (final tone in MessageTone.values) {
        expect(debtMessageVariants(tone), greaterThanOrEqualTo(3), reason: tone.name);
        for (var v = 0; v < debtMessageVariants(tone); v++) {
          for (final e in dues.entries) {
            for (final cur in kCurrencies) {
              final text = msg(tone, due: e.value, variant: v, currency: cur);
              final where = '${tone.name} #$v ${e.key} $cur: $text';
              expect(text, isNot(contains('{')), reason: where);
              expect(text, isNot(contains('}')), reason: where);
              expect(text, contains('Carla'), reason: where);
              expect(text, contains(moneyText(20000, cur)), reason: where);
              expect(text, isNot(contains('  ')), reason: where);
              expect(RegExp('^[a-zñáéíóú]').hasMatch(text), isFalse, reason: 'empieza con mayúscula: $where');
            }
          }
        }
      }
    });

    test('dice cuánto hace que venció (amable y furioso)', () {
      for (final tone in [MessageTone.amable, MessageTone.furioso]) {
        for (var v = 0; v < debtMessageVariants(tone); v++) {
          expect(msg(tone, variant: v), contains('que vencieron hace 3 días'));
          expect(msg(tone, variant: v, due: dues['ayer']), contains('que vencieron ayer'));
          expect(msg(tone, variant: v, due: dues['hoy']), contains('que quedamos para hoy'));
          expect(msg(tone, variant: v, due: dues['mañana']), contains('que quedamos para mañana'));
          expect(msg(tone, variant: v, due: dues['futuro']), contains('que quedamos para el 20 de diciembre'));
          expect(msg(tone, variant: v, due: dues['hace mucho']), contains('pendientes desde el 10 de octubre'));
          expect(msg(tone, variant: v, due: dues['otro año']), contains('pendientes desde el 3 de noviembre de 2025'));
        }
      }
    });

    test('aristocrático: con palabras de antes', () {
      for (var v = 0; v < debtMessageVariants(MessageTone.aristocratico); v++) {
        String a(String key) => msg(MessageTone.aristocratico, variant: v, due: dues[key]);
        expect(msg(MessageTone.aristocratico, variant: v), contains('cuyo vencimiento acaeció hace 3 días'));
        expect(a('ayer'), contains('cuyo vencimiento acaeció ayer'));
        expect(a('hoy'), contains('cuyo vencimiento acaece el día de hoy'));
        expect(a('mañana'), contains('cuyo vencimiento acaece mañana'));
        expect(a('futuro'), contains('cuyo vencimiento está fijado para el 20 de diciembre'));
        expect(a('hace mucho'), contains('que aguardan desde el 10 de octubre'));
        expect(a('otro año'), contains('que aguardan desde el 3 de noviembre de 2025'));
        expect(a('días'), isNot(contains('avisame')), reason: 'trata de usted');
      }
    });

    test('los días se cuentan por fecha, no por horas', () {
      final t = msg(MessageTone.amable, variant: 0, due: DateTime(2026, 12, 11, 23), at: DateTime(2026, 12, 12, 0, 30));
      expect(t, contains('ayer'));
      final t2 = msg(MessageTone.amable, variant: 0, due: DateTime(2026, 12, 12, 0, 1), at: DateTime(2026, 12, 12, 23, 59));
      expect(t2, contains('para hoy'));
    });

    test('rioplatense: amable y furioso dicen "avisame"', () {
      for (final tone in [MessageTone.amable, MessageTone.furioso]) {
        for (var v = 0; v < debtMessageVariants(tone); v++) {
          expect(msg(tone, variant: v).toLowerCase(), contains('avisame'), reason: '${tone.name} #$v');
        }
      }
    });

    test('furioso es de juego: sin insultos ni amenazas', () {
      const forbidden = [
        'idiota', 'boludo', 'pelotudo', 'forro', 'chorro', 'ladr', 'estúpid', 'imbécil', 'tarad',
        'te voy a', 'vas a ver', 'o si no', 'si no me', 'abogado', 'denunc', 'policía', 'juicio',
        'romper', 'matar', 'cagar', 'mierda', 'garca', 'caradura', 'sinvergüenza',
      ];
      for (final tone in MessageTone.values) {
        for (var v = 0; v < debtMessageVariants(tone); v++) {
          final text = msg(tone, variant: v).toLowerCase();
          for (final w in forbidden) {
            expect(text, isNot(contains(w)), reason: '${tone.name} #$v: "$w"');
          }
        }
      }
    });

    test('estable: mismos datos y mismo día, mismo mensaje; otro día puede cambiar', () {
      for (final tone in MessageTone.values) {
        expect(msg(tone), msg(tone));
        expect(msg(tone, at: DateTime(2026, 12, 12, 23)), msg(tone, at: DateTime(2026, 12, 12, 8)));
        final seen = {
          for (var d = 0; d < 30; d++)
            msg(tone, due: DateTime(2026, 10, 1), at: DateTime(2026, 12, 1 + d)).replaceAll(RegExp(r'\d+'), '#'),
        };
        expect(seen.length, greaterThan(1), reason: tone.name);
      }
    });

    test('distintas deudas el mismo día no salen todas iguales', () {
      final seen = {
        for (final name in ['Carla', 'Juan', 'Marcos', 'Luis', 'Pedro', 'Sofía', 'Ana', 'Beto'])
          msg(MessageTone.amable, name: name).replaceAll(name, '·'),
      };
      expect(seen.length, greaterThan(1));
    });

    test('variant elige a mano y da la vuelta', () {
      final n = debtMessageVariants(MessageTone.furioso);
      final all = {for (var v = 0; v < n; v++) msg(MessageTone.furioso, variant: v)};
      expect(all, hasLength(n));
      expect(msg(MessageTone.furioso, variant: n + 1), msg(MessageTone.furioso, variant: 1));
    });

    test('sin nombre usa una palabra que encaja', () {
      for (final tone in MessageTone.values) {
        for (var v = 0; v < debtMessageVariants(tone); v++) {
          final text = msg(tone, name: '   ', variant: v);
          expect(text, isNot(contains(' !')));
          expect(text, isNot(contains(' ,')));
          expect(text, isNot(contains(' :')));
          expect(text, isNot(startsWith(',')));
          expect(text.toLowerCase(), contains(tone == MessageTone.aristocratico ? 'señoría' : 'che'));
        }
      }
    });

    test('dólares con su símbolo y el nombre recortado', () {
      final t = msg(MessageTone.amable, name: '  Pedro   Gómez ', cents: 10000, currency: 'USD', variant: 0);
      expect(t, contains('Pedro Gómez'));
      expect(t, contains('US\$ 100'));
      expect(t, startsWith('¡Hola Pedro Gómez!'));
    });
  });
}
