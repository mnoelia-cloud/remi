// Fase 5 en la interfaz: calendario, medicinas, avisos a medida, fotos de
// documentos, prestados y fotos pendientes de sincronizar.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/ui/remi_home.dart';
import 'package:remi/ui/widgets/reminder_detail.dart';

import 'fake_repository.dart';
import 'ui_test_helpers.dart';

/// JPEG chiquito para las miniaturas.
final Uint8List _jpeg = img.encodeJpg(img.Image(width: 8, height: 8));

class _FakePhotos implements DocumentPhotoSource {
  _FakePhotos({this.cancel = false});

  bool cancel;
  bool fail = false;
  final List<String> log = [];

  @override
  List<DocumentPhotoOrigin> get origins => const [DocumentPhotoOrigin.camera, DocumentPhotoOrigin.gallery];

  @override
  Future<PickedDocument?> pick(DocumentPhotoOrigin origin) async {
    log.add('pick:${origin.name}');
    return cancel ? null : PickedDocument(bytes: _jpeg);
  }

  @override
  Future<Uint8List> prepare(PickedDocument picked) async {
    log.add('prepare');
    if (fail) throw const UserMessageException('No se pudo leer esa imagen.');
    return picked.bytes!;
  }

  @override
  Future<void> discard(PickedDocument picked) async => log.add('discard');
}

class _FakeSync extends ChangeNotifier implements SyncController {
  _FakeSync(this.state);

  @override
  final SyncState state;

  @override
  bool get isHost => false;

  @override
  Future<void> syncNow() async {}

  @override
  Future<void> setListening(bool on) async {}

  @override
  Future<PairingInvite> startPairing({required PairingConfirm confirm}) => throw UnimplementedError();

  @override
  Future<void> cancelPairing() async {}

  @override
  Future<SyncDevice> pairWith(String qr, {required PairingConfirm confirm}) => throw UnimplementedError();

  @override
  Future<void> unpair(String id) async {}
}

Reminder _med({List<int> times = const [8 * 60, 20 * 60], DateTime? due, int units = 1}) => Reminder(
  id: 'med',
  type: ReminderType.medicina,
  title: 'Vitamina',
  due: due ?? DateTime(2026, 12, 12, 8),
  updatedAt: DateTime.utc(2026, 12, 1),
  repeat: const RepeatRule(freq: RepeatFreq.diaria),
  doseTimes: times,
  doseUnits: units,
);

Reminder _doc({List<int>? offsets}) => Reminder(
  id: 'doc',
  type: ReminderType.documento,
  title: 'Pasaporte',
  due: DateTime(2026, 12, 20),
  allDay: true,
  alertOffsetsMinutes: offsets,
  updatedAt: DateTime.utc(2026, 12, 1),
);

/// Abre el detalle en el celular tocando la fila.
Future<void> _openRow(WidgetTester tester, String title) async {
  await tapVisible(tester, find.textContaining(title).first);
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
  await tester.pumpAndSettle();
}

/// Abre el editor desde el detalle de [title] en la PC.
Future<void> _edit(WidgetTester tester) async {
  await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Editar'));
}

void main() {
  group('Calendario', () {
    testWidgets('celular: mes, cambio de mes, "Hoy" y la lista del día', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpRemi(tester, size: phoneSize);
      await tester.tap(find.bySemanticsLabel('Calendario'));
      await tester.pumpAndSettle();
      expect(find.text('Diciembre 2026'), findsOneWidget);
      // La leyenda nombra cada tipo.
      expect(find.text('Medicina'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^sábado 12 de diciembre, hoy, 3 recordatorios, .*Medicina')),
        findsOneWidget,
      );
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

      await tapVisible(tester, find.bySemanticsLabel(RegExp(r'^martes 15 de diciembre')));
      expect(find.textContaining('Alquiler'), findsOneWidget);

      await tapVisible(tester, find.byTooltip('Mes siguiente'));
      expect(find.text('Enero 2027'), findsOneWidget);
      // El alquiler se repite: se ve, sin casilla para marcarlo.
      await tapVisible(tester, find.bySemanticsLabel(RegExp(r'^viernes 15 de enero')));
      expect(find.bySemanticsLabel(RegExp(r'^Alquiler\..*Solo lectura')), findsOneWidget);
      expect(find.bySemanticsLabel('Marcar como hecho: Alquiler'), findsNothing);

      await tapVisible(tester, find.widgetWithText(TextButton, 'Hoy'));
      expect(find.text('Diciembre 2026'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('anotar con la fecha elegida', (tester) async {
      final repo = await pumpRemi(tester, size: phoneSize);
      await tester.tap(find.text('Calendario'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.bySemanticsLabel(RegExp(r'^jueves 24 de diciembre')));
      await tapVisible(tester, find.text('Anotar en este día'));
      await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Comprar pan');
      await _save(tester);
      final saved = repo.items.firstWhere((r) => r.title == 'Comprar pan');
      expect((saved.due.year, saved.due.month, saved.due.day), (2026, 12, 24));
    });

    testWidgets('PC: entrada en la barra lateral', (tester) async {
      await pumpRemi(tester);
      await tester.tap(find.bySemanticsLabel('Calendario'));
      await tester.pumpAndSettle();
      expect(find.text('Diciembre 2026'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Urgentes: ')));
      await tester.pumpAndSettle();
      expect(find.text('Diciembre 2026'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('360 de ancho y texto 1,3x sin romperse', (tester) async {
      await pumpRemi(tester, size: const Size(360, 740), textScale: 1.3);
      await tester.tap(find.bySemanticsLabel('Calendario'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Medicinas', () {
    testWidgets('editor: cada 8 horas pone repetición diaria y guarda stock', (tester) async {
      final repo = await pumpRemi(tester, size: phoneSize);
      await tester.tap(find.bySemanticsLabel('Nuevo recordatorio'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Medicina'));
      await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Jarabe');
      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Cada N horas'));
      await tapVisible(tester, find.byTooltip('Más: Unidades por toma'));
      await tester.enterText(find.widgetWithText(TextField, 'Cuántas tienes (opcional)'), '30');
      await _save(tester);
      final r = repo.items.firstWhere((r) => r.title == 'Jarabe');
      // Desde la hora propuesta (09:00): 01:00, 09:00 y 17:00.
      expect(r.doseTimes, [60, 9 * 60, 17 * 60]);
      expect(r.repeat.freq, RepeatFreq.diaria);
      expect(r.doseUnits, 2);
      // La primera toma de hoy que todavía no pasó (son las 08:00).
      expect(r.due, DateTime(2026, 12, 12, 9));
      expect(repo.calls, contains('addStock:${r.id}:30'));
    });

    testWidgets('editar el título no pierde horarios ni unidades ni toca el stock', (tester) async {
      final repo = FakeReminderRepository([_med(units: 2).copyWith(stockWarnDays: 9)]);
      await pumpRemi(tester, repo: repo);
      await _edit(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Vitamina D');
      await _save(tester);
      final r = repo.item('med')!;
      expect(r.title, 'Vitamina D');
      expect(r.doseTimes, [8 * 60, 20 * 60]);
      expect((r.doseUnits, r.stockWarnDays, r.due), (2, 9, DateTime(2026, 12, 12, 8)));
      expect(repo.calls.where((c) => c.contains('Stock')), isEmpty);
    });

    testWidgets('detalle: Tomada, Saltear, Deshacer, sin anotar y stock', (tester) async {
      final repo = FakeReminderRepository([_med(units: 2)]);
      await repo.addStock('med', 6);
      await pumpRemi(tester, repo: repo);
      // 6 unidades y 4 por día: alcanza para 1 día.
      expect(find.textContaining('Hay que comprar'), findsWidgets);
      expect(find.text('Comprar'), findsOneWidget);
      expect(find.text('Próxima toma'), findsOneWidget);

      await tapVisible(tester, find.widgetWithText(FilledButton, 'Tomada'));
      expect(repo.item('med')!.due, DateTime(2026, 12, 12, 20));
      expect(find.textContaining('Toma anotada'), findsOneWidget);
      await tester.tap(find.text('Deshacer').last);
      await tester.pumpAndSettle();
      expect(repo.item('med')!.due, DateTime(2026, 12, 12, 8));

      await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Saltear'));
      expect(repo.calls, contains('skipDose:med'));
      expect(find.text('Salteada'), findsOneWidget);

      await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Cargar stock'));
      await tester.enterText(find.widgetWithText(TextField, 'Unidades que compraste'), '20');
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('addStock:med:20'));
      expect(find.textContaining('Hay que comprar'), findsNothing);

      await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Corregir cantidad'));
      await tester.enterText(find.widgetWithText(TextField, 'Unidades que quedan'), '40');
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('setStock:med:40'));
    });

    testWidgets('una toma de ayer aparece "sin anotar" y se puede anotar', (tester) async {
      final repo = FakeReminderRepository([_med(due: DateTime(2026, 12, 11, 20))]);
      await pumpRemi(tester, repo: repo);
      expect(find.text('Sin anotar'), findsOneWidget);
      await tapVisible(tester, find.bySemanticsLabel(RegExp(r'^La tomé, ')));
      expect(repo.doses.keys, contains('dose-med-202612112000'));
    });

    testWidgets('Posponer 10 min desde ahora', (tester) async {
      final repo = FakeReminderRepository([_med()]);
      await pumpRemi(tester, repo: repo);
      await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Posponer 10 min'));
      final r = repo.item('med')!;
      expect(r.due, DateTime(2026, 12, 12, 8, 10));
      expect(r.anchorDue, DateTime(2026, 12, 12, 8));
    });

    testWidgets('el círculo de la fila anota la toma y "Deshacer" la quita', (tester) async {
      final repo = FakeReminderRepository([_med()]);
      await pumpRemi(tester, repo: repo, size: phoneSize);
      await tapCheck(tester, 'Vitamina');
      expect(repo.calls, contains('takeDose:med'));
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('undoDose:dose-med-202612120800'));
    });

    testWidgets('escritura rápida: "cada 8 horas" llega al editor con horarios', (tester) async {
      final repo = await pumpRemi(tester, size: phoneSize);
      await tester.enterText(find.byType(TextField).first, 'pastilla cada 8 horas');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsNWidgets(3));
      await _save(tester);
      final r = repo.items.firstWhere((r) => r.type == ReminderType.medicina && r.id != 'pild');
      expect(r.doseTimes, hasLength(3));
      expect(r.repeat.freq, RepeatFreq.diaria);
    });
  });

  group('Avisos a medida', () {
    testWidgets('sin tocarlos, el documento usa los de su tipo', (tester) async {
      final repo = FakeReminderRepository([_doc()]);
      await pumpRemi(tester, repo: repo);
      await _edit(tester);
      await _save(tester);
      expect(repo.item('doc')!.alertOffsetsMinutes, isNull);
    });

    testWidgets('elegir varios días antes', (tester) async {
      final repo = FakeReminderRepository([_doc()]);
      await pumpRemi(tester, repo: repo);
      await _edit(tester);
      await tapVisible(tester, find.text('Elegir cuántos días antes'));
      await tapVisible(tester, find.widgetWithText(FilterChip, '7 días antes'));
      await tapVisible(tester, find.widgetWithText(FilterChip, '60 días antes'));
      await tapVisible(tester, find.widgetWithText(ActionChip, 'Otro'));
      await tester.enterText(find.widgetWithText(TextField, 'Días antes'), '45');
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
      await tester.pumpAndSettle();
      await _save(tester);
      expect(repo.item('doc')!.alertOffsetsMinutes, [60 * 1440, 45 * 1440, 30 * 1440]);
    });
  });

  group('Fotos de documentos', () {
    testWidgets('agregar con la pausa del bloqueo, ver, borrar con confirmación', (tester) async {
      final repo = FakeReminderRepository([_doc()]);
      final source = _FakePhotos();
      var paused = 0;
      await pumpRemi(
        tester,
        repo: repo,
        documentPhotos: source,
        keepUnlocked: <T>(Future<T> Function() action) {
          paused++;
          return action();
        },
      );
      await tapVisible(tester, find.text('Agregar foto'));
      await tester.tap(find.text('Elegir de la galería'));
      await tester.pumpAndSettle();
      expect(source.log, ['pick:gallery', 'prepare']);
      expect(paused, 1);
      expect(repo.photos, hasLength(1));

      await tapVisible(tester, find.bySemanticsLabel('Foto 1 de 1. Ver'));
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byTooltip('Borrar foto'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No se puede deshacer'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(repo.calls.where((c) => c.startsWith('deleteAttachment')), isEmpty);
      await tester.tap(find.byTooltip('Borrar foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Borrar foto'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('deleteAttachment:foto-0'));
      expect(find.byType(InteractiveViewer), findsNothing);
    });

    testWidgets('con 3 fotos no se ofrece otra; el ojito no las oculta', (tester) async {
      final repo = FakeReminderRepository([_doc()]);
      for (var i = 0; i < 3; i++) {
        await repo.addAttachment(reminderId: 'doc', bytes: _jpeg);
      }
      repo.settings[kSettingHideAmounts] = 'si';
      await pumpRemi(tester, repo: repo, documentPhotos: _FakePhotos());
      expect(find.text('Agregar foto'), findsNothing);
      expect(find.textContaining('Máximo 3 fotos'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(ReminderDetailView), matching: find.byType(Image)),
        findsNWidgets(3),
      );
    });

    testWidgets('cancelar no guarda; un error se muestra', (tester) async {
      final repo = FakeReminderRepository([_doc()]);
      final source = _FakePhotos(cancel: true);
      await pumpRemi(tester, repo: repo, documentPhotos: source);
      Future<void> add() async {
        await tapVisible(tester, find.text('Agregar foto'));
        await tester.tap(find.text('Sacar una foto'));
        await tester.pumpAndSettle();
      }

      await add();
      expect(repo.photos, isEmpty);
      source
        ..cancel = false
        ..fail = true;
      await add();
      expect(find.text('No se pudo leer esa imagen.'), findsOneWidget);
      expect(repo.photos, isEmpty);
    });

    testWidgets('si Remi se bloquea en la cámara, se descarta el temporal', (tester) async {
      final repo = FakeReminderRepository([_doc()]);
      final source = _FakePhotos();
      var locked = false;
      tester.view.physicalSize = desktopSize;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        testApp(
          RemiHome(
            repository: repo,
            documentPhotos: source,
            clock: () => testNow,
            isLocked: () => locked,
            keepUnlocked: <T>(Future<T> Function() action) async {
              final result = await action();
              locked = true;
              return result;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Agregar foto'));
      await tester.tap(find.text('Sacar una foto'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(source.log, ['pick:camera', 'discard']);
      expect(repo.photos, isEmpty);
    });
  });

  group('Prestados', () {
    testWidgets('persona y "Prestado el"; editar no los borra', (tester) async {
      final repo = FakeReminderRepository(const [], samplePeople());
      await pumpRemi(tester, repo: repo, size: phoneSize);
      await tester.tap(find.bySemanticsLabel('Nuevo recordatorio'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Prestado'));
      await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Taladro');
      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Carla'));
      expect(find.text('Prestado el'), findsOneWidget);
      expect(find.widgetWithText(ActionChip, 'Nueva persona'), findsOneWidget);
      await _save(tester);
      var r = repo.items.single;
      expect(r.personId, 'p-carla');
      expect(r.lentOn, DateTime(2026, 12, 12));
      expect(r.due, DateTime(2026, 12, 26));

      await _openRow(tester, 'Taladro');
      expect(find.text('Prestado el'), findsOneWidget);
      expect(find.text('Carla'), findsOneWidget);
      await _edit(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Taladro azul');
      await _save(tester);
      r = repo.items.single;
      expect((r.title, r.personId, r.lentOn), ('Taladro azul', 'p-carla', DateTime(2026, 12, 12)));
    });
  });

  group('Sincronización', () {
    testWidgets('avisa las fotos que quedaron pendientes', (tester) async {
      final sync = _FakeSync(
        SyncState(lastResult: SyncOutcome(sent: 1, received: 2, at: testNow, pendingPhotos: 4)),
      );
      await pumpRemi(tester, size: phoneSize, sync: sync);
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Quedan 4 fotos: vuelve a sincronizar'), 300);
      expect(find.text('Quedan 4 fotos: vuelve a sincronizar'), findsOneWidget);
    });
  });
}
