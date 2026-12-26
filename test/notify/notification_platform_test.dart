// Botones de Android y Windows que arma la plataforma real (sin plugin): el
// texto del botón "hecho" cambia según el tipo; los ids y los argumentos no.
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_plan.dart';
import 'package:remi/notify/notification_platform.dart';
import 'package:timezone/timezone.dart' as tz;

import 'fakes.dart';

void main() {
  setUpAll(initTimeZones);

  final occurrence = DateTime(2026, 12, 14, 20);

  Notice alert(ReminderType? type, {NoticeStyle style = NoticeStyle.alert}) => Notice(
        id: 0x10000001,
        at: tz.TZDateTime(buenosAires, 2026, 12, 14, 20),
        title: 'Tienes un recordatorio',
        body: 'Para ahora',
        payload: NotificationPayloads.view('r1', occurrence),
        style: style,
        reminderId: 'r1',
        current: true,
        occurrence: occurrence,
        reminderType: type,
      );

  test('el botón "hecho" lleva el nombre del tipo; ids y argumentos no cambian', () {
    const expected = {
      ReminderType.tarea: 'Hecho',
      ReminderType.fecha: 'Hecho',
      ReminderType.documento: 'Hecho',
      ReminderType.medicina: 'Tomada',
      ReminderType.factura: 'Pagado',
      ReminderType.debo: 'Pagado',
      ReminderType.meDeben: 'Me pagó',
      ReminderType.prestado: 'Me lo devolvieron',
    };
    for (final MapEntry(key: type, value: label) in expected.entries) {
      final medicine = type == ReminderType.medicina;
      final later = medicine ? 'Posponer 10 min' : 'Posponer 1 h';
      for (final style in [NoticeStyle.alert, NoticeStyle.snooze]) {
        final d = FlutterNotificationPlatform.detailsFor(alert(type, style: style));
        final android = d.android!.actions!;
        expect([for (final a in android) a.id], ['hecho', 'posponer'], reason: '$type');
        expect([for (final a in android) a.title], [label, later], reason: '$type');
        final windows = d.windows!.actions;
        expect([for (final a in windows) a.content], [label, later], reason: '$type');
        expect([for (final a in windows) a.arguments], [
          NotificationPayloads.done('r1', occurrence, medicine),
          NotificationPayloads.snooze('r1', occurrence, medicine),
        ]);
      }
    }
    // Sin tipo (por ejemplo, un pospuesto de una versión anterior): "Hecho".
    final unknown = FlutterNotificationPlatform.detailsFor(alert(null));
    expect(unknown.android!.actions!.first.title, 'Hecho');
  });

  test('el resumen sigue con "Abrir" y "Recordar a las 8:00"', () {
    final d = FlutterNotificationPlatform.detailsFor(const Notice(
      id: 1,
      title: 'Remi · Resumen del día',
      body: '1 para hoy',
      payload: NotificationPayloads.summary,
      style: NoticeStyle.summary,
    ));
    expect([for (final a in d.android!.actions!) (a.id, a.title)],
        [('abrir', 'Abrir'), ('recordar8', 'Recordar a las 8:00')]);
    expect([for (final a in d.windows!.actions) (a.content, a.arguments)], [
      ('Abrir', NotificationPayloads.open),
      ('Recordar a las 8:00', NotificationPayloads.remindAt8),
    ]);
  });

  test('discreto se ve en la pantalla de bloqueo; detallado, no', () {
    expect(FlutterNotificationPlatform.detailsFor(alert(ReminderType.debo)).android!.visibility,
        NotificationVisibility.public);
    final detailed = Notice(
      id: 2,
      title: 'Pagarle a Juan',
      body: 'Debo · ahora',
      payload: NotificationPayloads.view('r1'),
      style: NoticeStyle.alert,
      reminderId: 'r1',
      sensitive: true,
      reminderType: ReminderType.debo,
    );
    expect(FlutterNotificationPlatform.detailsFor(detailed).android!.visibility,
        NotificationVisibility.private);
  });
}
