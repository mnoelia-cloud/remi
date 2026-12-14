import 'package:flutter_test/flutter_test.dart';
import 'package:remi/notify/notification_action.dart';

void main() {
  group('payloads', () {
    test('solo llevan el id del recordatorio, codificado', () {
      expect(NotificationPayloads.view('abc'), 'remi:ver:abc');
      expect(NotificationPayloads.done('a:b c'), 'remi:hecho:a%3Ab%20c');
      expect(NotificationPayloads.snooze('x'), 'remi:posponer:x');
    });
  });

  group('respuestas de Windows (todo en actionId)', () {
    test('botones Hecho y Posponer', () {
      expect(
        parseNotificationResponse(actionId: 'remi:hecho:a%3Ab', payload: 'remi:hecho:a%3Ab'),
        const ParsedResponse(ResponseKind.hecho, 'a:b'),
      );
      expect(
        parseNotificationResponse(actionId: NotificationPayloads.snooze('r1')),
        const ParsedResponse(ResponseKind.posponer, 'r1'),
      );
    });

    test('resumen: Abrir y Recordar a las 8:00', () {
      expect(
        parseNotificationResponse(actionId: NotificationPayloads.open),
        const ParsedResponse(ResponseKind.abrir),
      );
      expect(
        parseNotificationResponse(actionId: NotificationPayloads.remindAt8),
        const ParsedResponse(ResponseKind.recordar8),
      );
    });
  });

  group('respuestas de Android (botón corto + payload)', () {
    test('Hecho y Posponer toman el id del payload', () {
      expect(
        parseNotificationResponse(actionId: 'hecho', payload: 'remi:ver:r9'),
        const ParsedResponse(ResponseKind.hecho, 'r9'),
      );
      expect(
        parseNotificationResponse(actionId: 'posponer', payload: 'remi:ver:r9'),
        const ParsedResponse(ResponseKind.posponer, 'r9'),
      );
    });

    test('sin payload válido no hay acción', () {
      expect(parseNotificationResponse(actionId: 'hecho'), isNull);
      expect(parseNotificationResponse(actionId: 'hecho', payload: 'otra cosa'), isNull);
    });

    test('botones del resumen', () {
      expect(
        parseNotificationResponse(actionId: 'abrir', payload: 'remi:resumen'),
        const ParsedResponse(ResponseKind.abrir),
      );
      expect(
        parseNotificationResponse(actionId: 'recordar8', payload: 'remi:resumen'),
        const ParsedResponse(ResponseKind.recordar8),
      );
    });
  });

  group('tocar el cuerpo', () {
    test('aviso y resumen', () {
      expect(
        parseNotificationResponse(payload: 'remi:ver:r1'),
        const ParsedResponse(ResponseKind.ver, 'r1'),
      );
      expect(
        parseNotificationResponse(actionId: '', payload: 'remi:resumen'),
        const ParsedResponse(ResponseKind.resumen),
      );
    });

    test('textos ajenos o rotos se ignoran', () {
      for (final bad in ['', 'remi:', 'remi:nada:1', 'remi:ver:', 'remi:ver:%', 'otra:ver:1']) {
        expect(parseNotificationResponse(payload: bad), isNull, reason: bad);
      }
      expect(parseNotificationResponse(actionId: 'desconocido', payload: 'remi:ver:1'), isNull);
    });
  });

  test('ParsedResponse viaja entre isolates', () {
    const r = ParsedResponse(ResponseKind.posponer, 'id-1');
    expect(ParsedResponse.decode(r.encode()), r);
    expect(ParsedResponse.decode(const ParsedResponse(ResponseKind.abrir).encode()),
        const ParsedResponse(ResponseKind.abrir));
    expect(ParsedResponse.decode('no es json'), isNull);
    expect(ParsedResponse.decode(42), isNull);
  });

  test('NotificationAction se guarda y se lee', () {
    final a = NotificationAction(
      NotificationActionKind.hecho,
      reminderId: 'r1',
      at: DateTime.fromMillisecondsSinceEpoch(1765600000000),
    );
    expect(NotificationAction.fromJson(a.toJson()), a);
    expect(NotificationAction.fromJson({'k': 'otro', 't': 1}), isNull);
    expect(NotificationAction.fromJson('x'), isNull);
  });

  group('vencimiento de la repetición (occurrence)', () {
    final occurrence = DateTime(2026, 12, 14, 20, 30);

    test('va en el payload y en los botones, después del id', () {
      final view = NotificationPayloads.view('a:b', occurrence);
      expect(view, startsWith('remi:ver:a%3Ab:'));
      expect(parseNotificationResponse(payload: view),
          ParsedResponse(ResponseKind.ver, 'a:b', occurrence));
      // Windows: el botón trae todo.
      expect(parseNotificationResponse(actionId: NotificationPayloads.done('r1', occurrence)),
          ParsedResponse(ResponseKind.hecho, 'r1', occurrence));
      expect(parseNotificationResponse(actionId: NotificationPayloads.snooze('r1', occurrence)),
          ParsedResponse(ResponseKind.posponer, 'r1', occurrence));
      // Android: botón corto y el vencimiento sale del payload.
      expect(parseNotificationResponse(actionId: 'hecho', payload: view),
          ParsedResponse(ResponseKind.hecho, 'a:b', occurrence));
    });

    test('payloads viejos (sin vencimiento) siguen andando, y uno roto se ignora', () {
      expect(parseNotificationResponse(payload: 'remi:hecho:r1'),
          const ParsedResponse(ResponseKind.hecho, 'r1'));
      expect(parseNotificationResponse(payload: 'remi:hecho:r1:basura'),
          const ParsedResponse(ResponseKind.hecho, 'r1'));
    });

    test('ParsedResponse y NotificationAction lo conservan', () {
      final r = ParsedResponse(ResponseKind.hecho, 'r1', occurrence);
      expect(ParsedResponse.decode(r.encode()), r);
      expect(ParsedResponse.decode(r.encode())!.occurrence, occurrence);

      final a = NotificationAction(
        NotificationActionKind.hecho,
        reminderId: 'r1',
        at: DateTime.fromMillisecondsSinceEpoch(1765600000000),
        occurrence: occurrence,
        id: NotificationAction.newId(),
      );
      final back = NotificationAction.fromJson(a.toJson())!;
      expect(back, a);
      expect(back.occurrence, occurrence);
      expect(back.id, a.id);
      expect(back.needsAcknowledge, isTrue);
      expect(NotificationAction(NotificationActionKind.abrir, at: DateTime(2026)).needsAcknowledge,
          isFalse);
    });

    test('ids nuevos: distintos y sin datos del recordatorio', () {
      final ids = {for (var i = 0; i < 200; i++) NotificationAction.newId()};
      expect(ids, hasLength(200));
      expect(ids.every((id) => RegExp(r'^[0-9a-z-]+$').hasMatch(id)), isTrue);
    });
  });
}
