import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/quick_parse.dart';

// Martes 22 de diciembre de 2026, 10:00.
final now = DateTime(2026, 12, 22, 10);
DateTime d(int y, int m, int day, [int h = 0, int min = 0]) => DateTime(y, m, day, h, min);

QuickEntry p(String text, {List<Person> people = const []}) => parseQuick(text, now, people: people);

void check(
  String text, {
  ReminderType? type,
  String? title,
  DateTime? due,
  bool? allDay,
  RepeatRule? repeat,
  int? cents,
  bool noAmount = false,
  String? currency,
  String? person,
  List<Person> people = const [],
}) {
  test(text, () {
    final r = p(text, people: people);
    if (type != null) expect(r.type, type);
    if (title != null) expect(r.title, title);
    if (due != null) expect(r.due, due);
    if (allDay != null) expect(r.allDay, allDay);
    if (repeat != null) expect(r.repeat, repeat);
    if (cents != null) expect(r.amountCents, cents);
    if (noAmount) expect(r.amountCents, isNull);
    if (currency != null) expect(r.currency, currency);
    if (person != null) expect(r.personName, person);
  });
}

void main() {
  group('deudas', () {
    check('Juan me debe 150 el viernes',
        type: ReminderType.meDeben, title: 'Juan te debe', due: d(2026, 12, 25), cents: 15000, person: 'Juan');
    check('juan me debe 150 el viernes', person: 'Juan', cents: 15000);
    check('JUAN ME DEBE 1.500 EL VIERNES', type: ReminderType.meDeben, cents: 150000, due: d(2026, 12, 25));
    check('le debo 2000 a Ana', type: ReminderType.debo, title: 'Pagarle a Ana', cents: 200000, person: 'Ana', due: d(2026, 12, 22));
    check('Le debo 1.234,50 a mi hermano', cents: 123450, person: 'Mi hermano', type: ReminderType.debo);
    check('debo 5 mil a la abuela para fin de mes', type: ReminderType.debo, cents: 500000, due: d(2026, 12, 31), person: 'Abuela');
    check('Pagarle a Marcos \$200 el 15', type: ReminderType.debo, cents: 20000, due: d(2027, 1, 15), person: 'Marcos');
    check('Pedro me debe US\$ 200 para el 15 de enero',
        type: ReminderType.meDeben, cents: 20000, currency: 'USD', due: d(2027, 1, 15), person: 'Pedro');
    check('Carla me debe 200 dólares', cents: 20000, currency: 'USD', person: 'Carla');
    check('carla me debe 200 dolares mañana', currency: 'USD', due: d(2026, 12, 23));
    check('Juan me debe 300 de la pizza', title: 'Juan te debe: la pizza', cents: 30000);
    check('Cobrarle a Luis 2500 en 3 días', type: ReminderType.meDeben, person: 'Luis', due: d(2026, 12, 25), cents: 250000);
    check('le presté 10 mil a Sofía', type: ReminderType.meDeben, cents: 1000000, person: 'Sofía', title: 'Sofía te debe');
    check('Juan me prestó 500', type: ReminderType.debo, cents: 50000, person: 'Juan');
    check('debo llamar al médico', type: ReminderType.tarea, noAmount: true);

    test('persona de la lista: por nombre completo o primer nombre', () {
      const people = [Person(id: 'p1', name: 'Ana María López'), Person(id: 'p2', name: 'Juan Pérez')];
      final a = p('le debo 2000 a ana maria lopez', people: people);
      expect(a.personId, 'p1');
      expect(a.personName, isNull);
      expect(a.title, 'Pagarle a Ana María López');
      final b = p('juan me debe 100', people: people);
      expect(b.personId, 'p2');
      expect(b.title, 'Juan Pérez te debe');
    });

    test('dos con el mismo primer nombre: no adivina', () {
      const people = [Person(id: 'p1', name: 'Juan Gómez'), Person(id: 'p2', name: 'Juan Pérez')];
      final r = p('juan me debe 100', people: people);
      expect(r.personId, isNull);
      expect(r.personName, 'Juan');
    });
  });

  group('facturas', () {
    check('pagar la luz el 10', type: ReminderType.factura, title: 'Pagar la luz', due: d(2027, 1, 10), noAmount: true);
    check('internet 15.000 cada mes el 5',
        type: ReminderType.factura, title: 'Internet', cents: 1500000, due: d(2027, 1, 5),
        repeat: const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 5));
    check('Alquiler \$200 el 1 de cada mes',
        type: ReminderType.factura, cents: 20000, due: d(2027, 1, 1),
        repeat: const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 1));
    check('expensas 45000 todos los 31', due: d(2026, 12, 31),
        repeat: const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 31), cents: 4500000);
    check('Netflix US\$ 10 mensual', type: ReminderType.factura, currency: 'USD', cents: 1000, title: 'Netflix');
    check('pagar el gas 15/1 \$ 3.200,75', cents: 320075, due: d(2027, 1, 15), title: 'Pagar el gas');
    check('factura de agua de 5000 pesos vence el 28', type: ReminderType.factura, cents: 500000, due: d(2026, 12, 28));
    check('tarjeta 120 mil fin de mes', cents: 12000000, due: d(2026, 12, 31), title: 'Tarjeta');
    check('patente cada año el 10 de marzo',
        due: d(2027, 3, 10), repeat: const RepeatRule(freq: RepeatFreq.anual, dayOfMonth: 10));
    check('seguro pagar 8.000 cada 2 meses', type: ReminderType.factura, cents: 800000,
        repeat: const RepeatRule(freq: RepeatFreq.mensual, interval: 2, dayOfMonth: 22));
  });

  group('tareas, medicina, documentos y prestados', () {
    check('comprar pan mañana', type: ReminderType.tarea, title: 'Comprar pan', due: d(2026, 12, 23), allDay: true);
    check('Recordame llamar a mamá pasado mañana a las 18',
        type: ReminderType.tarea, title: 'Llamar a mamá', due: d(2026, 12, 24, 18), allDay: false);
    check('llamar al dentista 18:30', due: d(2026, 12, 22, 18, 30), title: 'Llamar al dentista');
    check('comprar 2 leches hoy', noAmount: true, title: 'Comprar 2 leches');
    check('tomar la pastilla todos los días a las 8',
        type: ReminderType.medicina, due: d(2026, 12, 23, 8), title: 'Tomar la pastilla',
        repeat: const RepeatRule(freq: RepeatFreq.diaria));
    check('remedio de papá a las 9 de la noche', type: ReminderType.medicina, due: d(2026, 12, 22, 21));
    check('renovar el carnet en 2 semanas', type: ReminderType.documento, due: d(2027, 1, 5));
    check('Pasaporte vence 15/03/2027', type: ReminderType.documento, due: d(2027, 3, 15), title: 'Pasaporte');
    check('seguro del auto el 15 de enero', type: ReminderType.documento, due: d(2027, 1, 15), title: 'Seguro del auto');
    check('VTV la semana que viene', type: ReminderType.documento, due: d(2026, 12, 29), title: 'VTV');
    check('le presté el taladro a Luis', type: ReminderType.prestado, person: 'Luis', title: 'Le presté el taladro a Luis');
    check('cumple de Sofi 3/1', type: ReminderType.fecha, due: d(2027, 1, 3), title: 'Cumple de Sofi');
    check('sacar la basura todos los lunes y jueves',
        due: d(2026, 12, 24),
        repeat: const RepeatRule(freq: RepeatFreq.semanal, weekdays: [1, 4]));
    check('regar las plantas todos los martes',
        due: d(2026, 12, 22), repeat: const RepeatRule(freq: RepeatFreq.semanal, weekdays: [2]));
  });

  group('fechas y horas', () {
    check('reunión el martes', due: d(2026, 12, 29));
    check('reunion el proximo lunes', due: d(2026, 12, 28));
    check('turno el viernes 15', due: d(2027, 1, 15), type: ReminderType.fecha);
    check('algo el 22', due: d(2026, 12, 22));
    check('algo 21/12', due: d(2027, 12, 21));
    check('algo el 1 de febrero de 2028', due: d(2028, 2, 1));
    check('algo dentro de un mes', due: d(2027, 1, 22));
    check('algo a las 7 de la tarde mañana', due: d(2026, 12, 23, 19), title: 'Algo');
    check('algo mañana a la mañana', due: d(2026, 12, 23, 9), allDay: false, title: 'Algo');
    check('algo esta noche', due: d(2026, 12, 22, 20), title: 'Algo');
    check('algo en 2 horas', due: d(2026, 12, 22, 12), allDay: false);
    check('algo 20hs', due: d(2026, 12, 22, 20), allDay: false, title: 'Algo');
    check('sin fecha', due: d(2026, 12, 22), allDay: true, repeat: RepeatRule.none);
  });

  group('un número de fecha u hora nunca es el monto', () {
    check('pagar la luz el 10 a las 15', noAmount: true, due: d(2027, 1, 10, 15));
    check('pagar internet 5/1/2027', noAmount: true, due: d(2027, 1, 5));
    check('pagar internet en 3 días', noAmount: true);
    check('pagar cuota 3 de la tele 25.000 el 5', cents: 2500000, due: d(2027, 1, 5));
  });

  group('cantidades y miles', () {
    check('pagar 2 facturas', type: ReminderType.factura, title: 'Pagar 2 facturas', noAmount: true);
    check('pagar 3 cuotas de la tele 25.000', cents: 2500000);
    check('Juan me debe 50 Carlos', cents: 5000);
    check('me debe 500 pesos Juan', cents: 50000);
    check('Juan me debe 2 mil 500', cents: 250000, title: 'Juan te debe');
    check('le debo 2 mil 500 pesos a Ana', cents: 250000, title: 'Pagarle a Ana');
    check('Juan me debe 1 millón 200 mil', cents: 120000000);
    check('debo mil 500 a Ana', cents: 150000);
  });

  group('hora que ya pasó, sin fecha', () {
    final late = DateTime(2026, 12, 22, 15);
    test('va a mañana', () {
      expect(parseQuick('llamar a las 8', late).due, d(2026, 12, 23, 8));
      expect(parseQuick('llamar a las 18', late).due, d(2026, 12, 22, 18));
      expect(parseQuick('llamar hoy a las 8', late).due, d(2026, 12, 22, 8));
    });

    test('si se repite cada semana o mes, va al siguiente', () {
      expect(parseQuick('llamar cada semana a las 8', late).due, d(2026, 12, 29, 8));
      expect(parseQuick('llamar cada mes a las 8', late).due, d(2027, 1, 22, 8));
    });
  });

  group('números gigantes', () {
    for (final t in [
      'algo en 9999999999 dias',
      'algo en 99999999999999999999 años',
      'algo en 9999999999 horas',
      'algo cada 9999999999 meses',
    ]) {
      test(t, () {
        final r = p(t);
        expect(r.due, d(2026, 12, 22));
        expect(r.repeat, RepeatRule.none);
        expect(r.title.toLowerCase(), t);
      });
    }
  });

  group('cada N horas en una medicina son sus horarios', () {
    check('tomar ibuprofeno cada 8 hs',
        type: ReminderType.medicina,
        title: 'Tomar ibuprofeno',
        allDay: false,
        repeat: const RepeatRule(freq: RepeatFreq.diaria));
    check('gotas cada 8 horas mañana a las 9', title: 'Gotas', due: d(2026, 12, 23, 9));
    check('jarabe cada 6hs todos los días', title: 'Jarabe', repeat: const RepeatRule(freq: RepeatFreq.diaria));
  });

  test('toString sin título, monto ni nombre', () {
    final s = p('Juan me debe 150 el viernes').toString();
    expect(s, isNot(contains('Juan')));
    expect(s, isNot(contains('150')));
  });

  test('textos raros no fallan', () {
    for (final t in ['', '   ', '\$', '31/2', 'a', 'me debe', 'le debo', '99999999999999999999', 'İİ el viernes']) {
      expect(() => p(t), returnsNormally, reason: t);
    }
  });
}
