// Fase 2 (Dinero): el mensaje para cobrar una deuda ("Me deben"), en la PC y
// en el celular. Tres tonos con el nombre y el saldo (no el monto original);
// WhatsApp con `whatsapp://send?phone=549…&text=…`, SMS solo en Android y
// Copiar; sin teléfono, un aviso y Copiar.
//
// RemiApp no deja pasar un `openUrl` falso hasta RemiHome (lo pide el plan
// para las pruebas; ver el informe), así que la mayoría de las pruebas montan
// RemiHome directo, con el repositorio en memoria real. Una prueba más usa
// RemiApp completo e intercepta url_launcher en su canal.
// Tope por prueba: si algo se traba, falla en vez de colgar `flutter test`.
@Timeout(Duration(minutes: 2))
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/data/data.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/theme/remi_theme.dart';
import 'package:remi/ui/mobile/mobile_home.dart' show ReminderDetailPage;
import 'package:remi/ui/money/money_actions.dart' show DebtMessageSheet, toneLabel;
import 'package:remi/ui/remi_home.dart';

import 'flow_harness.dart';

/// Hora fija de RemiHome: la deuda de Carla venció hace 3 días.
final DateTime _now = DateTime(2026, 12, 14, 10, 30);
final DateTime _carlaDue = DateTime(2026, 12, 11);

/// Quien abre WhatsApp o SMS en las pruebas: anota y no abre nada.
class _Opener {
  /// Si se pudo abrir (las pruebas lo cambian para simular que no hay WhatsApp).
  bool succeed = true;
  final List<Uri> opened = [];

  Future<bool> call(Uri uri) async {
    opened.add(uri);
    return succeed;
  }
}

InMemoryReminderRepository _repo() => InMemoryReminderRepository(
      deviceId: 'prueba',
      clock: () => _now,
      people: [
        person('p-carla', 'Carla Gómez', phone: '11 2345-6789'),
        person('p-juan', 'Juan Pérez'), // sin teléfono
      ],
      initial: [
        // $ 300, ya pagó $ 100: el mensaje habla de los $ 200 que faltan.
        item('d-carla', 'Carla me debe', due: _carlaDue, allDay: true, type: ReminderType.meDeben, amountCents: 30000, personId: 'p-carla', list: 'Dinero'),
        item('d-juan', 'Juan me debe', due: DateTime(2026, 12, 12), allDay: true, type: ReminderType.meDeben, amountCents: 5000, currency: 'USD', personId: 'p-juan', list: 'Dinero'),
        item('d-yo', 'Pagarle a Juan', due: DateTime(2026, 12, 13), allDay: true, type: ReminderType.debo, amountCents: 8000, personId: 'p-juan', list: 'Dinero'),
      ],
      payments: [payment('pg-1', 'd-carla', 10000, DateTime(2026, 12, 1, 18))],
    );

Future<InMemoryReminderRepository> _pumpHome(WidgetTester tester, _Opener opener, {Size size = pcSize}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _repo();
  addTearDown(repo.close);
  await tester.pumpWidget(MaterialApp(
    theme: remiTheme(),
    locale: remiLocale,
    supportedLocales: remiSupportedLocales,
    localizationsDelegates: remiLocalizationsDelegates,
    home: RemiHome(repository: repo, money: repo, settings: repo, clock: () => _now, openUrl: opener.call),
  ));
  await settle(tester);
  return repo;
}

/// Guarda lo que se copia al portapapeles.
class _Clipboard {
  _Clipboard(WidgetTester tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') text = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  }

  String? text;
}

Finder _inSheet(Finder f) => find.descendant(of: find.byType(DebtMessageSheet), matching: f);

String _preview(WidgetTester tester) =>
    tester.widget<TextField>(_inSheet(find.byType(TextField))).controller!.text;

String _carlaMessage(MessageTone tone) => debtMessage(
      tone: tone,
      personName: 'Carla Gómez',
      balanceCents: 20000,
      currency: 'ARS',
      due: _carlaDue,
      now: _now,
    );

/// Abre "Mensaje" desde el detalle de [title] (ya a la vista o en la lista).
Future<void> _openMessage(WidgetTester tester, String title) async {
  await tapText(tester, title);
  await tapFinder(tester, inDetail(find.text('Mensaje')));
  expect(find.byType(DebtMessageSheet), findsOneWidget);
}

/// Los tres tonos, con el nombre y el saldo; termina en "Amable".
Future<void> _checkTones(WidgetTester tester) async {
  expect(_inSheet(find.text('† | Mensaje para Carla Gómez')), findsOneWidget);
  expect(_preview(tester), _carlaMessage(MessageTone.amable), reason: 'empieza amable');
  for (final tone in [MessageTone.furioso, MessageTone.aristocratico, MessageTone.amable]) {
    await tapFinder(tester, _inSheet(find.widgetWithText(ChoiceChip, toneLabel(tone))));
    final text = _preview(tester);
    expect(text, _carlaMessage(tone), reason: tone.name);
    expect(text, contains('Carla Gómez'), reason: '${tone.name}: el nombre');
    expect(text, contains(r'$ 200'), reason: '${tone.name}: el saldo, no el monto original');
    expect(text, isNot(contains(r'$ 300')), reason: tone.name);
    expect(text, contains('hace 3 días'), reason: '${tone.name}: cuánto hace que venció');
    expect(text, isNot(contains('{')), reason: '${tone.name}: sin marcas sin reemplazar');
  }
}

void main() {
  setUpAll(() {
    initTimeZones();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  testWidgets('PC (Android ancho): tres tonos, WhatsApp, SMS y Copiar con el texto editado', (tester) async {
    final opener = _Opener();
    final clip = _Clipboard(tester);
    await _pumpHome(tester, opener);
    await _openMessage(tester, 'Carla me debe');
    await _checkTones(tester);

    // WhatsApp con el texto tal como se ve.
    final amable = _preview(tester);
    await tapFinder(tester, _inSheet(find.text('WhatsApp')));
    final w = opener.opened.single;
    expect(w.toString(), startsWith('whatsapp://send?phone=5491123456789&text='));
    expect(w.queryParameters['phone'], '5491123456789');
    expect(w.queryParameters['text'], amable);
    expect(_inSheet(find.text('Se abrió WhatsApp con el mensaje. Tú decides si lo envías.')), findsOneWidget);

    // Se puede cambiar antes de mandarlo.
    const mine = r'Carla, ¿me pasás los $ 200? 50% & gracias';
    await tester.enterText(_inSheet(find.byType(TextField)), mine);
    await tapFinder(tester, _inSheet(find.text('WhatsApp')));
    expect(opener.opened.last.queryParameters['text'], mine);

    // SMS (en Android).
    await tapFinder(tester, _inSheet(find.text('SMS')));
    final s = opener.opened.last;
    expect(s.scheme, 'sms');
    expect(s.toString(), startsWith('sms:+5491123456789?body='));
    expect(s.queryParameters['body'], mine);

    await tapFinder(tester, _inSheet(find.text('Copiar')));
    expect(clip.text, mine);
    expect(_inSheet(find.text('Mensaje copiado.')), findsOneWidget);
    expect(opener.opened.every((u) => u.scheme == 'whatsapp' || u.scheme == 'sms'), isTrue);
  });

  testWidgets('Windows: WhatsApp y Copiar, sin SMS', (tester) async {
    final opener = _Opener();
    await _pumpHome(tester, opener);
    await _openMessage(tester, 'Carla me debe');
    expect(_inSheet(find.text('WhatsApp')), findsOneWidget);
    expect(_inSheet(find.text('Copiar')), findsOneWidget);
    expect(_inSheet(find.text('SMS')), findsNothing);
    await tapFinder(tester, _inSheet(find.text('WhatsApp')));
    expect(opener.opened.single.scheme, 'whatsapp');
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('sin teléfono: avisa y Copiar sigue andando; si WhatsApp no abre, también avisa', (tester) async {
    final opener = _Opener();
    final clip = _Clipboard(tester);
    await _pumpHome(tester, opener);

    // Juan no tiene teléfono (y su deuda es en dólares).
    await _openMessage(tester, 'Juan me debe');
    expect(_inSheet(find.text('† | Mensaje para Juan Pérez')), findsOneWidget);
    expect(_preview(tester), contains(r'US$ 50'));
    await tapFinder(tester, _inSheet(find.text('WhatsApp')));
    expect(opener.opened, isEmpty, reason: 'sin teléfono no se abre nada');
    expect(_inSheet(find.text('No hay un teléfono guardado. Copia el mensaje o agrega el teléfono en Personas.')),
        findsOneWidget);
    await tapFinder(tester, _inSheet(find.text('SMS')));
    expect(opener.opened, isEmpty);
    await tapFinder(tester, _inSheet(find.text('Copiar')));
    expect(clip.text, _preview(tester));
    expect(_inSheet(find.text('Mensaje copiado.')), findsOneWidget);
    await tapFinder(tester, _inSheet(find.byTooltip('Cerrar')));
    expect(find.byType(DebtMessageSheet), findsNothing);

    // Carla tiene teléfono, pero WhatsApp no se pudo abrir.
    opener.succeed = false;
    await _openMessage(tester, 'Carla me debe');
    await tapFinder(tester, _inSheet(find.text('WhatsApp')));
    expect(opener.opened, hasLength(1));
    expect(_inSheet(find.text('No se pudo abrir WhatsApp. Copia el mensaje y pégalo en el chat.')), findsOneWidget);
    await tapFinder(tester, _inSheet(find.byTooltip('Cerrar')));

    // "Debo" no tiene mensaje para cobrar.
    await tapText(tester, 'Pagarle a Juan');
    expect(inDetail(find.text('Registrar pago')), findsOneWidget);
    expect(inDetail(find.text('Mensaje')), findsNothing);
  });

  testWidgets('celular: hoja con los tres tonos, WhatsApp, SMS y Copiar', (tester) async {
    final opener = _Opener();
    final clip = _Clipboard(tester);
    await _pumpHome(tester, opener, size: phoneSize);
    await tapText(tester, 'Carla me debe');
    expect(find.byType(ReminderDetailPage), findsOneWidget);
    await tapFinder(tester, inDetail(find.text('Mensaje')));
    expect(find.byType(BottomSheet), findsOneWidget, reason: 'en el celular es una hoja');
    await _checkTones(tester);

    await tapFinder(tester, _inSheet(find.text('WhatsApp')));
    expect(opener.opened.single.toString(), startsWith('whatsapp://send?phone=5491123456789&text='));
    expect(opener.opened.single.queryParameters['text'], _carlaMessage(MessageTone.amable));
    await tapFinder(tester, _inSheet(find.text('SMS')));
    expect(opener.opened.last.toString(), startsWith('sms:+5491123456789?body='));
    await tapFinder(tester, _inSheet(find.text('Copiar')));
    expect(clip.text, _carlaMessage(MessageTone.amable));
  });

  testWidgets('RemiApp completo: WhatsApp pasa por url_launcher con whatsapp://send?phone=549…', (tester) async {
    final launched = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') launched.add((call.arguments as Map)['url'] as String);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    final h = Harness(
      people: [person('p-carla', 'Carla Gómez', phone: '11 2345-6789')],
      initial: [
        item('d-carla', 'Carla me debe', due: day(-3), allDay: true, type: ReminderType.meDeben, amountCents: 30000, personId: 'p-carla', list: 'Dinero'),
      ],
      payments: [payment('pg-1', 'd-carla', 10000, day(-5, 18))],
    );
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    await _openMessage(tester, 'Carla me debe');
    expect(_preview(tester), contains(r'$ 200'));
    expect(_preview(tester), contains('Carla Gómez'));
    await tapFinder(tester, _inSheet(find.text('WhatsApp')));
    expect(launched, hasLength(1), reason: 'RemiApp usa el abridor de verdad (url_launcher)');
    final uri = Uri.parse(launched.single);
    expect(launched.single, startsWith('whatsapp://send?phone=5491123456789&text='));
    expect(uri.queryParameters['text'], _preview(tester));
    expect(_inSheet(find.text('Se abrió WhatsApp con el mensaje. Tú decides si lo envías.')), findsOneWidget);
  });
}
