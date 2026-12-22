// Pantallas de Sincronización y Respaldo, con controladores falsos (sin red,
// sin cámara y sin archivos).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/ui/remi_home.dart';
import 'package:remi/ui/sync/backup_section.dart';

import 'ui_test_helpers.dart';

class FakeSync extends ChangeNotifier implements SyncController {
  FakeSync({this.isHost = false, SyncState? initial}) : _state = initial ?? const SyncState();

  @override
  final bool isHost;
  SyncState _state;

  @override
  SyncState get state => _state;
  set state(SyncState s) {
    _state = s;
    notifyListeners();
  }

  int syncCalls = 0;
  bool? listeningSet;
  String? unpaired;
  String? pairedQr;
  String? codeSeen;
  bool cancelled = false;
  int invites = 0;
  Object? pairError;
  DateTime? inviteExpires;
  PairingConfirm? hostConfirm;
  Completer<SyncDevice>? hostResult;
  bool codeAnswer = true;

  static const phone = SyncDevice(id: 'd1', name: 'Galaxy S25', platform: 'Android');

  @override
  Future<void> syncNow() async {
    syncCalls++;
  }

  @override
  Future<void> setListening(bool on) async {
    listeningSet = on;
    state = SyncState(listening: on, devices: _state.devices);
  }

  @override
  Future<PairingInvite> startPairing({required PairingConfirm confirm}) async {
    invites++;
    hostConfirm = confirm;
    hostResult = Completer<SyncDevice>();
    return PairingInvite(qr: 'REMI-QR-$invites', expiresAt: inviteExpires!, result: hostResult!.future);
  }

  @override
  Future<void> cancelPairing() async {
    cancelled = true;
  }

  @override
  Future<SyncDevice> pairWith(String qr, {required PairingConfirm confirm}) async {
    pairedQr = qr;
    final e = pairError;
    if (e != null) throw e;
    codeSeen = '4821';
    final ok = await confirm('4821');
    if (!ok) throw const SyncUiException('El emparejamiento se canceló.');
    return const SyncDevice(id: 'pc', name: 'PC de casa', platform: 'Windows');
  }

  @override
  Future<void> unpair(String id) async {
    unpaired = id;
  }
}

class FakeBackup implements BackupController {
  String? createdWith;
  Object? createError;
  Object? restoreError;
  String? restoredWith;
  List<int>? restoredBytes;
  RestoreSummary summary = const RestoreSummary(rows: 12, applied: 5);

  @override
  Future<List<int>> create(String password) async {
    final e = createError;
    if (e != null) throw e;
    createdWith = password;
    return [1, 2, 3];
  }

  @override
  Future<RestoreSummary> restore(List<int> bytes, String password) async {
    restoredWith = password;
    restoredBytes = bytes;
    final e = restoreError;
    if (e != null) throw e;
    return summary;
  }
}

class FakeFiles implements BackupFiles {
  String? savedName;
  List<int>? savedBytes;
  bool saveOk = true;
  PickedBackup? toPick;

  @override
  Future<bool> save(String fileName, List<int> bytes) async {
    savedName = fileName;
    savedBytes = bytes;
    return saveOk;
  }

  @override
  Future<PickedBackup?> pick() async => toPick;
}

Future<void> pumpSettings(
  WidgetTester tester, {
  SyncController? sync,
  BackupController? backup,
  FakeFiles? files,
  QrScanner? scanner,
  Size size = phoneSize,
  double textScale = 1,
  DateTime Function()? clock,
  KeepUnlocked? keepUnlocked,
}) async {
  final repo = sampleRepository();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    testApp(
      RemiHome(
        repository: repo,
        money: repo,
        settings: repo,
        openUrl: FakeOpener().call,
        clock: clock ?? () => testNow,
        sync: sync,
        backup: backup,
        backupFiles: files,
        qrScanner: scanner,
        keepUnlocked: keepUnlocked,
      ),
      textScale: textScale,
    ),
  );
  await tester.pumpAndSettle();
  if (size.width < 1000) {
    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();
  } else {
    await tester.tap(find.bySemanticsLabel('Sincronización y respaldo'));
    await tester.pumpAndSettle();
  }
}

/// Abre el cuadro de la PC sin esperar a que se "asiente": la cuenta regresiva
/// repinta cada segundo.
Future<void> openPairing(WidgetTester tester) async {
  final f = find.text('Emparejar celular');
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump();
  await tester.pump();
}

Future<void> enter(WidgetTester tester, String label, String text) async {
  final f = find.widgetWithText(TextField, label);
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

void main() {
  const pc = SyncDevice(id: 'd1', name: 'PC de casa', platform: 'Windows');

  group('sin controladores', () {
    testWidgets('Ajustes avisa que no hay sincronización ni respaldo', (tester) async {
      await pumpSettings(tester);
      expect(find.text('La sincronización todavía no está disponible en este dispositivo.'), findsOneWidget);
      await tester.ensureVisible(find.text('El respaldo todavía no está disponible en este dispositivo.'));
      expect(find.text('El respaldo todavía no está disponible en este dispositivo.'), findsOneWidget);
    });
  });

  group('celular · sincronizar', () {
    testWidgets('sin dispositivos: invita a emparejar y no deja sincronizar', (tester) async {
      final s = FakeSync();
      await pumpSettings(tester, sync: s);
      expect(find.text('Primero empareja un dispositivo.'), findsOneWidget);
      final btn = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Sincronizar ahora'));
      expect(btn.onPressed, isNull);
      expect(find.text('Aceptar sincronización'), findsNothing); // solo en la PC
    });

    testWidgets('Sincronizar ahora llama al controlador y muestra el resultado', (tester) async {
      final s = FakeSync(initial: SyncState(devices: [pc.copyWithSync(DateTime(2026, 12, 12, 7, 30))]));
      await pumpSettings(tester, sync: s);
      await tester.ensureVisible(find.textContaining('Windows · Última sincronización:'));
      expect(find.textContaining('Windows · Última sincronización:'), findsOneWidget);
      await tapVisible(tester, find.text('Sincronizar ahora'));
      expect(s.syncCalls, 1);

      s.state = SyncState(
        syncing: true,
        devices: s.state.devices,
      );
      await tester.pump();
      expect(find.text('Sincronizando…'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Sincronizar ahora')).onPressed, isNull);

      s.state = SyncState(
        lastResult: SyncOutcome(sent: 3, received: 5, at: testNow),
        devices: s.state.devices,
      );
      await tester.pump();
      expect(find.text('Sincronizado: 3 cambios enviados, 5 recibidos'), findsOneWidget);

      s.state = SyncState(lastError: 'No encontré el otro dispositivo.', devices: s.state.devices);
      await tester.pump();
      expect(find.text('No encontré el otro dispositivo.'), findsOneWidget);
      expect(find.textContaining('Sincronizado:'), findsNothing);
    });

    testWidgets('Desemparejar pide confirmar y avisa del otro dispositivo', (tester) async {
      final s = FakeSync(initial: SyncState(devices: const [pc]));
      await pumpSettings(tester, sync: s);
      await tapVisible(tester, find.text('Desemparejar'));
      expect(find.textContaining('desempareja también en el otro dispositivo'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(s.unpaired, isNull);

      await tapVisible(tester, find.text('Desemparejar'));
      await tester.tap(find.widgetWithText(FilledButton, 'Desemparejar'));
      await tester.pumpAndSettle();
      expect(s.unpaired, 'd1');
      expect(find.textContaining('Recuerda hacer lo mismo en el otro dispositivo'), findsOneWidget);
    });
  });

  group('celular · emparejar', () {
    testWidgets('escanea, compara el código y queda emparejado', (tester) async {
      final s = FakeSync();
      await pumpSettings(tester, sync: s, scanner: (_) async => const QrScanResult.scanned('QR-DE-LA-PC'));
      await tapVisible(tester, find.text('Emparejar con la PC'));
      expect(s.pairedQr, 'QR-DE-LA-PC');
      expect(find.text('4821'), findsOneWidget);
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(find.text('Emparejado con PC de casa.'), findsOneWidget);
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      expect(find.text('Emparejado con PC de casa.'), findsOneWidget); // queda en Ajustes
    });

    testWidgets('"No coincide" cancela y lo dice', (tester) async {
      final s = FakeSync();
      await pumpSettings(tester, sync: s, scanner: (_) async => const QrScanResult.scanned('QR'));
      await tapVisible(tester, find.text('Emparejar con la PC'));
      await tester.tap(find.text('No coincide'));
      await tester.pumpAndSettle();
      expect(find.text('El emparejamiento se canceló.'), findsOneWidget);
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('cámara denegada: mensaje claro y sigue en Ajustes', (tester) async {
      final s = FakeSync();
      await pumpSettings(tester, sync: s, scanner: (_) async => const QrScanResult(QrScanStatus.permissionDenied));
      await tapVisible(tester, find.text('Emparejar con la PC'));
      expect(find.textContaining('Remi necesita la cámara'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(s.pairedQr, isNull);
    });

    testWidgets('escáner cancelado: no pasa nada', (tester) async {
      final s = FakeSync();
      await pumpSettings(tester, sync: s, scanner: (_) async => const QrScanResult(QrScanStatus.cancelled));
      await tapVisible(tester, find.text('Emparejar con la PC'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(s.pairedQr, isNull);
    });

    testWidgets('QR inválido o vencido: muestra el mensaje del controlador', (tester) async {
      final s = FakeSync()..pairError = const SyncUiException('El código QR venció. Genera uno nuevo.');
      await pumpSettings(tester, sync: s, scanner: (_) async => const QrScanResult.scanned('viejo'));
      await tapVisible(tester, find.text('Emparejar con la PC'));
      expect(find.text('El código QR venció. Genera uno nuevo.'), findsOneWidget);
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('un error inesperado no muestra su texto', (tester) async {
      final s = FakeSync()..pairError = StateError('clave secreta 1234');
      await pumpSettings(tester, sync: s, scanner: (_) async => const QrScanResult.scanned('x'));
      await tapVisible(tester, find.text('Emparejar con la PC'));
      expect(find.text('No se pudo emparejar. Intenta de nuevo.'), findsOneWidget);
      expect(find.textContaining('secreta'), findsNothing);
    });
  });

  group('PC', () {
    testWidgets('interruptor "Aceptar sincronización"', (tester) async {
      final s = FakeSync(isHost: true, initial: SyncState(devices: const [pc]));
      await pumpSettings(tester, sync: s, backup: FakeBackup(), size: desktopSize);
      expect(find.textContaining('No recibe'), findsOneWidget);
      // La PC no inicia la sincronización: solo dice desde dónde hacerlo.
      expect(find.text('Sincronizar ahora'), findsNothing);
      expect(find.textContaining('en el celular'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(s.listeningSet, isTrue);
      expect(find.text('Listo para recibir del celular'), findsOneWidget);
    });

    testWidgets('QR con cuenta regresiva, código y confirmación', (tester) async {
      var now = testNow;
      final s = FakeSync(isHost: true)..inviteExpires = testNow.add(const Duration(minutes: 2));
      await pumpSettings(tester, sync: s, size: desktopSize, clock: () => now);
      await openPairing(tester);
      expect(find.byKey(const ValueKey('qr-code')), findsOneWidget);
      expect(find.text('Vence en 2:00'), findsOneWidget);

      now = testNow.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Vence en 0:59'), findsOneWidget);

      // El celular se conecta: aparece el código.
      final answer = s.hostConfirm!('0427');
      await tester.pump();
      expect(find.text('0427'), findsOneWidget);
      expect(find.byKey(const ValueKey('qr-code')), findsNothing);
      await tester.tap(find.text('Confirmar'));
      expect(await answer, isTrue);
      s.hostResult!.complete(FakeSync.phone);
      await tester.pump();
      await tester.pump();
      expect(find.text('Emparejado con Galaxy S25.'), findsOneWidget);
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
    });

    testWidgets('"No coincide" responde que no', (tester) async {
      final s = FakeSync(isHost: true)..inviteExpires = testNow.add(const Duration(minutes: 2));
      await pumpSettings(tester, sync: s, size: desktopSize);
      await openPairing(tester);
      final answer = s.hostConfirm!('1111');
      await tester.pump();
      await tester.tap(find.text('No coincide'));
      expect(await answer, isFalse);
      s.hostResult!.completeError(const SyncUiException('El emparejamiento se canceló.'));
      await tester.pump();
      await tester.pump();
      expect(find.text('El emparejamiento se canceló.'), findsOneWidget);
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      expect(s.cancelled, isTrue);
    });

    testWidgets('el QR vence a los 2 minutos y se puede generar otro', (tester) async {
      var now = testNow;
      final s = FakeSync(isHost: true)..inviteExpires = testNow.add(const Duration(minutes: 2));
      await pumpSettings(tester, sync: s, size: desktopSize, clock: () => now);
      await openPairing(tester);
      expect(s.invites, 1);
      now = testNow.add(const Duration(minutes: 2, seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('El código QR venció.'), findsOneWidget);
      expect(find.byKey(const ValueKey('qr-code')), findsNothing);

      s.inviteExpires = now.add(const Duration(minutes: 2));
      await tester.tap(find.widgetWithText(FilledButton, 'Generar otro'));
      await tester.pump();
      await tester.pump();
      expect(s.invites, 2);
      expect(s.cancelled, isTrue);
      expect(find.byKey(const ValueKey('qr-code')), findsOneWidget);
      expect(find.text('Vence en 2:00'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
    });
  });

  group('respaldo', () {
    testWidgets('crear: advertencia, contraseña mínima, confirmación y guardado', (tester) async {
      final b = FakeBackup();
      final f = FakeFiles();
      await pumpSettings(tester, sync: FakeSync(), backup: b, files: f);
      await tapVisible(tester, find.text('Crear respaldo'));
      expect(find.textContaining('no hay forma de recuperar el respaldo'), findsOneWidget);
      final go = find.widgetWithText(FilledButton, 'Crear y guardar');
      expect(tester.widget<FilledButton>(go).onPressed, isNull);

      await enter(tester, 'Contraseña del respaldo (mínimo 10 caracteres)', 'corta');
      expect(find.text('Usa al menos 10 caracteres.'), findsOneWidget);
      await enter(tester, 'Contraseña del respaldo (mínimo 10 caracteres)', 'una-clave-larga');
      await enter(tester, 'Repite la contraseña', 'una-clave-larg');
      expect(find.text('No coincide con la contraseña de arriba.'), findsOneWidget);
      expect(tester.widget<FilledButton>(go).onPressed, isNull);

      await enter(tester, 'Repite la contraseña', 'una-clave-larga');
      expect(tester.widget<FilledButton>(go).onPressed, isNotNull);
      await tester.tap(go);
      await tester.pumpAndSettle();
      expect(b.createdWith, 'una-clave-larga');
      expect(f.savedName, 'remi-2026-12-12.remibak');
      expect(f.savedBytes, [1, 2, 3]);
      expect(find.textContaining('Respaldo guardado'), findsOneWidget);
    });

    testWidgets('crear: si cancelan el guardado, lo dice', (tester) async {
      final f = FakeFiles()..saveOk = false;
      await pumpSettings(tester, sync: FakeSync(), backup: FakeBackup(), files: f);
      await tapVisible(tester, find.text('Crear respaldo'));
      await enter(tester, 'Contraseña del respaldo (mínimo 10 caracteres)', '1234567890');
      await enter(tester, 'Repite la contraseña', '1234567890');
      await tester.tap(find.widgetWithText(FilledButton, 'Crear y guardar'));
      await tester.pumpAndSettle();
      expect(find.text('No se guardó el respaldo.'), findsOneWidget);
    });

    testWidgets('guardar y abrir el archivo van con el bloqueo en pausa', (tester) async {
      var pauses = 0;
      Future<T> keep<T>(Future<T> Function() action) {
        pauses++;
        return action();
      }

      final f = FakeFiles()..toPick = const PickedBackup('remi-2026-12-01.remibak', [9]);
      await pumpSettings(tester, sync: FakeSync(), backup: FakeBackup(), files: f, keepUnlocked: keep);
      await tapVisible(tester, find.text('Crear respaldo'));
      await enter(tester, 'Contraseña del respaldo (mínimo 10 caracteres)', '1234567890');
      await enter(tester, 'Repite la contraseña', '1234567890');
      await tester.tap(find.widgetWithText(FilledButton, 'Crear y guardar'));
      await tester.pumpAndSettle();
      expect(pauses, 1);
      await tapVisible(tester, find.text('Restaurar'));
      await tester.tap(find.text('Elegir archivo .remibak'));
      await tester.pumpAndSettle();
      expect(pauses, 2);
    });

    testWidgets('crear: un error del controlador se muestra en el cuadro', (tester) async {
      final b = FakeBackup()..createError = const BackupUiException('No se pudo crear el respaldo.');
      await pumpSettings(tester, sync: FakeSync(), backup: b, files: FakeFiles());
      await tapVisible(tester, find.text('Crear respaldo'));
      await enter(tester, 'Contraseña del respaldo (mínimo 10 caracteres)', '1234567890');
      await enter(tester, 'Repite la contraseña', '1234567890');
      await tester.tap(find.widgetWithText(FilledButton, 'Crear y guardar'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo crear el respaldo.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('restaurar: contraseña mala y luego buena, con cantidades', (tester) async {
      final b = FakeBackup()..restoreError = const BackupUiException('La contraseña no es correcta o el archivo está alterado.');
      final f = FakeFiles()..toPick = const PickedBackup('remi-2026-12-01.remibak', [9, 9]);
      await pumpSettings(tester, sync: FakeSync(), backup: b, files: f);
      await tapVisible(tester, find.text('Restaurar'));
      expect(find.textContaining('no borra nada'), findsOneWidget);
      final go = find.widgetWithText(FilledButton, 'Restaurar');
      expect(tester.widget<FilledButton>(go).onPressed, isNull);

      await tester.tap(find.text('Elegir archivo .remibak'));
      await tester.pumpAndSettle();
      expect(find.text('Archivo: remi-2026-12-01.remibak'), findsOneWidget);
      await enter(tester, 'Contraseña del respaldo', 'equivocada-123');
      await tester.tap(go);
      await tester.pumpAndSettle();
      expect(find.text('La contraseña no es correcta o el archivo está alterado.'), findsOneWidget);
      expect(b.restoredBytes, [9, 9]);

      b.restoreError = null;
      await enter(tester, 'Contraseña del respaldo', 'la-buena-clave');
      await tester.tap(go);
      await tester.pumpAndSettle();
      expect(find.textContaining('traía 12 elementos. 5 se agregaron'), findsOneWidget);
      expect(find.textContaining('7 ya estaban'), findsOneWidget);
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('5 de 12 elementos'), findsOneWidget);
    });

    testWidgets('restaurar: rechaza un archivo que no es .remibak', (tester) async {
      final f = FakeFiles()..toPick = const PickedBackup('foto.png', [1]);
      await pumpSettings(tester, sync: FakeSync(), backup: FakeBackup(), files: f);
      await tapVisible(tester, find.text('Restaurar'));
      await tester.tap(find.text('Elegir archivo .remibak'));
      await tester.pumpAndSettle();
      expect(find.text('Ese archivo no es un respaldo de Remi (.remibak).'), findsOneWidget);
      expect(find.textContaining('Archivo:'), findsNothing);
    });

    test('nombre del archivo', () {
      expect(backupFileName(DateTime(2027, 1, 5)), 'remi-2027-01-05.remibak');
    });
  });

  group('accesibilidad', () {
    testWidgets('texto a 1,3x sin desbordes y botones de 48 dp', (tester) async {
      final s = FakeSync(initial: SyncState(devices: const [pc], lastResult: SyncOutcome(sent: 1, received: 0, at: testNow)));
      await pumpSettings(tester, sync: s, backup: FakeBackup(), textScale: 1.3);
      expect(find.text('Sincronizado: 1 cambio enviado, 0 recibidos'), findsOneWidget);
      for (final label in ['Sincronizar ahora', 'Emparejar con la PC', 'Desemparejar', 'Crear respaldo', 'Restaurar']) {
        final f = find.text(label).first;
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        final box = tester.getSize(find.ancestor(of: f, matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first);
        expect(box.height, greaterThanOrEqualTo(48), reason: label);
        expect(box.width, greaterThanOrEqualTo(48), reason: label);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('el cuadro de emparejar a 1,3x en la PC no se desborda', (tester) async {
      final s = FakeSync(isHost: true)..inviteExpires = testNow.add(const Duration(minutes: 2));
      await pumpSettings(tester, sync: s, size: desktopSize, textScale: 1.3);
      await openPairing(tester);
      expect(find.byKey(const ValueKey('qr-code')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
    });
  });
}

extension on SyncDevice {
  SyncDevice copyWithSync(DateTime at) => SyncDevice(id: id, name: name, platform: platform, lastSync: at);
}
