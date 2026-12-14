import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/domain/today.dart';
import 'package:remi/notify/notification_texts.dart';

import 'fakes.dart';

PlannedAlert at(String id, DateTime when, AlertKind kind) =>
    PlannedAlert(reminderId: id, at: when, kind: kind);

void main() {
  const texts = NotificationTexts();

  group('discreto (por defecto)', () {
    test('antes: vence mañana a una hora', () {
      final r = reminder('a', due: DateTime(2026, 12, 14, 10));
      final t = texts.alert(r, at('a', DateTime(2026, 12, 13, 9), AlertKind.antes), r.due);
      expect(t.title, 'Se acerca un recordatorio');
      expect(t.body, 'Vence mañana a las 10:00');
    });

    test('antes: en varios días, sin hora', () {
      final r = reminder('a', due: DateTime(2026, 12, 16, 10));
      final t = texts.alert(r, at('a', DateTime(2026, 12, 13, 9), AlertKind.antes), r.due);
      expect(t.body, 'Vence en 3 días');
    });

    test('vencimiento a la hora: "Para ahora"', () {
      final r = reminder('a', due: DateTime(2026, 12, 13, 21, 30));
      final t = texts.alert(r, at('a', r.due, AlertKind.vencimiento), r.due);
      expect(t.title, 'Tienes un recordatorio');
      expect(t.body, 'Para ahora');
    });

    test('vencimiento a las 8:00 de algo con hora más tarde', () {
      final r = reminder('a', type: ReminderType.fecha, due: DateTime(2026, 12, 13, 15));
      final t = texts.alert(r, at('a', DateTime(2026, 12, 13, 8), AlertKind.vencimiento), r.due);
      expect(t.body, 'Para hoy a las 15:00');
    });

    test('todo el día: "Para hoy", sin hora', () {
      final r = reminder('a', due: DateTime(2026, 12, 13), allDay: true);
      final t = texts.alert(r, at('a', DateTime(2026, 12, 13, 9), AlertKind.vencimiento), r.due);
      expect(t.body, 'Para hoy');
    });

    test('insistir: ayer y hace varios días', () {
      final r = reminder('a', type: ReminderType.meDeben, due: DateTime(2026, 12, 10, 9));
      expect(
        texts.alert(r, at('a', DateTime(2026, 12, 11, 9), AlertKind.insistir), r.due).body,
        'Venció ayer',
      );
      final t = texts.alert(r, at('a', DateTime(2026, 12, 13, 9), AlertKind.insistir), r.due);
      expect(t.title, 'Sigue pendiente un recordatorio');
      expect(t.body, 'Venció hace 3 días');
    });

    test('nunca dice el título ni el monto', () {
      final r = reminder(
        'a',
        type: ReminderType.meDeben,
        title: 'Juan me debe la cena',
        due: DateTime(2026, 12, 14, 10),
        amountCents: 1234500,
      );
      for (final kind in AlertKind.values) {
        final t = texts.alert(r, at('a', DateTime(2026, 12, 13, 9), kind), r.due);
        final all = '${t.title} ${t.body}';
        expect(all, isNot(contains('Juan')));
        expect(all, isNot(contains('cena')));
        expect(all, isNot(contains('12345')));
        expect(all, isNot(contains('Me deben')));
      }
    });

    test('pospuesto', () {
      final t = texts.snoozed();
      expect(t.title, 'Recordatorio pospuesto');
      expect(t.body, 'Lo pospusiste hace 1 hora');
    });
  });

  group('detallado (opcional)', () {
    test('muestra título, tipo y monto con moneyText y su moneda', () {
      final r = reminder(
        'a',
        type: ReminderType.factura,
        title: '  Luz  ',
        due: DateTime(2026, 12, 14, 10),
        amountCents: 987650,
      );
      final t = texts.alert(
        r,
        at('a', DateTime(2026, 12, 13, 9), AlertKind.antes),
        r.due,
        detailed: true,
      );
      expect(t.title, 'Luz');
      expect(t.body, 'Factura · ${moneyText(987650, 'ARS')} · vence mañana a las 10:00');

      final usd = Reminder(
        id: 'u',
        type: ReminderType.debo,
        title: 'Pasaje',
        due: DateTime(2026, 12, 14, 10),
        amountCents: 20000,
        currency: 'USD',
        updatedAt: DateTime.utc(2026),
      );
      final u = texts.alert(usd, at('u', DateTime(2026, 12, 14, 10), AlertKind.vencimiento),
          usd.due, detailed: true);
      expect(u.body, 'Debo · ${moneyText(20000, 'USD')} · ahora');
    });

    test('sin monto, o en un tipo sin monto, no agrega nada', () {
      final sinMonto = reminder('a', type: ReminderType.factura, title: 'Gas',
          due: DateTime(2026, 12, 14, 10));
      expect(
        texts.alert(sinMonto, at('a', DateTime(2026, 12, 13, 9), AlertKind.antes), sinMonto.due,
                detailed: true)
            .body,
        'Factura · vence mañana a las 10:00',
      );
      final tarea = reminder('t', title: 'X', due: DateTime(2026, 12, 14, 10), amountCents: 500);
      expect(
        texts.alert(tarea, at('t', DateTime(2026, 12, 13, 9), AlertKind.antes), tarea.due,
                detailed: true)
            .body,
        'Tarea · vence mañana a las 10:00',
      );
    });

    test('a la hora: "ahora"; insistir: "venció ..."; sin título usa el tipo', () {
      final r = reminder('a', type: ReminderType.tarea, title: ' ', due: DateTime(2026, 12, 13, 9));
      final now = texts.alert(r, at('a', r.due, AlertKind.vencimiento), r.due, detailed: true);
      expect(now.title, 'Tarea');
      expect(now.body, 'Tarea · ahora');
      final later = texts.alert(
        r,
        at('a', DateTime(2026, 12, 15, 9), AlertKind.insistir),
        r.due,
        detailed: true,
      );
      expect(later.body, 'Tarea · venció hace 2 días');
    });
  });

  test('botón "hecho" con el nombre de cada tipo', () {
    expect({for (final t in ReminderType.values) t: NotificationTexts.doneLabel(t)}, {
      ReminderType.tarea: 'Hecho',
      ReminderType.fecha: 'Hecho',
      ReminderType.documento: 'Hecho',
      ReminderType.medicina: 'Tomada',
      ReminderType.factura: 'Pagado',
      ReminderType.debo: 'Pagado',
      ReminderType.meDeben: 'Me pagó',
      ReminderType.prestado: 'Me lo devolvieron',
    });
    expect(NotificationTexts.doneLabel(null), 'Hecho');
  });

  group('resumen', () {
    DaySummary summary({int hoy = 0, int vencidos = 0}) {
      final now = DateTime(2026, 12, 13, 0, 0);
      return summarize([
        for (var i = 0; i < hoy; i++) reminder('h$i', due: DateTime(2026, 12, 13, 10 + i)),
        for (var i = 0; i < vencidos; i++) reminder('v$i', due: DateTime(2026, 12, 10 - i, 9)),
      ], now);
    }

    test('cantidades discretas', () {
      expect(texts.summaryBody(summary(hoy: 3, vencidos: 2)), '3 para hoy · 2 vencidos');
      expect(texts.summaryBody(summary(hoy: 1)), '1 para hoy');
      expect(texts.summaryBody(summary(vencidos: 1)), '0 para hoy · 1 vencido');
    });

    test('sin nada: "Nada para hoy"', () {
      expect(texts.summaryBody(summary()), 'Nada para hoy');
    });
  });
}
