// Flujos de la fase 3 con la pantalla: RemiHome (PC y celular) con el
// adaptador real SyncUiController sobre SyncService y sockets reales en
// 127.0.0.1. La cámara y el selector de archivos son dobles; la red no.
//
// Cada prueba termina quitando la pantalla y cerrando los servicios, para no
// dejar puertos ni temporizadores abiertos.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/ui/mobile/mobile_home.dart' show RemiTabBar;
import 'package:remi/ui/remi_home.dart';

import '../data/money_contract.dart' show debt, payment;
import '../data/repository_contract.dart' show draft;
import '../data/sync_contract.dart' show dump;
import '../ui/ui_test_helpers.dart' show FakeOpener, testApp;
import 'sync_harness.dart';

const Size _pc = Size(1400, 900);
const Size _cel = Size(412, 915);

/// Una PC y un celular, con sus pantallas por separado.
class Rig {
  Rig._(this.clock, this.pc, this.phone);

  final TestClock clock;
  final Node pc, phone;
  LoopbackSyncUi? pcUi, phoneUi;

  static Future<Rig> make(WidgetTester t) async {
    final r = await t.runAsync(() async {
      final clock = TestClock(DateTime(2026, 12, 21, 10));
      return Rig._(
        clock,
        await Node.create(StoreKind.memory, 'pc', 'windows', 'PC de casa', clock),
        await Node.create(StoreKind.memory, 'cel', 'android', 'Celular', clock),
      );
    });
    return r!;
  }

  /// Los controladores de pantalla (se crean después de emparejar si la
  /// prueba empareja por servicio, para que lean la lista de dispositivos).
  Future<void> makeUis(WidgetTester t) async {
    await t.runAsync(() async {
      pcUi = LoopbackSyncUi(pc.service, pc.devices, isHost: true, clock: clock);
      phoneUi = LoopbackSyncUi(phone.service, phone.devices, isHost: false, clock: clock);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
  }

  Future<void> dispose(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      pcUi?.dispose();
      phoneUi?.dispose();
      await pc.dispose();
      await phone.dispose();
    });
  }
}

Future<void> pumpHome(
  WidgetTester tester,
  Rig rig,
  Node node,
  SyncController? sync, {
  Size size = _cel,
  QrScanner? scanner,
  BackupController? backup,
  BackupFiles? files,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(testApp(
    RemiHome(
      repository: node.store,
      money: node.store,
      settings: node.store,
      openUrl: FakeOpener().call,
      clock: rig.clock.call,
      sync: sync,
      backup: backup,
      backupFiles: files,
      qrScanner: scanner,
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> showText(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
}

Future<void> tapText(WidgetTester tester, String text, {bool settle = true}) async {
  final f = find.text(text).first;
  await showText(tester, f);
  await tester.tap(f);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump();
  }
}

Future<void> enter(WidgetTester tester, String label, String text) async {
  final f = find.widgetWithText(TextField, label);
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

bool shown(String text) => find.text(text).evaluate().isNotEmpty;
bool shownPart(String text) => find.textContaining(text).evaluate().isNotEmpty;

void main() {
  group('PC', () {
    testWidgets('aceptar sincronización, mostrar el QR, confirmar el código, recibir cambios y desemparejar',
        (tester) async {
      final rig = await Rig.make(tester);
      try {
        await rig.makeUis(tester);
        await pumpHome(tester, rig, rig.pc, rig.pcUi, size: _pc);

        // Desde la barra lateral.
        await tester.tap(find.bySemanticsLabel('Sincronización y respaldo'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Cerrar'), findsOneWidget, reason: 'el cuadro de sincronización y respaldo está abierto');
        expect(find.text('No recibe: "Aceptar sincronización" está apagado'), findsOneWidget);
        expect(find.text('Primero empareja un dispositivo.'), findsOneWidget);

        // "Aceptar sincronización": abre el servidor de verdad.
        await tester.tap(find.byType(Switch));
        await pumpNet(tester, () => shown('Listo para recibir del celular'));
        expect(rig.pc.service.status.listening, isTrue);
        expect(rig.pc.service.port, isNotNull);

        // QR.
        await tapText(tester, 'Emparejar celular', settle: false);
        await pumpNet(tester, () => find.byKey(const ValueKey('qr-code')).evaluate().isNotEmpty);
        expect(find.text('Vence en 2:00'), findsOneWidget);
        final qr = rig.pcUi!.lastQr!;

        // El celular "escanea" y se conecta.
        String? phoneCode;
        late Future<SyncDevice> phonePairing;
        await tester.runAsync(() async {
          phonePairing = rig.phoneUi!.pairWith(qr, confirm: (c) async {
            phoneCode = c;
            return true;
          });
        });
        await pumpNet(tester, () => shown('Confirmar') && phoneCode != null);
        expect(phoneCode, matches(RegExp(r'^\d{4}$')));
        expect(find.text(phoneCode!), findsOneWidget, reason: 'la PC muestra el mismo código que el celular');
        expect(find.byKey(const ValueKey('qr-code')), findsNothing, reason: 'el QR ya no se muestra');

        await tester.tap(find.text('Confirmar'));
        await pumpNet(tester, () => shown('Emparejado con Celular.'));
        expect((await tester.runAsync(() => phonePairing))!.name, 'PC de casa');
        await tester.tap(find.text('Listo'));
        await tester.pumpAndSettle();
        expect(find.text('Emparejado con Celular.'), findsOneWidget, reason: 'queda anotado en Ajustes');
        await pumpNet(tester, () => shownPart('Android · Todavía no se sincronizó'));
        expect(rig.pc.service.status.pairing, isFalse);

        // El celular crea algo y sincroniza: la PC lo recibe estando abierta.
        await netCall(tester, () async {
          await rig.phone.store.save(draft('Llamar al plomero', DateTime(2026, 12, 21, 12), id: 'r1'));
          await rig.phoneUi!.syncNow();
        });
        expect(rig.phoneUi!.state.lastError, isNull);
        await pumpNet(tester, () => shownPart('Sincronizado:'));
        expect(find.text('Sincronizado: 0 cambios enviados, 1 recibidos'), findsOneWidget);
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pumpAndSettle();
        expect(find.text('Llamar al plomero'), findsWidgets, reason: 'aparece en la lista sin reiniciar');

        // Desemparejar desde la pantalla: la PC deja de aceptarlo.
        await tester.tap(find.bySemanticsLabel('Sincronización y respaldo'));
        await tester.pumpAndSettle();
        await tapText(tester, 'Desemparejar');
        expect(find.textContaining('desempareja también en el otro dispositivo'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Desemparejar'));
        await pumpNet(tester, () => shown('Primero empareja un dispositivo.'));
        expect(find.text('Desemparejado. Recuerda hacer lo mismo en el otro dispositivo.'), findsOneWidget);
        expect(await tester.runAsync(() => rig.pc.devices.pairedDevices()), isEmpty);

        final before = await tester.runAsync(() => dump(rig.pc.store));
        await netCall(tester, () async {
          await rig.phone.store.save(draft('Después de desemparejar', DateTime(2026, 12, 22, 9), id: 'r2'));
          await rig.phoneUi!.syncNow();
        });
        expect(rig.phoneUi!.state.lastError, isNotNull, reason: 'el celular lo sabe');
        expect(await tester.runAsync(() => dump(rig.pc.store)), before, reason: 'la PC no recibió nada');
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pumpAndSettle();
      } finally {
        await rig.dispose(tester);
      }
    });

    testWidgets('"No coincide" en la PC cancela el emparejamiento y no guarda nada', (tester) async {
      final rig = await Rig.make(tester);
      try {
        await rig.makeUis(tester);
        await pumpHome(tester, rig, rig.pc, rig.pcUi, size: _pc);
        await tester.tap(find.bySemanticsLabel('Sincronización y respaldo'));
        await tester.pumpAndSettle();
        await tapText(tester, 'Emparejar celular', settle: false);
        await pumpNet(tester, () => find.byKey(const ValueKey('qr-code')).evaluate().isNotEmpty);

        Object? phoneError;
        late Future<void> phoneDone;
        await tester.runAsync(() async {
          phoneDone = rig.phoneUi!.pairWith(rig.pcUi!.lastQr!, confirm: (_) async => true).then<void>((_) {}, onError: (Object e) => phoneError = e);
        });
        await pumpNet(tester, () => shown('No coincide'));
        await tester.tap(find.text('No coincide'));
        await pumpNet(tester, () => shown('El emparejamiento se canceló.'));
        await tester.runAsync(() => phoneDone);
        expect(phoneError, isA<SyncUiException>());
        expect(await tester.runAsync(() => rig.pc.devices.pairedDevices()), isEmpty);
        expect(await tester.runAsync(() => rig.phone.devices.pairedDevices()), isEmpty);

        await tester.tap(find.text('Cerrar'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pumpAndSettle();
      } finally {
        await rig.dispose(tester);
      }
    });
  });

  group('celular', () {
    testWidgets('escanear el QR, comparar el código, emparejar y sincronizar con "Sincronizar ahora"', (tester) async {
      final rig = await Rig.make(tester);
      try {
        String? pcCode;
        late String qr;
        await tester.runAsync(() async {
          await rig.pc.store.save(draft('Pagar la luz', DateTime(2026, 12, 21, 14), id: 'r1'));
          await listenOn(rig.pc, rig.phone);
          final offer = await rig.pc.service.startPairing(confirm: (c) async {
            pcCode = c;
            return true;
          });
          qr = offer.toQrString();
        });
        await rig.makeUis(tester);
        await pumpHome(tester, rig, rig.phone, rig.phoneUi, scanner: (_) async => QrScanResult.scanned(qr));

        await tapText(tester, 'Ajustes');
        expect(find.text('Primero empareja un dispositivo.'), findsOneWidget);
        expect(find.text('Aceptar sincronización'), findsNothing, reason: 'solo la PC acepta');
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Sincronizar ahora')).onPressed, isNull);

        await tapText(tester, 'Emparejar con la PC', settle: false);
        await pumpNet(tester, () => shown('Confirmar') && pcCode != null);
        expect(find.text(pcCode!), findsOneWidget, reason: 'el celular muestra el mismo código que la PC');
        await tester.tap(find.text('Confirmar'));
        await pumpNet(tester, () => shown('Emparejado con PC de casa.'));
        await tester.tap(find.text('Listo'));
        await tester.pumpAndSettle();
        expect(find.text('Emparejado con PC de casa.'), findsOneWidget);
        expect(find.textContaining('Windows · Todavía no se sincronizó'), findsOneWidget);

        // Sincronizar.
        await showText(tester, find.text('Sincronizar ahora'));
        await tester.tap(find.text('Sincronizar ahora'));
        await pumpNet(tester, () => shownPart('Sincronizado:'));
        expect(find.text('Sincronizado: 0 cambios enviados, 1 recibidos'), findsOneWidget);
        expect(await tester.runAsync(() => rig.phone.store.byId('r1')), isNotNull);
        await pumpNet(tester, () => shownPart('Última sincronización:'));

        // La lista de Hoy ya la muestra.
        await tester.tap(find.descendant(of: find.byType(RemiTabBar), matching: find.text('Hoy')));
        await tester.pumpAndSettle();
        expect(find.text('Pagar la luz'), findsOneWidget);

        // Y desemparejar desde Ajustes.
        await tester.tap(find.descendant(of: find.byType(RemiTabBar), matching: find.text('Ajustes')));
        await tester.pumpAndSettle();
        await tapText(tester, 'Desemparejar');
        await tester.tap(find.widgetWithText(FilledButton, 'Desemparejar'));
        await pumpNet(tester, () => shown('Primero empareja un dispositivo.'));
        expect(await tester.runAsync(() => rig.phone.devices.pairedDevices()), isEmpty);
      } finally {
        await rig.dispose(tester);
      }
    });

    testWidgets('"No coincide" en el celular: el error es claro y no queda emparejado ningún lado', (tester) async {
      final rig = await Rig.make(tester);
      try {
        late String qr;
        await tester.runAsync(() async {
          final offer = await rig.pc.service.startPairing(confirm: (_) async => true);
          qr = offer.toQrString();
        });
        await rig.makeUis(tester);
        await pumpHome(tester, rig, rig.phone, rig.phoneUi, scanner: (_) async => QrScanResult.scanned(qr));
        await tapText(tester, 'Ajustes');
        await tapText(tester, 'Emparejar con la PC', settle: false);
        await pumpNet(tester, () => shown('No coincide'));
        await tester.tap(find.text('No coincide'));
        await pumpNet(tester, () => shown('El emparejamiento se canceló.'));
        await tester.tap(find.text('Cerrar'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Primero empareja un dispositivo.'), findsOneWidget);
        await pumpNet(tester, () => !rig.pc.service.status.pairing);
        expect(await tester.runAsync(() => rig.pc.devices.pairedDevices()), isEmpty);
        expect(await tester.runAsync(() => rig.phone.devices.pairedDevices()), isEmpty);
      } finally {
        await rig.dispose(tester);
      }
    });

    testWidgets('QR vencido, cámara negada y QR ajeno: mensajes en español y nada emparejado', (tester) async {
      final rig = await Rig.make(tester);
      try {
        late String expired;
        await tester.runAsync(() async {
          final offer = await rig.pc.service.startPairing(confirm: (_) async => true);
          expired = offer.toQrString();
        });
        rig.clock.advance(const Duration(minutes: 3));
        await rig.makeUis(tester);
        var next = QrScanResult.scanned(expired);
        await pumpHome(tester, rig, rig.phone, rig.phoneUi, scanner: (_) async => next);
        await tapText(tester, 'Ajustes');

        await tapText(tester, 'Emparejar con la PC');
        expect(find.text('El código QR venció. Genera uno nuevo.'), findsOneWidget);
        await tester.tap(find.text('Cerrar'));
        await tester.pumpAndSettle();

        next = const QrScanResult.scanned('https://ejemplo.com/no-soy-remi');
        await tapText(tester, 'Emparejar con la PC');
        expect(find.text('Ese código QR no es válido.'), findsOneWidget);
        await tester.tap(find.text('Cerrar'));
        await tester.pumpAndSettle();

        next = const QrScanResult(QrScanStatus.permissionDenied);
        await tapText(tester, 'Emparejar con la PC');
        expect(find.textContaining('Remi necesita la cámara'), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
        expect(await tester.runAsync(() => rig.phone.devices.pairedDevices()), isEmpty);
      } finally {
        await rig.dispose(tester);
      }
    });

    testWidgets('si la PC no escucha, "Sincronizar ahora" avisa sin datos y luego funciona', (tester) async {
      final rig = await Rig.make(tester);
      try {
        await tester.runAsync(() async {
          await pairNodes(rig.pc, rig.phone, rig.clock);
          await Future<void>.delayed(const Duration(milliseconds: 200)); // el servidor del QR se cierra
          await rig.phone.store.save(draft('Dato privado del celular', DateTime(2026, 12, 21, 18), id: 'r1'));
        });
        await rig.makeUis(tester);
        await pumpHome(tester, rig, rig.phone, rig.phoneUi);
        await tapText(tester, 'Ajustes');
        expect(find.textContaining('Windows · Todavía no se sincronizó'), findsOneWidget);

        await showText(tester, find.text('Sincronizar ahora'));
        await tester.tap(find.text('Sincronizar ahora'));
        await pumpNet(tester, () => shownPart('No encontré el otro dispositivo'));
        expect(find.textContaining('Sincronizado:'), findsNothing);
        expect(find.textContaining('Dato privado'), findsNothing, reason: 'el error no lleva datos');

        await tester.runAsync(() async {
          await listenOn(rig.pc, rig.phone);
        });
        await tester.tap(find.text('Sincronizar ahora'));
        await pumpNet(tester, () => shownPart('Sincronizado:'));
        expect(find.textContaining('No encontré'), findsNothing, reason: 'el error se borra al primer éxito');
        expect(find.text('Sincronizado: 1 cambio enviado, 0 recibidos'), findsOneWidget);
        expect(await tester.runAsync(() => rig.pc.store.byId('r1')), isNotNull);
      } finally {
        await rig.dispose(tester);
      }
    });
  });

  group('respaldo desde la pantalla', () {
    testWidgets('crear en un celular y restaurar en otro: contraseña mala, luego buena, y fusiona', (tester) async {
      final rig = await Rig.make(tester);
      final files = MemoryBackupFiles();
      try {
        await tester.runAsync(() async {
          await rig.phone.store.save(draft('Cita con el dentista', DateTime(2026, 12, 21, 16), id: 'r1'));
          await rig.phone.store.savePerson(const Person(id: 'carla', name: 'Carla'));
          await rig.phone.store.save(debt('d1', amount: 30000, person: 'carla', due: DateTime(2026, 12, 21, 9)));
          await rig.phone.store.addPayment(payment('d1', 10000, id: 'p1'));
          // La otra tiene algo propio que no debe perderse.
          await rig.pc.store.save(draft('Solo en el otro', DateTime(2026, 12, 21, 17), id: 'r9'));
        });
        final phoneBackup = FastBackupController(rig.phone.store);
        await pumpHome(tester, rig, rig.phone, null, backup: phoneBackup, files: files);

        await tapText(tester, 'Ajustes');
        await tapText(tester, 'Crear respaldo');
        expect(find.textContaining('no hay forma de recuperar el respaldo'), findsOneWidget);
        final go = find.widgetWithText(FilledButton, 'Crear y guardar');
        expect(tester.widget<FilledButton>(go).onPressed, isNull);
        await enter(tester, 'Contraseña del respaldo (mínimo 10 caracteres)', 'corta');
        expect(find.text('Usa al menos 10 caracteres.'), findsOneWidget);
        await enter(tester, 'Contraseña del respaldo (mínimo 10 caracteres)', 'mi-clave-del-respaldo');
        await enter(tester, 'Repite la contraseña', 'mi-clave-del-respaldo');
        await tester.tap(go);
        await pumpNet(tester, () => shownPart('Respaldo guardado'));
        expect(files.savedName, 'remi-2026-12-21.remibak');
        expect(String.fromCharCodes(files.savedBytes!.sublist(0, 8)), 'REMIBAK1');

        // Otro dispositivo (la "PC" del montaje) restaura ese archivo.
        await tester.pumpWidget(const SizedBox());
        final restoring = FastBackupController(rig.pc.store);
        await pumpHome(tester, rig, rig.pc, null, backup: restoring, files: files);
        await tapText(tester, 'Ajustes');
        await tapText(tester, 'Restaurar');
        await tester.tap(find.text('Elegir archivo .remibak'));
        await tester.pumpAndSettle();
        expect(find.text('Archivo: remi-2026-12-21.remibak'), findsOneWidget);

        final before = await tester.runAsync(() => dump(rig.pc.store));
        await enter(tester, 'Contraseña del respaldo', 'otra-clave-equivocada');
        await tester.tap(find.widgetWithText(FilledButton, 'Restaurar'));
        await pumpNet(tester, () => shownPart('Contraseña incorrecta'));
        expect(find.textContaining('No se cambió nada'), findsOneWidget);
        expect(restoring.restores, 0);
        expect(await tester.runAsync(() => dump(rig.pc.store)), before, reason: 'con la contraseña mala no cambia nada');

        await enter(tester, 'Contraseña del respaldo', 'mi-clave-del-respaldo');
        await tester.tap(find.widgetWithText(FilledButton, 'Restaurar'));
        await pumpNet(tester, () => shown('Respaldo restaurado'));
        expect(find.textContaining('El respaldo traía 4 elementos. 4 se agregaron o actualizaron aquí'), findsOneWidget);
        await tester.tap(find.text('Listo'));
        await tester.pumpAndSettle();
        expect(find.textContaining('4 de 4 elementos'), findsOneWidget);
        expect(restoring.restores, 1);

        // Se fusionó: lo del respaldo llegó y lo propio sigue.
        final titles = await tester.runAsync(() async =>
            [for (final r in await rig.pc.store.watchAll().first) r.title]..sort());
        expect(titles, ['Cita con el dentista', 'Solo en el otro', 'd1']);
        expect((await tester.runAsync(() => rig.pc.store.personById('carla')))!.name, 'Carla');

        await tester.tap(find.descendant(of: find.byType(RemiTabBar), matching: find.text('Hoy')));
        await tester.pumpAndSettle();
        expect(find.text('Cita con el dentista'), findsOneWidget);
        expect(find.text('Solo en el otro'), findsOneWidget);
      } finally {
        await rig.dispose(tester);
      }
    });

    testWidgets('si se cancela el selector de archivos no se dice que se guardó', (tester) async {
      final rig = await Rig.make(tester);
      try {
        final files = MemoryBackupFiles()..saveOk = false;
        await pumpHome(tester, rig, rig.phone, null, backup: FastBackupController(rig.phone.store), files: files);
        await tapText(tester, 'Ajustes');
        await tapText(tester, 'Crear respaldo');
        await enter(tester, 'Contraseña del respaldo (mínimo 10 caracteres)', '1234567890');
        await enter(tester, 'Repite la contraseña', '1234567890');
        await tester.tap(find.widgetWithText(FilledButton, 'Crear y guardar'));
        await pumpNet(tester, () => shown('No se guardó el respaldo.'));
        expect(find.textContaining('Respaldo guardado'), findsNothing);
      } finally {
        await rig.dispose(tester);
      }
    });
  });
}
