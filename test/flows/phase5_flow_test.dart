// Fase 5 de punta a punta con RemiApp completo y dobles (dueño: qa-tester):
// medicinas (tres tomas, stock, avisos), prestados, documentos con foto y
// calendario. El reloj de la base, de la pantalla y de los avisos es el mismo.
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:remi/domain/doses.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_ids.dart';
import 'package:remi/notify/notification_service.dart';
import 'package:remi/security/platform.dart';
import 'package:remi/ui/mobile/mobile_home.dart' show RemiTabBar;
import 'package:remi/ui/widgets/reminder_row.dart' show ReminderRow;

import 'comfort_photo_flow_test.dart' show FakePicker;
import 'flow_harness.dart';

const _private = 'Vitaminazeta';

Reminder med({
  String title = _private,
  DateTime? due,
  List<int> times = const [8 * 60, 14 * 60, 20 * 60],
  int units = 1,
  int warn = 5,
}) =>
    Reminder(
      id: 'med',
      type: ReminderType.medicina,
      title: title,
      due: due ?? day(0, 8),
      updatedAt: DateTime.utc(2026),
      repeat: const RepeatRule(freq: RepeatFreq.diaria),
      doseTimes: times,
      doseUnits: units,
      stockWarnDays: warn,
      listName: 'Salud',
    );

/// Arnés con un solo reloj (hoy a las [hour]:[minute]) para base, app y avisos.
Harness harness(
  List<Reminder> items, {
  int hour = 7,
  int minute = 0,
  SecurityPlatform platform = SecurityPlatform.windows,
  List<Person> people = const [],
}) {
  final clock = ShiftClock()..jumpTo(day(0, hour, minute));
  return Harness(
    platform: platform,
    clock: clock,
    vault: MemoryVault(initial: items, people: people, clock: clock.call),
  );
}

Future<void> start(WidgetTester tester, Harness h, {Size size = pcSize}) async {
  await pumpApp(tester, h, size: size, appClock: h.clock.call);
  await firstRunThroughUi(tester);
}

/// Primer valor de un `watch`. No sirve `.first`: su cancelación termina en la
/// zona real y, dentro de `testWidgets`, la prueba queda colgada.
Future<List<T>> snapshot<T>(Stream<List<T>> stream) {
  final done = Completer<List<T>>();
  late final StreamSubscription<List<T>> sub;
  sub = stream.listen((v) {
    if (done.isCompleted) return;
    done.complete(v);
    unawaited(sub.cancel());
  });
  return done.future;
}

Future<List<DoseEntry>> doses(Harness h) => snapshot(h.vault.store.watchDoses(reminderId: 'med'));

Future<List<DoseEntry>> takes(Harness h) async => [
      for (final d in await doses(h))
        if (d.kind == DoseKind.tomada || d.kind == DoseKind.salteada) d,
    ];

/// Ningún texto de ningún aviso (programado o mostrado) nombra nada privado.
void expectDiscreet(Harness h, List<String> secrets) {
  for (final n in [...h.notifyPlatform.scheduled.values, ...h.notifyPlatform.shown]) {
    for (final s in secrets) {
      expect('${n.title} ${n.body} ${n.payload}', isNot(contains(s)), reason: 'aviso ${n.id}');
    }
  }
}

/// Hora de pared de un aviso programado, "8:10" (los minutos sin cero).
String hhmm(DateTime? at) => at == null ? '' : '${at.hour}:${at.minute}';

ParsedResponse tomada(DateTime occurrence) => ParsedResponse(ResponseKind.hecho, 'med', occurrence, true);

final Finder tomadaButton = find.widgetWithText(FilledButton, 'Tomada');

void main() {
  setUpAll(initTimeZones);

  group('medicinas', () {
    testWidgets('tres tomas en un día, con Deshacer: una sola fila y el historial completo', (tester) async {
      final h = harness([med()]);
      await start(tester, h);
      expect(h.scheduledFor('med').map((n) => n.occurrence), containsAll([day(0, 8), day(0, 14), day(0, 20)]));

      // Primera: con el círculo de la fila, y Deshacer.
      await tapCheckButton(tester, _private);
      await waitSnack(tester);
      expect(find.textContaining('Toma anotada. La próxima: '), findsOneWidget);
      expect((await h.vault.read('med'))!.due, day(0, 14));
      expect(h.scheduledFor('med').map((n) => n.occurrence), isNot(contains(day(0, 8))));
      await tapText(tester, 'Deshacer');
      expect((await h.vault.read('med'))!.due, day(0, 8));
      expect(await takes(h), isEmpty);

      // Las tres desde el detalle.
      await tapText(tester, _private);
      for (final next in [day(0, 14), day(0, 20), day(1, 8)]) {
        await tapFinder(tester, inDetail(tomadaButton));
        await waitSnack(tester);
        expect((await h.vault.read('med'))!.due, next);
      }
      expect((await takes(h)).map((d) => d.at), [day(0, 8), day(0, 14), day(0, 20)]);
      expect((await h.vault.all()).where((r) => !r.deleted), hasLength(1), reason: 'una toma no crea otra fila');
      expect((await h.vault.read('med'))!.status, ReminderStatus.activo);

      // Deshacer la tercera.
      await tapText(tester, 'Deshacer');
      expect((await h.vault.read('med'))!.due, day(0, 20));
      expect((await takes(h)).map((d) => d.at), [day(0, 8), day(0, 14)]);
      expectDiscreet(h, [_private]);
    });

    testWidgets('stock: se carga, baja con cada toma y avisa que hay que comprar una vez al día', (tester) async {
      // 3 por día: con 16 alcanza 5 días (avisa); con 21, 7 (no avisa).
      final h = harness([med()]);
      await start(tester, h);
      await tapText(tester, _private);
      await tapFinder(tester, inDetail(find.text('Cargar stock')));
      await tester.enterText(inAlert(field('Unidades que compraste')), '19');
      await tapFinder(tester, inAlert(find.text('Guardar')));
      await waitSnack(tester);
      expect(inDetail(find.textContaining('Quedan 19 (para 6 días)')), findsOneWidget);
      expect(find.textContaining('Hay que comprar'), findsNothing);
      expect(h.notifyPlatform.shown.where((n) => n.id == NotificationIds.restock), isEmpty);

      for (var i = 0; i < 3; i++) {
        await tapFinder(tester, inDetail(tomadaButton));
        await waitSnack(tester);
      }
      expect(inDetail(find.textContaining('Hay que comprar. Quedan 16 (para 5 días)')), findsOneWidget);
      var restock = h.notifyPlatform.shown.where((n) => n.id == NotificationIds.restock).toList();
      expect(restock, hasLength(1));
      expect(restock.single.title, 'Revisa tu stock');
      expect('${restock.single.title} ${restock.single.body}', isNot(contains('16')), reason: 'sin cantidades');
      expectDiscreet(h, [_private]);

      // Bloquear y entrar: el mismo día no vuelve a avisar.
      await lockWithButton(tester);
      await unlockWithPin(tester);
      restock = h.notifyPlatform.shown.where((n) => n.id == NotificationIds.restock).toList();
      expect(restock, hasLength(1));
    });

    testWidgets('"Tomada" desde el aviso, entregada dos veces: se anota una sola', (tester) async {
      final h = harness([med()], hour: 8, minute: 1, platform: SecurityPlatform.android);
      await h.vault.store.addStock('med', 10);
      await start(tester, h, size: phoneSize);
      for (var i = 0; i < 2; i++) {
        h.notifyPlatform.tap(tomada(day(0, 8)));
        await settle(tester);
      }
      expect((await takes(h)).map((d) => d.at), [day(0, 8)]);
      expect((await h.vault.read('med'))!.due, day(0, 14));
      expect(stockRemaining('med', await doses(h)), 9);
      expect(await h.notifyStore.read(NotificationService.pendingActionsKey), isNull, reason: 'confirmadas');
    });

    testWidgets('"Tomada" de una toma anterior (dos veces) no mueve la pendiente', (tester) async {
      final h = harness([med(due: day(0, 20))], hour: 15, platform: SecurityPlatform.android);
      await h.vault.store.addStock('med', 10);
      await start(tester, h, size: phoneSize);
      for (var i = 0; i < 2; i++) {
        h.notifyPlatform.tap(tomada(day(0, 14)));
        await settle(tester);
      }
      expect((await takes(h)).map((d) => d.at), [day(0, 14)]);
      expect((await h.vault.read('med'))!.due, day(0, 20));
      expect(stockRemaining('med', await doses(h)), 9);
    });

    testWidgets('"Tomada" con Remi bloqueado (dos veces): se aplica una vez al desbloquear', (tester) async {
      final h = harness([med()], hour: 8, minute: 1, platform: SecurityPlatform.android);
      await h.vault.store.addStock('med', 10);
      await start(tester, h, size: phoneSize);
      await lockWithButton(tester);

      h.notifyPlatform.tap(tomada(day(0, 8)));
      h.notifyPlatform.tap(tomada(day(0, 8)));
      await settle(tester);
      expect(await takes(h), isEmpty, reason: 'bloqueado no se toca la base');
      expect((await h.vault.read('med'))!.due, day(0, 8));

      await unlockWithPin(tester);
      await settle(tester);
      expect((await takes(h)).map((d) => d.at), [day(0, 8)]);
      expect((await h.vault.read('med'))!.due, day(0, 14));
      expect(stockRemaining('med', await doses(h)), 9);
      expect(await h.notifyStore.read(NotificationService.pendingActionsKey), isNull);
      expect(h.scheduledFor('med').map((n) => n.occurrence), isNot(contains(day(0, 8))));

      await lockWithButton(tester);
      await unlockWithPin(tester);
      expect(await takes(h), hasLength(1), reason: 'no se entrega de nuevo');
    });

    testWidgets('"Posponer 10 min" desde el aviso avisa 10 minutos después sin mover la toma', (tester) async {
      final h = harness([med()], hour: 8, minute: 1, platform: SecurityPlatform.android);
      await start(tester, h, size: phoneSize);
      h.notifyPlatform.tap(ParsedResponse(ResponseKind.posponer, 'med', day(0, 8), true));
      await settle(tester);
      final snooze = h.notifyPlatform.scheduled[NotificationIds.snoozeId('med')]!;
      expect(snooze.snoozeLabel, 'Posponer 10 min');
      expect(snooze.doneLabel, 'Tomada');
      expect(snooze.at!.hour * 60 + snooze.at!.minute, 8 * 60 + 11);
      expect((await h.vault.read('med'))!.due, day(0, 8));
      expect(await takes(h), isEmpty);
      expectDiscreet(h, [_private]);
    });

    testWidgets('toma pospuesta en la app y "Tomada" dos veces desde su aviso: se anota una sola', (tester) async {
      final h = harness([med()], hour: 8, platform: SecurityPlatform.android);
      await h.vault.store.addStock('med', 10);
      await start(tester, h, size: phoneSize);
      await tapText(tester, _private);
      await tapFinder(tester, find.widgetWithText(OutlinedButton, 'Posponer 10 min'));
      await waitSnack(tester);
      expect((await h.vault.read('med'))!.due, day(0, 8, 10));
      // Suena a la hora pospuesta, pero el aviso dice que es la toma de las 08:00.
      final notice = h.scheduledFor('med').singleWhere((n) => hhmm(n.at) == '8:10');
      expect(notice.occurrence, day(0, 8));
      expect(h.scheduledFor('med').where((n) => hhmm(n.at) == '8:0' && n.at!.day == today().day), isEmpty);
      expect(h.scheduledFor('med').map((n) => n.occurrence).where((o) => o == day(0, 8)), hasLength(1));

      h.clock.jumpTo(day(0, 8, 11));
      for (var i = 0; i < 2; i++) {
        h.notifyPlatform.tap(tomada(notice.occurrence!));
        await settle(tester);
      }
      expect(stockRemaining('med', await doses(h)), 9, reason: 'una toma pospuesta gasta stock una vez');
      expect((await takes(h)).map((d) => d.at), [day(0, 8)], reason: 'una toma pospuesta es una sola');
      expect((await h.vault.read('med'))!.due, day(0, 14));
    });

    testWidgets('toma pospuesta, "Tomada" en la app y después en su aviso ya mostrado: no se duplica', (tester) async {
      final h = harness([med()], hour: 8, platform: SecurityPlatform.android);
      await h.vault.store.addStock('med', 10);
      await start(tester, h, size: phoneSize);
      await tapText(tester, _private);
      await tapFinder(tester, find.widgetWithText(OutlinedButton, 'Posponer 10 min'));
      await waitSnack(tester);
      // Suena a las 08:10; la persona la anota en Remi y después toca el aviso que quedó.
      final notice = h.scheduledFor('med').singleWhere((n) => hhmm(n.at) == '8:10');
      h.clock.jumpTo(day(0, 8, 11));
      await tapFinder(tester, inDetail(tomadaButton));
      await waitSnack(tester);
      // El aviso actual lleva la hora de la toma; un aviso con la hora pospuesta
      // tampoco debe duplicar.
      for (final occurrence in [notice.occurrence!, day(0, 8, 10)]) {
        h.notifyPlatform.tap(tomada(occurrence));
        await settle(tester);
      }
      expect(stockRemaining('med', await doses(h)), 9, reason: 'una toma gasta stock una vez');
      expect((await takes(h)).map((d) => d.at), [day(0, 8)]);
    });

    for (final locked in [false, true]) {
      final how = locked ? 'con Remi bloqueado' : 'con Remi abierto';
      testWidgets('"Tomada" del aviso de las 08:00 cuando la de las 20:00 ya la dio por terminada, $how',
          (tester) async {
        // Un solo día de tratamiento (no se repite): la de las 20:00 es la última.
        final h = harness([med().copyWith(repeat: RepeatRule.none)], platform: SecurityPlatform.android);
        await h.vault.store.addStock('med', 10);
        await start(tester, h, size: phoneSize);
        h.clock.jumpTo(day(0, 20, 1));
        h.notifyPlatform.tap(tomada(day(0, 20)));
        await settle(tester);
        var r = (await h.vault.read('med'))!;
        expect(r.status, ReminderStatus.hecho);
        expect((await takes(h)).map((d) => d.at), [day(0, 20)]);
        final due = r.due;

        if (locked) await lockWithButton(tester);
        h.notifyPlatform.tap(tomada(day(0, 8)));
        h.notifyPlatform.tap(tomada(day(0, 8)));
        await settle(tester);
        if (locked) {
          expect(await takes(h), hasLength(1), reason: 'bloqueado no se toca la base');
          await unlockWithPin(tester);
          await settle(tester);
        }
        expect((await takes(h)).map((d) => d.at), [day(0, 8), day(0, 20)]);
        expect(stockRemaining('med', await doses(h)), 8);
        r = (await h.vault.read('med'))!;
        expect((r.status, r.due), (ReminderStatus.hecho, due), reason: 'no revive la medicina');
        expect(h.scheduledFor('med'), isEmpty);
        expect(await h.notifyStore.read(NotificationService.pendingActionsKey), isNull, reason: 'confirmadas');
        expect(tester.takeException(), isNull);
      });
    }

    group('toma pospuesta justo a la hora de otra toma', () {
      // La de las 08:00 sigue pendiente a las 13:00 y se pospone "1 hora": cae
      // justo en la de las 14:00.
      Future<Harness> postponedOnto14(WidgetTester tester) async {
        final h = harness([med()], hour: 13, platform: SecurityPlatform.android);
        await h.vault.store.addStock('med', 10);
        await start(tester, h, size: phoneSize);
        await tapText(tester, _private);
        await tapFinder(tester, find.widgetWithText(OutlinedButton, 'Posponer'));
        await tapFinder(tester, find.text('1 hora'));
        await waitSnack(tester);
        final r = (await h.vault.read('med'))!;
        expect((r.due, r.seriesDue), (day(0, 14), day(0, 8)));
        h.clock.jumpTo(day(0, 14, 1));
        return h;
      }

      Future<void> expectBothOnce(Harness h) async {
        expect((await takes(h)).map((d) => d.at), [day(0, 8), day(0, 14)]);
        expect(stockRemaining('med', await doses(h)), 8);
        expect((await h.vault.read('med'))!.due, day(0, 20));
      }

      testWidgets('"Tomada" dos veces en la app: se anota cada una, una vez', (tester) async {
        final h = await postponedOnto14(tester);
        await tapFinder(tester, inDetail(tomadaButton));
        await waitSnack(tester);
        expect((await takes(h)).map((d) => d.at), [day(0, 8)]);
        expect((await h.vault.read('med'))!.due, day(0, 14));
        await tapFinder(tester, inDetail(tomadaButton));
        await waitSnack(tester);
        await expectBothOnce(h);
      });

      for (final (order, first, second) in [('08:00 y 14:00', 8, 14), ('14:00 y 08:00', 14, 8)]) {
        testWidgets('"Tomada" desde avisos, $order, cada uno dos veces: sin duplicar', (tester) async {
          final h = await postponedOnto14(tester);
          for (final hour in [first, first, second, second]) {
            h.notifyPlatform.tap(tomada(day(0, hour)));
            await settle(tester);
          }
          await expectBothOnce(h);
        });
      }

      testWidgets('las dos tomas conservan su aviso a las 14:00', (tester) async {
        final h = await postponedOnto14(tester);
        final at14 = [
          for (final n in h.scheduledFor('med'))
            if (hhmm(n.at) == '14:0' && n.at!.day == today().day) n.occurrence,
        ];
        expect(at14, unorderedEquals([day(0, 8), day(0, 14)]));
      });

      testWidgets('"Posponer 10 min" desde el aviso a las 13:50: la de las 14:00 no se queda sin aviso',
          (tester) async {
        final h = harness([med()], hour: 13, minute: 50, platform: SecurityPlatform.android);
        await start(tester, h, size: phoneSize);
        h.notifyPlatform.tap(ParsedResponse(ResponseKind.posponer, 'med', day(0, 8), true));
        await settle(tester);
        // Volver a entrar reprograma todo (con el pospuesto ya guardado).
        await lockWithButton(tester);
        await unlockWithPin(tester);
        final at14 = [
          for (final n in h.notifyPlatform.scheduled.values)
            if (n.reminderId == 'med' && hhmm(n.at) == '14:0' && n.at!.day == today().day) n.occurrence,
        ];
        expect(at14, contains(day(0, 14)));
      });
    });

    testWidgets('editar una medicina no pierde horarios, unidades, aviso de compra ni historial', (tester) async {
      final h = harness([med(units: 2, warn: 9)]);
      await h.vault.store.addStock('med', 40);
      await h.vault.store.takeDose('med');
      await start(tester, h);
      await tapText(tester, _private);
      await tapFinder(tester, inDetail(find.text('Editar')));
      await tester.enterText(field('Título'), 'Vitamina nueva');
      await tapFinder(tester, find.widgetWithText(FilledButton, 'Guardar'));
      final r = (await h.vault.read('med'))!;
      expect(r.title, 'Vitamina nueva');
      expect(r.doseTimes, [8 * 60, 14 * 60, 20 * 60]);
      expect((r.doseUnits, r.stockWarnDays, r.due), (2, 9, day(0, 14)));
      expect(await takes(h), hasLength(1));
      expect(stockRemaining('med', await doses(h)), 38);
    });
  });

  group('prestados', () {
    testWidgets('con persona y fecha del préstamo, editar, devuelto y Deshacer', (tester) async {
      final h = harness(const [], platform: SecurityPlatform.android, people: [person('p1', 'Calandria')]);
      await start(tester, h, size: phoneSize);
      await tapFinder(tester, find.descendant(of: find.byType(RemiTabBar), matching: find.byType(InkResponse)));
      await tapFinder(tester, find.widgetWithText(ChoiceChip, 'Prestado'));
      await tester.enterText(field('Título'), 'Taladro');
      await tapFinder(tester, find.widgetWithText(ChoiceChip, 'Calandria'));
      expect(find.text('Prestado el'), findsOneWidget);
      await tapFinder(tester, find.widgetWithText(FilledButton, 'Guardar'));
      var r = (await h.vault.all()).single;
      expect((r.type, r.personId, r.lentOn), (ReminderType.prestado, 'p1', today()));
      expect(r.due, day(14, r.due.hour, r.due.minute), reason: 'a las 2 semanas');
      final notices = h.scheduledFor(r.id);
      expect(notices, isNotEmpty);
      expect(notices.first.doneLabel, 'Me lo devolvieron');
      expectDiscreet(h, ['Taladro', 'Calandria']);

      await tapFinder(tester, find.text('Taladro'));
      expect(inDetail(find.text('Calandria')), findsOneWidget);
      expect(inDetail(find.text('Prestado el')), findsOneWidget);
      await tapFinder(tester, inDetail(find.text('Editar')));
      await tester.enterText(field('Título'), 'Taladro azul');
      await tapFinder(tester, find.widgetWithText(FilledButton, 'Guardar'));
      r = (await h.vault.all()).single;
      expect((r.title, r.personId, r.lentOn), ('Taladro azul', 'p1', today()));

      await tapFinder(tester, find.widgetWithText(FilledButton, 'Me lo devolvieron'));
      await waitSnack(tester);
      r = (await h.vault.all()).single;
      expect((r.status, r.personId, r.lentOn), (ReminderStatus.hecho, 'p1', today()));
      expect(h.scheduledFor(r.id), isEmpty, reason: 'devuelto: ya no insiste');
      await tapText(tester, 'Deshacer');
      r = (await h.vault.all()).single;
      expect((r.status, r.personId, r.lentOn), (ReminderStatus.activo, 'p1', today()));
    });
  });

  group('documentos', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('remi_doc_'));
    tearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows puede tardar en soltarlo.
      }
    });

    Reminder doc() => item('doc', 'Pasaporte inventado',
        due: day(10), allDay: true, type: ReminderType.documento, list: 'Documentos');

    testWidgets('foto de la cámara: achicada, sin EXIF, temporal borrado; editar y borrar con Deshacer la conservan',
        (tester) async {
      final picker = _ExifPicker(dir);
      ImagePickerPlatform.instance = picker;
      final h = harness([doc().copyWith(alertOffsetsMinutes: [45 * 1440])], platform: SecurityPlatform.android);
      await start(tester, h, size: phoneSize);
      await tapFinder(tester, find.text('Pasaporte inventado'));

      await tapFinder(tester, find.text('Agregar foto'));
      await tapFinder(tester, find.text('Sacar una foto'), real: true);
      await pumpUntilFound(tester, find.bySemanticsLabel('Foto 1 de 1. Ver'), maxRounds: 1500);
      expect(File(picker.lastPath!).existsSync(), isFalse, reason: 'la copia temporal se borra');
      final photo = (await snapshot(h.vault.store.watchAttachments(reminderId: 'doc'))).single;
      final decoded = img.decodeJpg(photo.bytes)!;
      expect(photo.mime, 'image/jpeg');
      expect([decoded.width, decoded.height], [1600, 1200]);
      expect(photo.bytes.length, lessThanOrEqualTo(kMaxPhotoBytes));
      expect(decoded.exif.isEmpty, isTrue);
      expect(latin1.decode(photo.bytes), isNot(contains('CamaraInventada')));

      // Editar el documento: no pierde los avisos a medida ni la foto.
      await tapFinder(tester, inDetail(find.text('Editar')));
      await tester.enterText(field('Título'), 'Pasaporte nuevo');
      await tapFinder(tester, find.widgetWithText(FilledButton, 'Guardar'));
      var r = (await h.vault.read('doc'))!;
      expect(r.title, 'Pasaporte nuevo');
      expect(r.alertOffsetsMinutes, [45 * 1440]);
      expect(await h.vault.store.photoIds(), [photo.id]);

      // Borrar el documento vacía la foto; Deshacer la devuelve.
      await tapFinder(tester, inDetail(find.text('Borrar')));
      await waitSnack(tester);
      expect((await h.vault.read('doc'))!.deleted, isTrue);
      expect(await h.vault.store.photoIds(), isEmpty);
      await tapText(tester, 'Deshacer');
      r = (await h.vault.read('doc'))!;
      expect(r.deleted, isFalse);
      final back = (await snapshot(h.vault.store.watchAttachments(reminderId: 'doc'))).single;
      expect(back.bytes, photo.bytes);
    });

    testWidgets('cámara abierta más del plazo: Remi se bloquea, no guarda y borra el temporal', (tester) async {
      addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
      final picker = _ExifPicker(dir)..hold = Completer<void>();
      ImagePickerPlatform.instance = picker;
      final h = harness([doc()], platform: SecurityPlatform.android);
      await start(tester, h, size: phoneSize);
      await tapFinder(tester, find.text('Pasaporte inventado'));
      await tapFinder(tester, find.text('Agregar foto'));
      await tapFinder(tester, find.text('Sacar una foto'), real: true);
      expect(picker.calls, hasLength(1));

      moveLifecycle(tester, AppLifecycleState.paused);
      await tester.idle();
      expect(h.vault.isOpen, isTrue, reason: 'dentro del plazo no bloquea');
      h.securityClock.advance(const Duration(minutes: 3));
      picker.hold!.complete();
      await pumpRealIo(tester, rounds: 10);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(h.vault.isOpen, isFalse);
      // El borrado usa el disco de verdad: con la suite completa puede tardar.
      await pumpUntil(tester, () => !File(picker.lastPath!).existsSync(),
          maxRounds: 1000, what: 'que se borre la foto temporal');
      expect(await h.vault.store.photoIds(), isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  group('calendario', () {
    List<Reminder> items() => [
          item('rent', 'Alquiler inventado',
              due: day(0, 10), repeat: const RepeatRule(freq: RepeatFreq.mensual)),
          med(title: 'Pastilla', due: day(0, 8)),
        ];

    DateTime nextMonth() {
      final t = today();
      // Un día que existe en cualquier mes.
      return DateTime(t.year, t.month + 1, t.day > 28 ? 28 : t.day);
    }

    for (final (label, platform, size) in [
      ('PC', SecurityPlatform.windows, pcSize),
      ('celular', SecurityPlatform.android, phoneSize),
    ]) {
      testWidgets('$label: hoy, repeticiones del mes que viene (solo lectura) y anotar en un día', (tester) async {
        final handle = tester.ensureSemantics();
        final h = harness(items(), platform: platform);
        await start(tester, h, size: size);
        if (label == 'PC') {
          await tapFinder(tester, find.bySemanticsLabel('Calendario'));
        } else {
          await phoneTab(tester, 'Calendario');
        }
        // Hoy: la medicina una sola vez (no una por toma) y el alquiler.
        expect(find.widgetWithText(ReminderRow, 'Pastilla'), findsWidgets);
        expect(find.byKey(const ValueKey('cal-med')), findsOneWidget);
        expect(find.byKey(const ValueKey('cal-rent')), findsOneWidget);

        await tapFinder(tester, find.byTooltip('Mes siguiente'));
        final d = nextMonth();
        final cell = find.bySemanticsLabel(RegExp('^[a-záéíóú]+ ${d.day} de '));
        await tapFinder(tester, cell);
        expect(find.byKey(const ValueKey('cal-rep-med')), findsOneWidget);
        if (today().day <= 28) {
          expect(find.byKey(const ValueKey('cal-rep-rent')), findsOneWidget);
          expect(find.bySemanticsLabel(RegExp(r'^Alquiler inventado\..*Solo lectura')), findsOneWidget);
        }
        expect(checkButtonOf('Alquiler inventado'), findsNothing);
        final before = (await h.vault.all()).length;

        await tapFinder(tester, find.text('Anotar en este día'));
        await tester.enterText(field('Título'), 'Turno inventado');
        await tapFinder(tester, find.widgetWithText(FilledButton, 'Guardar'));
        final all = await h.vault.all();
        expect(all, hasLength(before + 1), reason: 'mirar el calendario no crea nada');
        final saved = all.singleWhere((r) => r.title == 'Turno inventado');
        expect((saved.due.year, saved.due.month, saved.due.day), (d.year, d.month, d.day));
        expect(find.text('Turno inventado'), findsWidgets);
        handle.dispose();
      });
    }
  });
}

/// Cámara de mentira que deja un JPEG grande con datos EXIF inventados.
class _ExifPicker extends FakePicker {
  _ExifPicker(super.dir);

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    calls.add(source);
    final image = img.Image(width: 2400, height: 1800);
    img.fill(image, color: img.ColorRgb8(120, 30, 30));
    image.exif.imageIfd['Make'] = img.IfdValueAscii('CamaraInventada');
    final Uint8List bytes = img.encodeJpg(image);
    expect(latin1.decode(bytes), contains('CamaraInventada'), reason: 'la entrada sí lleva EXIF');
    lastPath = p.join(dir.path, 'camara${calls.length}.jpg');
    File(lastPath!).writeAsBytesSync(bytes);
    await hold?.future;
    return XFile(lastPath!);
  }
}
