import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/ui/format.dart';

Reminder _r(DateTime due, {bool allDay = false, ReminderStatus status = ReminderStatus.activo}) => Reminder(
  id: 'x',
  type: ReminderType.tarea,
  title: 'Algo',
  due: due,
  allDay: allDay,
  status: status,
  updatedAt: DateTime.utc(2026),
);

void main() {
  final now = DateTime(2026, 12, 12, 8); // sábado

  group('fechas en español', () {
    test('fecha larga y corta', () {
      expect(longDate(DateTime(2026, 12, 12)), 'sábado 12 de diciembre');
      expect(shortDate(DateTime(2026, 12, 15)), 'mar 15 dic');
      expect(shortDate(DateTime(2027, 3, 1), now: now), 'lun 1 mar 2027');
      expect(longDate(DateTime(2027, 1, 5), now: now), 'martes 5 de enero de 2027');
      expect(hm(DateTime(2026, 1, 1, 8, 5)), '08:05');
      expect(capitalize('sábado'), 'Sábado');
    });

    test('fechas relativas de las filas', () {
      expect(relativeDue(_r(DateTime(2026, 12, 10), allDay: true), now), 'hace 2 días');
      expect(relativeDue(_r(DateTime(2026, 12, 11), allDay: true), now), 'ayer');
      expect(relativeDue(_r(DateTime(2026, 12, 12, 8)), now), '08:00');
      expect(relativeDue(_r(DateTime(2026, 12, 12), allDay: true), now), 'hoy');
      expect(relativeDue(_r(DateTime(2026, 12, 13), allDay: true), now), 'mañana');
      expect(relativeDue(_r(DateTime(2026, 12, 13, 9, 30)), now), 'mañana 09:30');
      expect(relativeDue(_r(DateTime(2026, 12, 15), allDay: true), now), 'mar 15 dic');
      expect(relativeDue(_r(DateTime(2027, 1, 5), allDay: true), now), 'en 24 días');
      expect(relativeDue(_r(DateTime(2027, 3, 1), allDay: true), now), 'lun 1 mar 2027');
    });

    test('días de calendario sin errores por cambio de hora', () {
      expect(dayDiff(DateTime(2026, 3, 28, 23), DateTime(2026, 3, 29, 1)), 1);
      expect(dayDiff(DateTime(2026, 10, 25, 0, 30), DateTime(2026, 10, 24, 23)), -1);
    });

    test('vencido solo si está activo y es de antes de hoy', () {
      expect(isOverdue(_r(DateTime(2026, 12, 11, 23, 59)), now), isTrue);
      expect(isOverdue(_r(DateTime(2026, 12, 12, 0)), now), isFalse);
      expect(isOverdue(_r(DateTime(2026, 12, 1), status: ReminderStatus.hecho), now), isFalse);
    });

    test('línea del detalle', () {
      expect(dueLine(_r(DateTime(2026, 12, 10), allDay: true), now), 'jue 10 dic · todo el día · hace 2 días');
      expect(dueLine(_r(DateTime(2026, 12, 12, 10, 30)), now), 'sáb 12 dic · 10:30 · hoy');
      expect(dueLine(_r(DateTime(2027, 1, 5), allDay: true), now), 'mar 5 ene 2027 · todo el día');
    });
  });

  group('montos', () {
    test('formato español', () {
      expect(formatMoney(123450), r'$ 1.234,50');
      expect(formatMoney(30000), r'$ 300');
      expect(formatMoney(15000000), r'$ 150.000');
      expect(formatMoney(100000000), r'$ 1.000.000');
      expect(formatMoney(-10000), r'−$ 100');
      expect(formatMoney(5), r'$ 0,05');
      expect(formatMoney(20000, currency: 'USD'), r'US$ 200');
      expect(formatMoney(1000, currency: 'EUR'), 'EUR 10');
      expect(currencySymbol('USD'), r'US$');
      expect(currencySymbol('ARS'), r'$');
    });

    test('lectura de lo que escribe la persona', () {
      expect(parseMoneyCents('1.234,50'), 123450);
      expect(parseMoneyCents('1,234.50'), 123450);
      expect(parseMoneyCents('1234.5'), 123450);
      expect(parseMoneyCents(r'$ 40'), 4000);
      expect(parseMoneyCents(r'US$ 200'), 20000);
      expect(parseMoneyCents('40,5'), 4050);
      expect(parseMoneyCents('1.234'), 123400);
      expect(parseMoneyCents('1.234.567'), 123456700);
      expect(parseMoneyCents(',5'), 50);
      expect(parseMoneyCents(''), isNull);
      expect(parseMoneyCents('abc'), isNull);
      expect(parseMoneyCents('0'), isNull);
      expect(parseMoneyCents('-5'), isNull);
      expect(parseMoneyCents('1.23.4'), isNull);
      expect(parseMoneyCents('12,345'), 1234500);
    });

    test('texto para el campo', () {
      expect(moneyInputText(123450), '1234,50');
      expect(moneyInputText(4000), '40');
      expect(parseMoneyCents(moneyInputText(98765)), 98765);
    });
  });

  group('repeticiones y avisos', () {
    test('repeticiones', () {
      final due = DateTime(2026, 12, 19);
      expect(describeRepeat(RepeatRule.none, due), isNull);
      expect(describeRepeat(const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 19), due), 'Cada mes, el día 19');
      expect(describeRepeat(const RepeatRule(freq: RepeatFreq.mensual), due), 'Cada mes, el día 19');
      expect(describeRepeat(const RepeatRule(freq: RepeatFreq.diaria), due), 'Cada día');
      expect(describeRepeat(const RepeatRule(freq: RepeatFreq.diaria, interval: 3), due), 'Cada 3 días');
      expect(
        describeRepeat(const RepeatRule(freq: RepeatFreq.semanal, interval: 2, weekdays: [1, 4]), due),
        'Cada 2 semanas (lun y jue)',
      );
      expect(
        describeRepeat(RepeatRule(freq: RepeatFreq.anual, until: DateTime(2030, 1, 5)), due),
        'Cada año, hasta el sáb 5 ene 2030',
      );
    });

    test('avisos por defecto y propios', () {
      final bill = Reminder(
        id: 'b',
        type: ReminderType.factura,
        title: 'Luz',
        due: DateTime(2026, 12, 19),
        updatedAt: DateTime.utc(2026),
      );
      expect(describeAlerts(bill), '3 días antes · el día');
      expect(describeAlerts(bill.copyWith(alertOffsetsMinutes: [1440, 0])), '1 día antes · a la hora');
      expect(describeAlerts(bill.copyWith(alertOffsetsMinutes: [])), 'Sin avisos');
      expect(describeOffset(120), '2 h antes');
      expect(describeOffset(90), '90 min antes');
      expect(describeOffset(2 * 1440), '2 días antes');
      expect(describeOffset(-7 * 1440), '1 semana después');
      for (final t in ReminderType.values) {
        expect(defaultAlertsText(t), isNotEmpty);
      }
    });
  });
}
