// Fase 2 (Dinero): pagos parciales, mensaje para cobrar, personas, ojito,
// pestaña Dinero del celular, vista Deudas de la PC y abrir desde un aviso.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/ui/editor/reminder_editor.dart';
import 'package:remi/ui/format.dart';
import 'package:remi/ui/mobile/mobile_home.dart';
import 'package:remi/ui/money/contact_links.dart';
import 'package:remi/ui/money/money_actions.dart';
import 'package:remi/ui/widgets/reminder_detail.dart';

import 'fake_repository.dart';
import 'ui_test_helpers.dart';

Finder _inDetail(Finder f) => find.descendant(of: find.byType(ReminderDetailView), matching: f);

Finder _inDialog(Finder f) => find.descendant(of: find.byType(Dialog).last, matching: f);

Finder _alert(Finder f) => find.descendant(of: find.byType(AlertDialog).last, matching: f);

Finder _field(String label) => find.widgetWithText(TextField, label);

/// Carla ya pagó $ 50 de $ 200 (el 1 de diciembre).
Payment _carlaPaid() => Payment(id: 'p1', reminderId: 'carla', amountCents: 5000, date: DateTime(2026, 12, 1));

void main() {
  group('teléfono y enlaces', () {
    test('normalizePhone deja solo dígitos con 549 para la Argentina', () {
      expect(normalizePhone('11 2345-6789'), '5491123456789');
      expect(normalizePhone('(011) 2345-6789'), '5491123456789');
      expect(normalizePhone('+54 9 11 2345 6789'), '5491123456789');
      expect(normalizePhone('+54 11 2345 6789'), '5491123456789');
      expect(normalizePhone('0054 9 11 2345 6789'), '5491123456789');
      expect(normalizePhone('351 555 1234'), '5493515551234');
      expect(normalizePhone('+1 (555) 123-4567'), '15551234567');
      expect(normalizePhone('54 11 2345 6789'), '5491123456789');
    });

    test('normalizePhone quita el "15" de los celulares argentinos', () {
      // Buenos Aires (código de 2 dígitos).
      expect(normalizePhone('011 15 2345 6789'), '5491123456789');
      expect(normalizePhone('11 15 2345-6789'), '5491123456789');
      expect(normalizePhone('(011) 15-2345-6789'), '5491123456789');
      expect(normalizePhone('+54 11 15 2345 6789'), '5491123456789');
      // Córdoba (351, 3 dígitos).
      expect(normalizePhone('0351 15 555 1234'), '5493515551234');
      expect(normalizePhone('351 15 555-1234'), '5493515551234');
      expect(normalizePhone('+54 351 15 555 1234'), '5493515551234');
      // Bariloche (2944, 4 dígitos).
      expect(normalizePhone('02944 15 12 3456'), '5492944123456');
      expect(normalizePhone('2944 15 123456'), '5492944123456');
      // Un número de 10 dígitos que tiene "15" en otro lugar no se toca.
      expect(normalizePhone('11 1515 1515'), '5491115151515');
      expect(normalizePhone(''), '');
      expect(normalizePhone('sin número'), '');
    });

    test('WhatsApp y SMS llevan el texto codificado', () {
      final w = whatsappUri('5491123456789', 'Hola Carla, ¿todo bien? 50% & más');
      expect(w.scheme, 'whatsapp');
      expect(w.toString(), startsWith('whatsapp://send?phone=5491123456789&text=Hola%20Carla%2C%20'));
      expect(w.queryParameters['text'], 'Hola Carla, ¿todo bien? 50% & más');
      final s = smsUri('5491123456789', 'Hola Carla');
      expect(s.toString(), 'sms:+5491123456789?body=Hola%20Carla');
    });

    test('el abridor de verdad rechaza cualquier enlace que no sea WhatsApp o SMS', () async {
      expect(isContactLink(Uri.parse('whatsapp://send?phone=1')), isTrue);
      expect(isContactLink(Uri.parse('sms:+1')), isTrue);
      expect(isContactLink(Uri.parse('https://example.com')), isFalse);
      expect(await openContactLink(Uri.parse('https://example.com')), isFalse);
      expect(await openContactLink(Uri.parse('mailto:alguien@example.com')), isFalse);
    });
  });

  group('PC', () {
    testWidgets('Deudas por persona, con totales y la tarjeta en pesos', (tester) async {
      await pumpRemi(tester);
      expect(find.text(r'$ 350'), findsOneWidget); // tarjeta Deudas
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Deudas: ')));
      await tester.pumpAndSettle();
      expect(find.text('por persona'), findsOneWidget);
      expect(find.bySemanticsLabel(r'Carla, te debe $ 200'), findsOneWidget);
      expect(find.bySemanticsLabel(r'Marcos, le debes $ 120'), findsOneWidget);
      expect(find.bySemanticsLabel('Sin persona, 1'), findsOneWidget);
      expect(find.text(r'Te deben $ 350'), findsOneWidget);
      expect(find.text(r'Debes $ 120'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('la tarjeta Deudas suma "+ US\$" si también hay dólares', (tester) async {
      final repo = sampleRepository();
      await repo.save(Reminder(
        id: 'usd',
        type: ReminderType.meDeben,
        title: 'Ana te debe',
        due: DateTime(2026, 12, 20),
        updatedAt: DateTime.utc(2026),
        amountCents: 5000,
        currency: 'USD',
      ));
      await pumpRemi(tester, repo: repo);
      expect(find.text(r'$ 350 + US$'), findsOneWidget);
      expect(find.bySemanticsLabel(r'Deudas: $ 350, más dólares'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Deudas: ')));
      await tester.pumpAndSettle();
      expect(find.text(r'Te deben $ 350 + US$ 50'), findsOneWidget);
      expect(find.text(r'US$ 50'), findsWidgets);
    });

    testWidgets('detalle de deuda: saldo, progreso, historial y botones', (tester) async {
      await pumpRemi(tester, repo: sampleRepository(payments: [_carlaPaid()]));
      // Carla está primera (vencida): su detalle se ve a la derecha.
      expect(_inDetail(find.text(r'$ 150')), findsOneWidget);
      expect(_inDetail(find.text(r'Te debe, de $ 200 · 25 % pagado')), findsOneWidget);
      expect(_inDetail(find.text('Historial')), findsOneWidget);
      expect(_inDetail(find.text(r'−$ 50')), findsOneWidget);
      expect(_inDetail(find.text('1 dic')), findsOneWidget);
      expect(_inDetail(find.text('Carla')), findsOneWidget); // fila Persona
      for (final b in ['Me pagó', 'Registrar pago', 'Mensaje', 'Posponer', 'Editar', 'Borrar']) {
        expect(_inDetail(find.text(b)), findsOneWidget, reason: b);
      }

      // "Debo": sin "Mensaje".
      await tapVisible(tester, find.text('Pagarle a Marcos'));
      expect(_inDetail(find.text(r'Debes, de $ 120 · 0 % pagado')), findsOneWidget);
      expect(_inDetail(find.text('Registrar pago')), findsOneWidget);
      expect(_inDetail(find.text('Mensaje')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el historial va del pago más nuevo al más viejo', (tester) async {
      final later = Payment(id: 'p2', reminderId: 'carla', amountCents: 2000, date: DateTime(2026, 12, 5));
      await pumpRemi(tester, repo: sampleRepository(payments: [_carlaPaid(), later]));
      final newest = tester.getTopLeft(_inDetail(find.text('5 dic'))).dy;
      final oldest = tester.getTopLeft(_inDetail(find.text('1 dic'))).dy;
      expect(newest, lessThan(oldest));
      expect(_inDetail(find.text(r'Te debe, de $ 200 · 35 % pagado')), findsOneWidget);
    });

    testWidgets('registrar un pago parcial, deshacer y saldar la deuda', (tester) async {
      final repo = await pumpRemi(tester, repo: sampleRepository(payments: [_carlaPaid()]));
      await tester.tap(_inDetail(find.text('Registrar pago')));
      await tester.pumpAndSettle();
      expect(find.text('Registrar pago'), findsWidgets);
      // El saldo como sugerencia y la fecha de hoy.
      expect(_alert(find.text('150')), findsOneWidget);
      expect(_alert(find.text('Hoy')), findsOneWidget);
      await tester.enterText(_alert(_field('Monto del pago')), '50');
      await tester.enterText(_alert(_field('Nota (opcional)')), 'Transferencia');
      await tester.tap(_alert(find.text('Guardar')));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('addPayment:carla:5000'));
      expect(find.text(r'Pago de $ 50 registrado'), findsOneWidget);
      expect(_inDetail(find.text(r'$ 100')), findsOneWidget);
      expect(_inDetail(find.text('Transferencia')), findsOneWidget);
      final added = repo.payments.singleWhere((p) => p.note == 'Transferencia');
      expect(added.date, testNow);

      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'deletePayment:${added.id}');
      expect(_inDetail(find.text(r'$ 150')), findsOneWidget);

      // Pagar todo el saldo completa la deuda.
      await tester.tap(_inDetail(find.text('Registrar pago')));
      await tester.pumpAndSettle();
      await tester.tap(_alert(find.text('Guardar')));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('addPayment:carla:15000'));
      expect(find.text('Pago registrado. Ya no te debe nada'), findsOneWidget);
      expect(repo.item('carla')!.status, ReminderStatus.hecho);

      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(repo.item('carla')!.status, ReminderStatus.activo);
    });

    testWidgets('el monto del pago se valida', (tester) async {
      final repo = await pumpRemi(tester);
      await tester.tap(_inDetail(find.text('Registrar pago')));
      await tester.pumpAndSettle();
      await tester.enterText(_alert(_field('Monto del pago')), 'mucho');
      await tester.tap(_alert(find.text('Guardar')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Escribe un monto válido'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('addPayment')), isEmpty);
      await tester.tap(_alert(find.text('Cancelar')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('borrar un pago del historial y deshacer', (tester) async {
      final repo = await pumpRemi(tester, repo: sampleRepository(payments: [_carlaPaid()]));
      await tester.tap(find.byTooltip('Borrar pago del 1 dic'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('deletePayment:p1'));
      expect(find.text('Pago borrado'), findsOneWidget);
      expect(_inDetail(find.text('Historial')), findsNothing);
      expect(_inDetail(find.text(r'$ 200')), findsOneWidget);

      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'addPayment:carla:5000');
      final back = repo.payments.single;
      expect(back.id, isNot('p1'));
      expect(back.date, DateTime(2026, 12, 1));
      expect(_inDetail(find.text(r'$ 150')), findsOneWidget);
    });

    testWidgets('Mensaje: tres tonos, WhatsApp con el teléfono, SMS y Copiar', (tester) async {
      final opener = FakeOpener();
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

      await pumpRemi(tester, repo: sampleRepository(payments: [_carlaPaid()]), opener: opener);
      await tester.tap(_inDetail(find.text('Mensaje')));
      await tester.pumpAndSettle();
      expect(find.text('† | Mensaje para Carla'), findsOneWidget);
      for (final tone in ['Amable', 'Furioso (de juego)', 'Aristocrático']) {
        expect(find.widgetWithText(ChoiceChip, tone), findsOneWidget, reason: tone);
      }
      String preview() => tester.widget<TextField>(_inDialog(find.byType(TextField))).controller!.text;
      String expected(MessageTone tone) => debtMessage(
        tone: tone,
        personName: 'Carla',
        balanceCents: 15000,
        currency: 'ARS',
        due: DateTime(2026, 12, 10),
        now: testNow,
      );
      expect(preview(), expected(MessageTone.amable));
      expect(preview(), contains(r'$ 150'));

      await tester.tap(find.widgetWithText(ChoiceChip, 'Furioso (de juego)'));
      await tester.pumpAndSettle();
      expect(preview(), expected(MessageTone.furioso));

      // "Otra versión": otra variante del mismo tono.
      final before = preview();
      await tester.tap(_inDialog(find.text('Otra versión')));
      await tester.pumpAndSettle();
      expect(preview(), isNot(before));
      final variants = [
        for (var v = 0; v < debtMessageVariants(MessageTone.furioso); v++)
          debtMessage(
            tone: MessageTone.furioso,
            personName: 'Carla',
            balanceCents: 15000,
            currency: 'ARS',
            due: DateTime(2026, 12, 10),
            now: testNow,
            variant: v,
          ),
      ];
      expect(variants, contains(preview()));

      // Se puede cambiar antes de mandarlo.
      await tester.enterText(_inDialog(find.byType(TextField)), 'Carla, ¿me pasás los 150?');
      await tester.tap(_inDialog(find.text('WhatsApp')));
      await tester.pumpAndSettle();
      final w = opener.opened.single;
      expect(w.scheme, 'whatsapp');
      expect(w.queryParameters['phone'], '5491123456789');
      expect(w.queryParameters['text'], 'Carla, ¿me pasás los 150?');
      expect(find.textContaining('Se abrió WhatsApp'), findsOneWidget);

      // En las pruebas la plataforma es Android: hay SMS.
      await tester.tap(_inDialog(find.text('SMS')));
      await tester.pumpAndSettle();
      expect(opener.opened.last.toString(), startsWith('sms:+5491123456789?body=Carla'));

      await tester.tap(_inDialog(find.text('Copiar')));
      await tester.pumpAndSettle();
      expect(copied, 'Carla, ¿me pasás los 150?');
      expect(find.text('Mensaje copiado.'), findsOneWidget);
    });

    testWidgets('Mensaje: sin teléfono o si WhatsApp no abre, avisa y ofrece Copiar', (tester) async {
      final opener = FakeOpener(succeed: false);
      await pumpRemi(tester, opener: opener);
      // Juan no tiene persona (ni teléfono).
      await tapVisible(tester, find.text('Juan te debe'));
      await tester.tap(_inDetail(find.text('Mensaje')));
      await tester.pumpAndSettle();
      // Sin persona: el título no sirve de nombre ("Me deben la cena"); saluda "che".
      expect(find.text('† | Mensaje'), findsOneWidget);
      expect(_inDialog(find.text('Juan te debe')), findsOneWidget);
      final juan = tester.widget<TextField>(_inDialog(find.byType(TextField))).controller!.text;
      expect(
        juan,
        debtMessage(
          tone: MessageTone.amable,
          personName: '',
          balanceCents: 15000,
          currency: 'ARS',
          due: DateTime(2026, 12, 18),
          now: testNow,
        ),
      );
      expect(juan.toLowerCase(), contains('che'));
      expect(juan, isNot(contains('Juan')));
      await tester.tap(_inDialog(find.text('WhatsApp')));
      await tester.pumpAndSettle();
      expect(opener.opened, isEmpty);
      expect(find.textContaining('No hay un teléfono guardado'), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar').last);
      await tester.pumpAndSettle();

      // Carla tiene teléfono, pero WhatsApp no se pudo abrir.
      await tapVisible(tester, find.text('Carla te debe').first);
      await tester.tap(_inDetail(find.text('Mensaje')));
      await tester.pumpAndSettle();
      await tester.tap(_inDialog(find.text('WhatsApp')));
      await tester.pumpAndSettle();
      expect(opener.opened, hasLength(1));
      expect(find.textContaining('No se pudo abrir WhatsApp. Copia el mensaje'), findsOneWidget);
    });

    testWidgets('Windows: el mensaje no ofrece SMS', (tester) async {
      await pumpRemi(tester);
      await tester.tap(_inDetail(find.text('Mensaje')));
      await tester.pumpAndSettle();
      expect(_inDialog(find.text('WhatsApp')), findsOneWidget);
      expect(_inDialog(find.text('SMS')), findsNothing);
      expect(_inDialog(find.text('Copiar')), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('el ojito oculta todos los montos y se recuerda', (tester) async {
      final repo = await pumpRemi(tester, repo: sampleRepository(payments: [_carlaPaid()]));
      expect(find.bySemanticsLabel(r'Deudas: $ 300'), findsOneWidget); // tarjeta: el saldo
      await tester.tap(find.byTooltip('Ocultar montos'));
      await tester.pumpAndSettle();
      expect(repo.settings[kSettingHideAmounts], 'si');
      expect(find.byTooltip('Mostrar montos'), findsOneWidget);
      expect(find.textContaining(r'$ '), findsNothing);
      expect(find.text('••••'), findsWidgets);
      expect(_inDetail(find.text('Te debe, de •••• · 25 % pagado')), findsOneWidget);
      expect(find.bySemanticsLabel('Deudas: monto oculto'), findsOneWidget);

      // En el cuadro de pago el monto no viene escrito.
      await tester.tap(_inDetail(find.text('Registrar pago')));
      await tester.pumpAndSettle();
      expect(_alert(find.text('150')), findsNothing);
      await tester.tap(_alert(find.text('Cancelar')));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Mostrar montos'));
      await tester.pumpAndSettle();
      expect(repo.settings[kSettingHideAmounts], 'no');
      expect(find.bySemanticsLabel(r'Deudas: $ 300'), findsOneWidget);
    });

    testWidgets('con el ojito cerrado la vista previa del mensaje va tapada', (tester) async {
      final opener = FakeOpener();
      final repo = sampleRepository(payments: [_carlaPaid()])..settings[kSettingHideAmounts] = 'si';
      await pumpRemi(tester, repo: repo, opener: opener);
      await tester.tap(_inDetail(find.text('Mensaje')));
      await tester.pumpAndSettle();
      expect(_inDialog(find.byType(TextField)), findsNothing);
      expect(_inDialog(find.text('Mensaje oculto')), findsOneWidget);
      expect(find.textContaining(r'$ '), findsNothing);

      // WhatsApp manda el texto de verdad aunque esté tapado.
      await tester.tap(_inDialog(find.text('WhatsApp')));
      await tester.pumpAndSettle();
      expect(opener.opened.single.queryParameters['text'], contains(r'$ 150'));
      expect(find.textContaining(r'$ '), findsNothing);

      // Cambiar de tono no lo destapa.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Aristocrático'));
      await tester.pumpAndSettle();
      expect(_inDialog(find.text('Mensaje oculto')), findsOneWidget);

      await tester.tap(_inDialog(find.text('Mostrar mensaje')));
      await tester.pumpAndSettle();
      final shown = tester.widget<TextField>(_inDialog(find.byType(TextField))).controller!.text;
      expect(shown, contains(r'$ 150'));
      await tester.enterText(_inDialog(find.byType(TextField)), 'Hola Carla');
      await tester.tap(_inDialog(find.text('WhatsApp')));
      await tester.pumpAndSettle();
      expect(opener.opened.last.queryParameters['text'], 'Hola Carla');
    });

    testWidgets('cerrar el ojito con el aviso del pago a la vista tapa su monto', (tester) async {
      await pumpRemi(tester);
      await tester.tap(_inDetail(find.text('Registrar pago')));
      await tester.pumpAndSettle();
      await tester.enterText(_alert(_field('Monto del pago')), '50');
      await tester.tap(_alert(find.text('Guardar')));
      await tester.pumpAndSettle();
      expect(find.text(r'Pago de $ 50 registrado'), findsOneWidget);
      await tester.tap(find.byTooltip('Ocultar montos'));
      await tester.pumpAndSettle();
      expect(find.text(r'Pago de $ 50 registrado'), findsNothing);
      expect(find.text('Pago de •••• registrado'), findsOneWidget);
      expect(find.textContaining(r'$ '), findsNothing);
      await tester.tap(find.byTooltip('Mostrar montos'));
      await tester.pumpAndSettle();
      expect(find.text(r'Pago de $ 50 registrado'), findsOneWidget);
    });

    testWidgets('mientras no se lee la preferencia, los montos van ocultos', (tester) async {
      final repo = sampleRepository()..holdSettings = Completer<void>();
      await pumpRemi(tester, repo: repo);
      expect(find.text(r'$ 350'), findsNothing);
      expect(find.bySemanticsLabel('Deudas: monto oculto'), findsOneWidget);
      repo.holdSettings!.complete();
      await tester.pumpAndSettle();
      // No había nada guardado: a la vista.
      expect(find.text(r'$ 350'), findsOneWidget);
      expect(find.byTooltip('Ocultar montos'), findsOneWidget);
    });

    testWidgets('si se toca el ojito antes de leer la preferencia, manda esa elección', (tester) async {
      final repo = sampleRepository()
        ..settings[kSettingHideAmounts] = 'si'
        ..holdSettings = Completer<void>();
      await pumpRemi(tester, repo: repo);
      await tester.tap(find.byTooltip('Mostrar montos'));
      await tester.pumpAndSettle();
      expect(find.text(r'$ 350'), findsOneWidget);
      repo.holdSettings!.complete();
      await tester.pumpAndSettle();
      expect(find.text(r'$ 350'), findsOneWidget, reason: 'la lectura vieja ("si") no pisa la elección');
      expect(repo.settings[kSettingHideAmounts], 'no');
    });

    testWidgets('si no se puede leer la preferencia, los montos quedan a la vista', (tester) async {
      final repo = sampleRepository()
        ..settings[kSettingHideAmounts] = 'si'
        ..failSettings = true;
      await pumpRemi(tester, repo: repo);
      expect(find.text(r'$ 350'), findsOneWidget);
      expect(find.byTooltip('Ocultar montos'), findsOneWidget);
    });

    testWidgets('editor de una deuda con pagos: moneda fija y monto no menor que lo pagado', (tester) async {
      final repo = await pumpRemi(tester, repo: sampleRepository(payments: [_carlaPaid()]));
      await tapVisible(tester, _inDetail(find.text('Editar')));
      expect(find.text('Tiene pagos registrados'), findsOneWidget);
      for (final chip in [r'Pesos ($)', r'Dólares (US$)']) {
        expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, chip)).onSelected, isNull, reason: chip);
      }

      await tester.enterText(_field('Monto'), '30');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text(r'Ya pagó $ 50: el monto no puede ser menor'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('save:')), isEmpty);

      // Igual a lo pagado se puede (el repositorio la completa).
      await tester.enterText(_field('Monto'), '50');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('save:carla'));
      expect(repo.item('carla')!.amountCents, 5000);
    });

    testWidgets('con el ojito cerrado, el error del monto no dice cuánto pagó', (tester) async {
      final repo = sampleRepository(payments: [_carlaPaid()])..settings[kSettingHideAmounts] = 'si';
      await pumpRemi(tester, repo: repo);
      await tapVisible(tester, _inDetail(find.text('Editar')));
      await tester.enterText(_field('Monto'), '30');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('El monto no puede ser menor que lo ya pagado'), findsOneWidget);
    });

    testWidgets(r'en Hechos, una deuda saldada muestra su monto, no "$ 0"', (tester) async {
      final repo = await pumpRemi(tester, repo: sampleRepository(payments: [_carlaPaid()]));
      await tapVisible(tester, _inDetail(find.text('Me pagó')));
      expect(repo.item('carla')!.status, ReminderStatus.hecho);
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Hechos: ')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Carla te debe').first);
      expect(_inDetail(find.text(r'$ 200')), findsOneWidget);
      expect(find.text(r'$ 0'), findsNothing);
      expect(_inDetail(find.text(r'Te debe, de $ 200 · 100 % pagado')), findsOneWidget);
    });

    testWidgets('si se guardó "ocultos", Remi empieza con los montos ocultos', (tester) async {
      final repo = sampleRepository()..settings[kSettingHideAmounts] = 'si';
      await pumpRemi(tester, repo: repo);
      expect(find.text(r'$ 350'), findsNothing);
      expect(find.text('••••'), findsWidgets);
      expect(find.byTooltip('Mostrar montos'), findsOneWidget);
    });

    testWidgets('Personas desde la barra lateral: editar y borrar', (tester) async {
      final repo = await pumpRemi(tester);
      await tapVisible(tester, find.bySemanticsLabel('Personas'));
      expect(_inDialog(find.text('Carla')), findsOneWidget);
      expect(_inDialog(find.text('Marcos')), findsOneWidget);
      expect(find.textContaining('no lee los contactos'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel(RegExp(r'^Carla\. 11 2345-6789 · 1 deuda activa')));
      await tester.pumpAndSettle();
      expect(find.text('Editar persona'), findsOneWidget);
      await tester.enterText(_alert(_field('Teléfono (opcional)')), '351 555 1234');
      await tester.enterText(_alert(_field('Notas (opcional)')), 'Prima');
      await tester.tap(_alert(find.text('Guardar')));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('savePerson:p-carla'));
      final carla = repo.people.singleWhere((p) => p.id == 'p-carla');
      expect(carla.phone, '351 555 1234');
      expect(carla.notes, 'Prima');

      await tester.tap(find.bySemanticsLabel(RegExp(r'^Marcos')));
      await tester.pumpAndSettle();
      await tester.tap(_alert(find.text('Borrar persona')));
      await tester.pumpAndSettle();
      expect(find.text('¿Borrar a Marcos?'), findsOneWidget);
      await tester.tap(_alert(find.text('Borrar')));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('deletePerson:p-marcos'));
      expect(repo.item('marcos')!.personId, isNull);
      expect(_inDialog(find.text('Marcos')), findsNothing);
    });

    testWidgets('abrir un recordatorio desde un aviso lo elige y muestra su detalle', (tester) async {
      final opens = StreamController<String>();
      addTearDown(opens.close);
      await pumpRemi(tester, openReminder: opens.stream);
      expect(_inDetail(find.text('Luz')), findsNothing);
      opens.add('luz');
      await tester.pumpAndSettle();
      expect(_inDetail(find.text('Luz')), findsOneWidget);
    });

    testWidgets('Windows angosta: abrir desde un aviso abre el detalle deslizable', (tester) async {
      final opens = StreamController<String>();
      addTearDown(opens.close);
      await pumpRemi(tester, size: const Size(800, 700), openReminder: opens.stream);
      opens.add('alq');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Cerrar detalle'), findsOneWidget);
      expect(_inDetail(find.text('Alquiler')), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('sin MoneyRepository no hay ojito, Personas ni pagos', (tester) async {
      await pumpRemi(tester, withMoney: false);
      expect(find.byTooltip('Ocultar montos'), findsNothing);
      expect(find.bySemanticsLabel('Personas'), findsNothing);
      expect(_inDetail(find.text('Registrar pago')), findsNothing);
      expect(_inDetail(find.text('Me pagó')), findsOneWidget);
      expect(find.text(r'$ 350'), findsOneWidget);
    });
  });

  test('displayAmount: saldo de las deudas activas y monto original de las hechas', () {
    final debt = sampleForTests().firstWhere((r) => r.id == 'carla');
    expect(displayAmount(debt, [_carlaPaid()]), 15000);
    expect(displayAmount(debt.copyWith(status: ReminderStatus.hecho), [_carlaPaid()]), 20000);
  });

  group('celular', () {
    testWidgets('Me deben ordena por moneda y saldo, sin sumar monedas', (tester) async {
      final repo = FakeReminderRepository(
        [
          for (final (id, person, cents, cur) in const [
            ('d-bob', 'p-bob', 900000, 'USD'),
            ('d-ana', 'p-ana', 5000, 'ARS'),
            ('d-eva', 'p-eva', 20000, 'ARS'),
          ])
            Reminder(
              id: id,
              type: ReminderType.meDeben,
              title: '$id debe',
              due: DateTime(2026, 12, 20),
              updatedAt: DateTime.utc(2026),
              amountCents: cents,
              currency: cur,
              personId: person,
            ),
        ],
        const [Person(id: 'p-ana', name: 'Ana'), Person(id: 'p-bob', name: 'Bob'), Person(id: 'p-eva', name: 'Eva')],
      );
      await pumpRemi(tester, repo: repo, size: phoneSize);
      await tester.tap(find.text('Dinero'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bob'));
      await tester.pumpAndSettle();
      double y(String name) => tester.getTopLeft(find.text(name)).dy;
      // Pesos primero (Eva $ 200, Ana $ 50) y después dólares (Bob US$ 9.000).
      expect(y('Eva'), lessThan(y('Ana')));
      expect(y('Ana'), lessThan(y('Bob')));
    });

    testWidgets('Dinero: totales, Me deben por persona, Debo y Facturas del mes', (tester) async {
      await pumpRemi(tester, size: phoneSize);
      await tester.tap(find.text('Dinero'));
      await tester.pumpAndSettle();
      expect(find.text('Te deben'), findsOneWidget);
      expect(find.text(r'$ 350'), findsOneWidget);
      expect(find.text('Debes'), findsOneWidget);
      expect(find.text(r'$ 120'), findsOneWidget);
      expect(find.text('Facturas por pagar'), findsOneWidget);
      expect(find.text(r'$ 365'), findsOneWidget);
      expect(find.text(r'$ 18'), findsOneWidget);
      for (final chip in ['Me deben', 'Debo', 'Facturas del mes']) {
        expect(find.widgetWithText(ChoiceChip, chip), findsOneWidget, reason: chip);
      }

      // Me deben: Carla (persona) y Juan (sin persona).
      await tester.ensureVisible(find.text('Carla'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(r'Carla. 1 deuda. $ 200'), findsOneWidget);
      await tester.ensureVisible(find.text('Juan te debe'));
      expect(find.bySemanticsLabel('Sin persona, 1'), findsOneWidget);

      // Tocar a Carla muestra sus deudas.
      await tapVisible(tester, find.bySemanticsLabel(r'Carla. 1 deuda. $ 200'));
      expect(find.text('11 2345-6789'), findsOneWidget);
      expect(find.text(r'Te debe $ 200'), findsOneWidget);
      expect(find.text('Carla te debe'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();

      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Debo'));
      expect(find.bySemanticsLabel(r'Marcos. 1 deuda. $ 120'), findsOneWidget);

      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Facturas del mes'));
      for (final t in ['Factura de teléfono', 'Alquiler', 'Luz', 'Gas']) {
        expect(find.text(t, skipOffstage: false), findsOneWidget, reason: t);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Dinero sin MoneyRepository muestra un aviso', (tester) async {
      await pumpRemi(tester, size: phoneSize, withMoney: false);
      await tester.tap(find.text('Dinero'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Dinero no está disponible'), findsOneWidget);
      expect(find.byTooltip('Ocultar montos'), findsNothing);
    });

    testWidgets('ojito en Dinero y "Ocultar montos" en Ajustes', (tester) async {
      final repo = await pumpRemi(tester, size: phoneSize);
      await tester.tap(find.text('Dinero'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ocultar montos'));
      await tester.pumpAndSettle();
      expect(repo.settings[kSettingHideAmounts], 'si');
      expect(find.text(r'$ 350'), findsNothing);
      expect(find.text('••••'), findsWidgets);

      await tester.tap(find.text('Hoy'));
      await tester.pumpAndSettle();
      expect(find.text(r'$ 25'), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'^Factura de teléfono\. Factura\. Monto oculto')), findsOneWidget);

      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      final toggle = find.widgetWithText(SwitchListTile, 'Ocultar montos');
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
      await tapVisible(tester, toggle);
      expect(repo.settings[kSettingHideAmounts], 'no');
      expect(find.textContaining('Fase 2'), findsNothing);
    });

    testWidgets('Personas desde Ajustes', (tester) async {
      await pumpRemi(tester, size: phoneSize);
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Personas'));
      expect(find.text('Carla'), findsOneWidget);
      expect(find.text('Marcos'), findsOneWidget);
      await tester.tap(find.text('Nueva persona'));
      await tester.pumpAndSettle();
      await tester.tap(_alert(find.text('Guardar')));
      await tester.pumpAndSettle();
      expect(find.text('Escribe el nombre'), findsOneWidget);
    });

    testWidgets('detalle de deuda en el celular: registrar pago y mensaje', (tester) async {
      final repo = await pumpRemi(tester, size: phoneSize);
      await tapVisible(tester, find.text('Carla te debe'));
      expect(find.byType(ReminderDetailPage), findsOneWidget);
      expect(find.text(r'Te debe, de $ 200 · 0 % pagado'), findsOneWidget);
      await tapVisible(tester, find.text('Registrar pago'));
      await tester.enterText(_alert(_field('Monto del pago')), '20');
      await tester.tap(_alert(find.text('Guardar')));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('addPayment:carla:2000'));
      expect(find.text(r'Te debe, de $ 200 · 10 % pagado'), findsOneWidget);
      // El aviso de abajo tapa los botones: se cierra.
      ScaffoldMessenger.of(tester.element(find.byType(ReminderDetailPage))).hideCurrentSnackBar();
      await tester.pumpAndSettle();

      await tapVisible(tester, find.text('Mensaje'));
      expect(find.byType(DebtMessageSheet), findsOneWidget);
      expect(find.text('† | Mensaje para Carla'), findsOneWidget);
    });

    testWidgets('abrir un recordatorio desde un aviso abre su detalle', (tester) async {
      final opens = StreamController<String>();
      addTearDown(opens.close);
      await pumpRemi(tester, size: phoneSize, openReminder: opens.stream);
      opens.add('luz');
      await tester.pumpAndSettle();
      expect(find.byType(ReminderDetailPage), findsOneWidget);
      expect(find.text('Luz'), findsWidgets);
    });

    testWidgets('editor: moneda y persona (con "Nueva persona")', (tester) async {
      final repo = await pumpRemi(tester, size: phoneSize);
      await tester.tap(find.bySemanticsLabel('Nuevo recordatorio'));
      await tester.pumpAndSettle();
      expect(find.byType(ReminderEditor), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Me deben'));
      await tester.pumpAndSettle();
      expect(find.textContaining('fase 2'), findsNothing);
      await tester.enterText(_field('Título'), 'Ana me debe');
      await tester.enterText(_field('Monto'), '200');
      await tapVisible(tester, find.widgetWithText(ChoiceChip, r'Dólares (US$)'));
      expect(find.text(r'US$ '), findsOneWidget);

      expect(find.widgetWithText(ChoiceChip, 'Carla'), findsOneWidget);
      await tapVisible(tester, find.text('Nueva persona'));
      await tester.enterText(_alert(_field('Nombre')), 'Ana');
      await tester.enterText(_alert(_field('Teléfono (opcional)')), '11 5555 0000');
      await tester.tap(_alert(find.text('Guardar')));
      await tester.pumpAndSettle();
      final ana = repo.people.singleWhere((p) => p.name == 'Ana');
      expect(ana.phone, '11 5555 0000');
      final chip = find.widgetWithText(ChoiceChip, 'Ana');
      expect(tester.widget<ChoiceChip>(chip).selected, isTrue);

      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      final r = repo.items.singleWhere((x) => x.title == 'Ana me debe');
      expect(r.currency, 'USD');
      expect(r.amountCents, 20000);
      expect(r.personId, ana.id);
    });

    testWidgets('editor: cambiar la persona de una deuda o quitarla', (tester) async {
      final repo = await pumpRemi(tester);
      await tester.tap(_inDetail(find.text('Editar')));
      await tester.pumpAndSettle();
      final carla = find.widgetWithText(ChoiceChip, 'Carla');
      expect(tester.widget<ChoiceChip>(carla).selected, isTrue);
      await tapVisible(tester, carla); // tocar la elegida la quita
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repo.item('carla')!.personId, isNull);
      expect(repo.item('carla')!.currency, 'ARS');
    });
  });
}
