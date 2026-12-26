// Protocolo 2: fotos, documentos borrados, versiones distintas y topes, sobre
// sockets reales en 127.0.0.1.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/db/database.dart' show RemiDatabase;
import 'package:remi/data/drift_repository.dart';
import 'package:remi/data/in_memory_repository.dart';
import 'package:remi/data/sync_store.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/security/secure_store.dart';
import 'package:remi/sync/network.dart';
import 'package:remi/sync/pairing.dart';
import 'package:remi/sync/protocol.dart';
import 'package:remi/sync/session.dart';
import 'package:remi/sync/sync_service.dart' show InMemoryDevicesStore, SyncService;
import 'package:remi/sync/sync_errors.dart';

import '../data/repository_contract.dart' show draft;
import '../data/sync_contract.dart' show dump;

Matcher hasCode(SyncErrorCode c) => throwsA(isA<SyncException>().having((e) => e.code, 'code', c));

/// Anota las fotos que se piden para mandar y las que llegan para aplicar.
class SpyStore implements SyncStore {
  SpyStore(this.inner);
  final InMemoryReminderRepository inner;
  final List<String> sentPhotos = [];
  int appliedCalls = 0;
  int receivedPhotos = 0;

  /// Si no es nulo, al pedir esa foto falla (corta la sesión a mitad).
  int? failAfterPhotos;

  @override
  Future<List<SyncRow>> photoRows(Iterable<String> ids) {
    if (failAfterPhotos != null && sentPhotos.length >= failAfterPhotos!) {
      throw const SyncException(SyncErrorCode.connectionClosed);
    }
    sentPhotos.addAll(ids);
    return inner.photoRows(ids);
  }

  @override
  Future<SyncApplyResult> applyRows(List<SyncRow> rows) {
    appliedCalls++;
    receivedPhotos += rows.where(isLivePhotoRow).length;
    return inner.applyRows(rows);
  }

  @override
  Future<List<SyncRow>> rowsWithoutPhotos() => inner.rowsWithoutPhotos();
  @override
  Future<List<String>> photoIds() => inner.photoIds();
  @override
  Future<List<SyncRow>> exportAll() => inner.exportAll();
  @override
  Future<List<SyncRow>> rowsNewerThan(Map<String, int> vector) => inner.rowsNewerThan(vector);
  @override
  Future<Map<String, int>> versionVector() => inner.versionVector();
}

void main() {
  late DateTime now;
  late DeviceKeys pcKeys, phoneKeys;
  late InMemoryReminderRepository pcRepo, phoneRepo;
  late SpyStore pc, phone;
  late SyncServer server;
  final due = DateTime(2026, 12, 30, 9);
  Object? serverError;
  SessionResult? serverResult;
  late Completer<void> serverDone;

  setUpAll(() async {
    // Dos bases en memoria distintas (una por equipo): no comparten nada.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final wk = List<int>.generate(32, (i) => i + 1);
    pcKeys = await DeviceKeys.loadOrCreate(MemorySecureStore(), wrapKey: wk);
    phoneKeys = await DeviceKeys.loadOrCreate(MemorySecureStore(), wrapKey: wk);
  });

  /// Qué hace la PC con cada conexión (se cambia para imitar otra versión).
  late Future<void> Function(SecureChannel ch) serve;

  setUp(() async {
    now = DateTime(2026, 12, 26, 10);
    pcRepo = InMemoryReminderRepository(deviceId: 'pc', clock: () => now);
    phoneRepo = InMemoryReminderRepository(deviceId: 'cel', clock: () => now);
    pc = SpyStore(pcRepo);
    phone = SpyStore(phoneRepo);
    serve = (ch) async => serverResult = await runSyncAsServer(ch, pc);
    server = SyncServer(
      allowLoopback: true,
      preferredPort: 0,
      onConnection: (t, _) async {
        try {
          final hs = await serverHandshake(t, keys: pcKeys, isPaired: (_) => true);
          await serve(hs.channel);
        } catch (e) {
          serverError = e;
          rethrow;
        } finally {
          serverDone.complete();
        }
      },
    );
    await server.start(address: InternetAddress.loopbackIPv4);
  });

  tearDown(() async {
    await server.stop();
    await pcRepo.close();
    await phoneRepo.close();
  });

  /// Conecta el celular a la PC y corre [run] sobre el canal. Espera al servidor.
  Future<T> connect<T>(Future<T> Function(SecureChannel ch) run) async {
    serverError = null;
    serverResult = null;
    serverDone = Completer<void>();
    final t = await const SyncClient(allowLoopback: true).connect(InternetAddress.loopbackIPv4, server.port);
    try {
      final hs = await clientHandshake(t, keys: phoneKeys, serverPublic: pcKeys.publicKey);
      return await run(hs.channel);
    } finally {
      await t.close();
      await serverDone.future.timeout(const Duration(seconds: 20));
    }
  }

  Future<SessionResult> sync() => connect((ch) => runSyncAsClient(ch, phone));

  List<int> noise(int n, int seed) {
    final r = Random(seed);
    return List.generate(n, (_) => r.nextInt(256));
  }

  Future<Reminder> document(InMemoryReminderRepository repo, [String title = 'DNI']) =>
      repo.save(draft(title, due, type: ReminderType.documento));

  test('una foto llega al otro lado una sola vez; la segunda sincronización no la reenvía', () async {
    final doc = await document(pcRepo);
    final a = await pcRepo.addAttachment(reminderId: doc.id, bytes: noise(kMaxPhotoBytes, 1));
    final otro = await document(phoneRepo, 'Licencia');
    final b = await phoneRepo.addAttachment(reminderId: otro.id, bytes: noise(kMaxPhotoBytes, 2));

    final first = await sync();
    expect(pc.sentPhotos, [a.id]);
    expect(phone.sentPhotos, [b.id]);
    expect((pc.receivedPhotos, phone.receivedPhotos), (1, 1));
    expect(first.pendingPhotos, 0);
    expect((pc.appliedCalls, phone.appliedCalls), (1, 1), reason: 'una sola aplicación por sesión');
    expect(await dump(pcRepo), await dump(phoneRepo));
    expect((await phoneRepo.watchAttachments(reminderId: doc.id).first).single.bytes, noise(kMaxPhotoBytes, 1));

    pc.sentPhotos.clear();
    phone.sentPhotos.clear();
    final second = await sync();
    expect((second.sent, second.received), (0, 0));
    expect(pc.sentPhotos, isEmpty);
    expect(phone.sentPhotos, isEmpty);
    expect((pc.receivedPhotos, phone.receivedPhotos), (1, 1));
  });

  test('borrar un documento borra sus fotos en el otro lado', () async {
    final doc = await document(pcRepo);
    await pcRepo.addAttachment(reminderId: doc.id, bytes: noise(3000, 1));
    await sync();
    expect(await phoneRepo.photoIds(), hasLength(1));
    now = now.add(const Duration(minutes: 1));
    await phoneRepo.delete(doc.id);
    await sync();
    expect(await pcRepo.photoIds(), isEmpty);
    expect((await pcRepo.exportAll()).where(isLivePhotoRow), isEmpty);
    await sync();
    expect(await dump(pcRepo), await dump(phoneRepo));
    expect(await phoneRepo.photoIds(), isEmpty);
  });

  test('borrar el documento en un lado y sumarle una foto en el otro: no queda ninguna', () async {
    final doc = await document(pcRepo);
    await sync();
    now = now.add(const Duration(minutes: 1));
    await phoneRepo.addAttachment(reminderId: doc.id, bytes: noise(3000, 1));
    now = now.add(const Duration(minutes: 1));
    await pcRepo.delete(doc.id);
    await sync();
    await sync();
    expect(await pcRepo.photoIds(), isEmpty);
    expect(await phoneRepo.photoIds(), isEmpty);
    expect(await dump(pcRepo), await dump(phoneRepo));
  });

  test('borrar una foto suelta se propaga', () async {
    final doc = await document(pcRepo);
    final a = await pcRepo.addAttachment(reminderId: doc.id, bytes: noise(3000, 1));
    await pcRepo.addAttachment(reminderId: doc.id, bytes: noise(3000, 2));
    await sync();
    now = now.add(const Duration(minutes: 1));
    await phoneRepo.deleteAttachment(a.id);
    await sync();
    expect(await pcRepo.photoIds(), hasLength(1));
    expect(await dump(pcRepo), await dump(phoneRepo));
  });

  test('si se corta a mitad de las fotos, ningún lado guarda nada', () async {
    final doc = await document(phoneRepo);
    for (var i = 0; i < 3; i++) {
      await phoneRepo.addAttachment(reminderId: doc.id, bytes: noise(kMaxPhotoBytes, i));
    }
    await document(pcRepo, 'De la PC');
    final before = (await dump(pcRepo), await dump(phoneRepo));
    phone.failAfterPhotos = 2;
    await expectLater(sync(), throwsA(isA<SyncException>()));
    expect(serverError, isNotNull);
    expect((pc.appliedCalls, phone.appliedCalls), (0, 0));
    expect((await dump(pcRepo), await dump(phoneRepo)), before);
  });

  test('tope de fotos por sincronización: el resto viaja la vez siguiente', () async {
    const total = kMaxPhotosPerSession + 5;
    for (var i = 0; i < total; i++) {
      final doc = await document(pcRepo, 'Doc $i');
      await pcRepo.addAttachment(reminderId: doc.id, bytes: noise(400, i));
    }
    final first = await sync();
    expect(first.pendingPhotos, 5);
    expect(serverResult!.pendingPhotos, 5);
    expect(await phoneRepo.photoIds(), hasLength(kMaxPhotosPerSession));
    final second = await sync();
    expect(second.pendingPhotos, 0);
    expect(await phoneRepo.photoIds(), await pcRepo.photoIds());
    expect(phone.sentPhotos, isEmpty);
    expect(pc.sentPhotos.toSet(), hasLength(total));
    expect(pc.sentPhotos, hasLength(total));
  });

  test('muchas fotos grandes en las dos direcciones (más que el búfer del socket)', () async {
    for (var i = 0; i < 20; i++) {
      await pcRepo.addAttachment(reminderId: (await document(pcRepo, 'PC $i')).id, bytes: noise(kMaxPhotoBytes, i));
      await phoneRepo.addAttachment(
          reminderId: (await document(phoneRepo, 'Cel $i')).id, bytes: noise(kMaxPhotoBytes, 100 + i));
    }
    final clock = Stopwatch()..start();
    final result = await sync();
    // ignore: avoid_print
    print('40 fotos de 700 KB por sockets: ${clock.elapsedMilliseconds}ms');
    expect(result.pendingPhotos, 0);
    expect(await phoneRepo.photoIds(), hasLength(40));
    expect(await dump(pcRepo), await dump(phoneRepo));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('con la base real (Drift): la foto llega y borrar el documento la borra en el otro lado', () async {
    final a = DriftReminderRepository(RemiDatabase.inMemory(), deviceId: 'pc', clock: () => now);
    final b = DriftReminderRepository(RemiDatabase.inMemory(), deviceId: 'cel', clock: () => now);
    serve = (ch) async => serverResult = await runSyncAsServer(ch, a);
    Future<SessionResult> driftSync() => connect((ch) => runSyncAsClient(ch, b));

    final doc = await a.save(draft('DNI', due, type: ReminderType.documento));
    final photo = await a.addAttachment(reminderId: doc.id, bytes: noise(kMaxPhotoBytes, 7));
    await driftSync();
    expect(await b.photoIds(), [photo.id]);
    expect((await b.watchAttachments(reminderId: doc.id).first).single.bytes, photo.bytes);
    now = now.add(const Duration(minutes: 1));
    await b.delete(doc.id);
    await driftSync();
    expect(await a.photoIds(), isEmpty);
    await driftSync();
    expect(await dump(a), await dump(b));
    await a.close();
    await b.close();
  });

  // ---- Versión 1 ----

  const oldVector = SyncMessage(MessageType.vector, {'v': <String, Object?>{}});

  test('cliente versión 1 contra servidor nuevo: error claro y no se toca nada', () async {
    await document(pcRepo);
    final before = await dump(pcRepo);
    final reply = await connect((ch) async {
      await ch.send(oldVector);
      return ch.receive();
    });
    // La versión 1 ante un `error` muestra un fallo general y corta.
    expect(reply.type, MessageType.error);
    expect(serverError, isA<SyncException>().having((e) => e.code, 'code', SyncErrorCode.updateRequired));
    expect((serverError as SyncException).message, contains('actualiza Remi en los dos equipos'));
    expect(pc.appliedCalls, 0);
    expect(await dump(pcRepo), before);
  });

  test('cliente nuevo contra servidor versión 1: error claro y no se manda nada', () async {
    await document(phoneRepo);
    final before = await dump(phoneRepo);
    final afterVector = <String>[];
    serve = (ch) async {
      await ch.receive(); // la versión 1 no mira `pv`
      await ch.send(oldVector);
      // Lo siguiente que espera son filas: no debe llegar ninguna.
      afterVector.add((await ch.receive()).type);
    };
    await expectLater(sync(), hasCode(SyncErrorCode.updateRequired));
    expect(afterVector, isEmpty);
    expect(phone.appliedCalls, 0);
    expect(await dump(phoneRepo), before);
  });

  test('emparejar con una versión 1: error claro y no se guarda el dispositivo', () async {
    final secret = List.filled(16, 5);
    final old = SyncServer(
      allowLoopback: true,
      preferredPort: 0,
      onConnection: (t, _) async {
        final hs = await serverHandshake(t, keys: pcKeys, isPaired: (_) => false, pairingSecret: secret);
        await hs.channel.receive();
        // El saludo de la versión 1 no traía `pv`.
        await hs.channel.send(const SyncMessage(MessageType.hello, {'id': 'pc', 'n': 'PC', 'p': 'windows'}));
        await hs.channel.receive(); // corta el otro lado
      },
    );
    await old.start(address: InternetAddress.loopbackIPv4);
    final devices = InMemoryDevicesStore(const DeviceIdentity(id: 'cel', name: 'Cel', platform: 'android'));
    final service = SyncService(store: phoneRepo, keys: phoneKeys, devices: devices, allowLoopback: true, clock: () => now);
    var asked = false;
    await expectLater(
      service.pairWith(
        PairingOffer(
          deviceId: 'pc',
          deviceName: 'PC',
          publicKey: pcKeys.publicKey,
          secret: secret,
          addresses: [InternetAddress.loopbackIPv4.address],
          port: old.port,
          expiresAt: now.add(const Duration(minutes: 1)),
        ),
        confirm: (_) async => asked = true,
      ),
      hasCode(SyncErrorCode.updateRequired),
    );
    expect(asked, isFalse);
    expect(await devices.pairedDevices(), isEmpty);
    await service.dispose();
    await old.stop();
  });

  // ---- Listas hostiles ----

  Future<void> expectRejected(List<SyncMessage> messages, SyncErrorCode code) async {
    await connect((ch) async {
      await ch.send(const SyncMessage(MessageType.vector, {'v': <String, Object?>{}, 'pv': 2}));
      await ch.receive();
      try {
        for (final m in messages) {
          await ch.send(m);
        }
      } on SyncException {
        // El servidor ya cortó.
      }
      await serverDone.future.timeout(const Duration(seconds: 20));
    });
    expect(serverError, isA<SyncException>().having((e) => e.code, 'code', code));
    expect(pc.appliedCalls, 0);
  }

  SyncMessage ids(Object? list, {bool last = true}) =>
      SyncMessage(MessageType.photos, {'ids': list, 'last': last});

  test('listas de ids inválidas se rechazan', () async {
    await expectRejected([ids('no es lista')], SyncErrorCode.protocolError);
    await expectRejected([ids(['a' * 129])], SyncErrorCode.protocolError);
    await expectRejected([ids([1])], SyncErrorCode.protocolError);
    await expectRejected([ids([''])], SyncErrorCode.protocolError);
    await expectRejected([ids(<String>[], last: false)], SyncErrorCode.protocolError);
    await expectRejected(
        [ids(List.generate(kMaxPhotoIdsPerMessage + 1, (i) => '$i'))], SyncErrorCode.protocolError);
    final full = ids(List.generate(kMaxPhotoIdsPerMessage, (i) => 'id$i'), last: false);
    await expectRejected(
        List.filled(kMaxPhotoIds ~/ kMaxPhotoIdsPerMessage + 1, full), SyncErrorCode.tooLarge);
  });

  test('más fotos que el tope en una sesión se rechazan', () async {
    Map<String, Object?> photo(int i) => {
          'k': 'attachment',
          'id': 'f$i',
          'o': 'x',
          'f': {'reminderId': 'r', 'mime': 'image/jpeg', 'data': 'AAAA', 'createdAt': 0, 'deleted': false},
          's': {'reminderId': 1, 'mime': 1, 'data': 1, 'createdAt': 1, 'deleted': 1},
        };
    await expectRejected([
      ids(<String>[]),
      SyncMessage(MessageType.rows,
          {'rows': [for (var i = 0; i <= kMaxPhotosPerSession; i++) photo(i)], 'last': true}),
    ], SyncErrorCode.tooLarge);
  });

  test('cada foto entra en un mensaje', () {
    expect(kMaxPhotoBase64Length + 4096, lessThan(kMaxMessageBytes));
    expect(kMaxPhotosPerSession * (kMaxPhotoBase64Length + 4096), lessThan(kMaxSessionBytes));
  });
}
