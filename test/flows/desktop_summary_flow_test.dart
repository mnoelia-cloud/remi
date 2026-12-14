// Fase 1, de punta a punta con RemiApp y la bandeja de la PC (puertos falsos):
// el resumen de las 00:00 sale con Remi bloqueado, una sola vez por día, sin
// títulos; también al encender la PC (tarea programada con --resumen).
// Tope por prueba: si algo se traba, falla en vez de colgar `flutter test`.
@Timeout(Duration(minutes: 2))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_ids.dart';
import 'package:remi/notify/notification_plan.dart' show Notice, NoticeStyle;

import 'flow_harness.dart';

const _titles = ['Tarjeta', 'Visa', 'Cumpleaños', 'Ana', 'Marcos', 'Pasaporte', 'Gas'];

List<Reminder> _samples() => [
      item('visa', 'Tarjeta Visa', due: day(-2), type: ReminderType.factura, allDay: true, amountCents: 5432100),
      item('ana', 'Cumpleaños de Ana', due: day(1, 18), type: ReminderType.fecha),
      item('marcos', 'Pagarle a Marcos', due: day(1), type: ReminderType.debo, allDay: true, amountCents: 1200000),
      item('pas', 'Pasaporte', due: day(10), type: ReminderType.documento, allDay: true),
      item('gas', 'Gas', due: day(1), type: ReminderType.factura, allDay: true, status: ReminderStatus.hecho),
    ];

List<Notice> _summaries(Harness h) =>
    [for (final n in h.notifyPlatform.shown) if (n.id == NotificationIds.summary) n];

void _expectNoTitles(Notice n) {
  final text = '${n.title}\n${n.body}';
  for (final t in _titles) {
    expect(text, isNot(contains(t)), reason: 'el resumen no debe decir "$t"');
  }
  expect(text, isNot(contains(r'$')));
}

void main() {
  setUpAll(initTimeZones);

  testWidgets('a las 00:00, con Remi bloqueado, sale el resumen una sola vez y sin títulos', (tester) async {
    final h = Harness(initial: _samples());
    final shell = h.makeShell();
    await pumpApp(tester, h, withShell: true);
    await shell.init(const []);
    expect(_summaries(h), isEmpty, reason: 'abrir Remi normalmente no muestra el resumen');

    await firstRunThroughUi(tester);
    h.tray!.select('Bloquear');
    await settle(tester);
    expect(find.text('Remi está bloqueado'), findsOneWidget);
    expect(h.vault.isOpen, isFalse);

    // Llega la medianoche con Remi bloqueado.
    h.clock.jumpTo(day(1, 0, 0).add(const Duration(seconds: 30)));
    await shell.tick();
    await settle(tester);
    final first = _summaries(h);
    expect(first, hasLength(1));
    expect(first.single.title, 'Remi · Resumen del día');
    expect(first.single.body, '2 para hoy · 1 vencido');
    expect(first.single.style, NoticeStyle.summary);
    _expectNoTitles(first.single);
    expect(h.vault.isOpen, isFalse, reason: 'el resumen no necesita abrir la base');
    expect(find.text('Remi está bloqueado'), findsOneWidget);

    // No se repite en el mismo día (ni por el temporizador ni a mano).
    await shell.tick();
    h.clock.jumpTo(day(1, 15));
    await shell.tick();
    expect(await shell.showDailySummaryIfDue(), isFalse);
    expect(_summaries(h), hasLength(1));

    // "Recordar a las 8:00": lo programa con el mismo texto discreto.
    h.clock.jumpTo(day(1, 0, 5));
    h.notifyPlatform.tap(const ParsedResponse(ResponseKind.recordar8));
    await settle(tester);
    final later = h.notifyPlatform.scheduled[NotificationIds.summaryLater]!;
    expect(later.at!.hour, 8);
    expect(later.body, '2 para hoy · 1 vencido');
    _expectNoTitles(later);

    // "Abrir" en el resumen muestra la ventana, pero Remi sigue pidiendo el PIN.
    h.notifyPlatform.tap(const ParsedResponse(ResponseKind.resumen));
    await settle(tester);
    expect(h.window!.calls, contains('mostrar'));
    expect(find.text('Remi está bloqueado'), findsOneWidget);
    expect(h.vault.isOpen, isFalse);

    // Al día siguiente sale otro, con las cuentas de ese día.
    h.clock.jumpTo(day(2, 0, 0).add(const Duration(seconds: 30)));
    await shell.tick();
    expect(_summaries(h), hasLength(2));
    expect(_summaries(h).last.body, '0 para hoy · 3 vencidos');

    await shell.dispose();
  });

  testWidgets('PC apagada a las 00:00: al encenderla, la tarea (--resumen) muestra el resumen con Remi bloqueado',
      (tester) async {
    final h = Harness(initial: _samples());
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    await closeApp(tester);

    // Se apagó la PC; se enciende al otro día a las 7:30.
    h.clock.jumpTo(day(1, 7, 30));
    final h2 = Harness(
      secureStore: h.secureStore,
      backup: h.backup,
      notifyStore: h.notifyStore,
      vault: h.vault,
      securityClock: h.securityClock,
      clock: h.clock,
    );
    final shell = h2.makeShell();
    await pumpApp(tester, h2, withShell: true);
    final sessions = h.vault.sessions.length;
    await shell.init(const ['--resumen']);
    await settle(tester);

    expect(find.text('Remi está bloqueado'), findsOneWidget);
    final shown = _summaries(h2);
    expect(shown, hasLength(1));
    expect(shown.single.body, '2 para hoy · 1 vencido');
    _expectNoTitles(shown.single);
    expect(h.vault.sessions.length, sessions, reason: 'no abrió la base');

    // La tarea vuelve a lanzar Remi (segunda instancia): no se repite.
    h2.window!.onSecondInstance!(const ['--resumen']);
    await settle(tester);
    expect(_summaries(h2), hasLength(1));

    // Inicio con Windows (--oculto) más tarde el mismo día: tampoco.
    expect(await shell.showDailySummaryIfDue(), isFalse);
    await shell.dispose();
  });

  testWidgets('"Salir" del menú de la bandeja cierra la base antes de salir', (tester) async {
    final h = Harness(initial: _samples());
    final shell = h.makeShell();
    await pumpApp(tester, h, withShell: true);
    await shell.init(const []);
    await firstRunThroughUi(tester);
    final session = h.vault.openSession!;

    h.tray!.select('Salir');
    await settle(tester);
    expect(session.closed, isTrue);
    expect(h.window!.calls.last, 'salir');
    expect(h.tray!.disposed, isTrue);
    await shell.dispose();
  });
}
