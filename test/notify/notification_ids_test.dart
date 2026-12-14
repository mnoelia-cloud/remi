import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/notify/notification_ids.dart';

PlannedAlert alert(String id, DateTime at, [AlertKind kind = AlertKind.vencimiento]) =>
    PlannedAlert(reminderId: id, at: at, kind: kind);

void main() {
  test('FNV-1a de 32 bits da los valores de referencia', () {
    expect(fnv1a32(''), 0x811c9dc5);
    expect(fnv1a32('a'), 0xe40c292c);
    expect(fnv1a32('foobar'), 0xbf9cf968);
  });

  test('el mismo aviso da siempre el mismo id, dentro de su rango', () {
    final a = alert('r1', DateTime(2026, 12, 13, 9));
    final id = NotificationIds.alertId(a);
    expect(NotificationIds.alertId(alert('r1', DateTime(2026, 12, 13, 9))), id);
    expect(NotificationIds.isAlert(id), isTrue);
    expect(NotificationIds.isSnooze(id), isFalse);
    expect(id, lessThan(0x80000000));
  });

  test('cambiar hora, tipo o recordatorio cambia el id', () {
    final base = NotificationIds.alertId(alert('r1', DateTime(2026, 12, 13, 9)));
    expect(NotificationIds.alertId(alert('r1', DateTime(2026, 12, 13, 10))), isNot(base));
    expect(
      NotificationIds.alertId(alert('r1', DateTime(2026, 12, 13, 9), AlertKind.antes)),
      isNot(base),
    );
    expect(NotificationIds.alertId(alert('r2', DateTime(2026, 12, 13, 9))), isNot(base));
  });

  test('la clave no lleva títulos, solo id, hora de pared y tipo', () {
    expect(
      NotificationIds.alertKey(alert('abc', DateTime(2026, 1, 2, 3, 4, 5), AlertKind.insistir)),
      'abc|2026-01-02T03:04:05|insistir',
    );
  });

  test('pospuesto: un id por recordatorio, en su propio rango', () {
    final id = NotificationIds.snoozeId('r1');
    expect(NotificationIds.snoozeId('r1'), id);
    expect(NotificationIds.snoozeId('r2'), isNot(id));
    expect(NotificationIds.isSnooze(id), isTrue);
    expect(NotificationIds.isAlert(id), isFalse);
    expect(id, lessThanOrEqualTo(0x7FFFFFFF));
  });

  test('los ids fijos no se cruzan con los rangos manejados', () {
    for (final id in [
      NotificationIds.summary,
      NotificationIds.summaryLater,
      NotificationIds.test,
      NotificationIds.trayHint,
    ]) {
      expect(NotificationIds.isManaged(id), isFalse);
    }
  });

  test('assign no repite ids y no depende del orden', () {
    final alerts = [
      for (var i = 0; i < 300; i++) alert('r${i % 17}', DateTime(2026, 12, 13 + i ~/ 17, 8 + i % 10)),
    ];
    final forward = NotificationIds.assign(alerts);
    final backward = NotificationIds.assign(alerts.reversed);
    expect(forward, backward);
    expect(forward.values.toSet().length, forward.length);
    for (final a in alerts) {
      // Sin choques, coincide con alertId.
      expect(forward[NotificationIds.alertKey(a)], NotificationIds.alertId(a));
    }
  });
}
