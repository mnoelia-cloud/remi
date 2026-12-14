import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/notify/ports.dart';
import 'package:remi/notify/summary_cache.dart';

import 'fakes.dart';

void main() {
  late MemoryKeyValueStore store;
  late SummaryCache cache;

  setUp(() {
    store = MemoryKeyValueStore();
    cache = SummaryCache(store);
  });

  final items = [
    reminder('a', title: 'Pagar a Juan', due: DateTime(2026, 12, 13, 10), amountCents: 500000),
    reminder('b', title: 'Turno médico', due: DateTime(2026, 12, 13, 18)),
    reminder('c', title: 'Cumple', due: DateTime(2026, 12, 13), allDay: true),
    reminder('d', title: 'Seguro', due: DateTime(2026, 12, 10, 9)),
    reminder('e', title: 'Luz', due: DateTime(2026, 12, 20, 9)),
    reminder('f', title: 'Ya hecho', due: DateTime(2026, 12, 13, 9), status: ReminderStatus.hecho),
  ];

  test('guarda solo vencimientos de los activos, sin títulos ni montos', () async {
    expect(await cache.save(items), isTrue);
    final text = store.values[SummaryCache.dueKey]!;
    for (final secret in ['Juan', 'médico', 'Cumple', 'Seguro', 'Luz', 'hecho', '5000']) {
      expect(text, isNot(contains(secret)));
    }
    final dues = await cache.load();
    expect(dues, hasLength(5));
    expect(dues, contains(CachedDue(DateTime(2026, 12, 13), allDay: true)));
    expect(dues, contains(CachedDue(DateTime(2026, 12, 13, 18))));
  });

  test('no reescribe si nada cambió', () async {
    expect(await cache.save(items), isTrue);
    expect(await cache.save(items.reversed), isFalse);
    // Otra instancia (app reabierta) tampoco reescribe.
    expect(await SummaryCache(store).save(items), isFalse);
    expect(await cache.save(items.take(2)), isTrue);
  });

  test('cuenta lo de hoy y lo vencido como la pantalla Hoy', () async {
    await cache.save(items);
    expect(await cache.lineAt(DateTime(2026, 12, 13, 0, 0)), '3 para hoy · 1 vencido');
    // Un día después, lo de ayer quedó vencido.
    expect(await cache.lineAt(DateTime(2026, 12, 14, 0, 0)), '0 para hoy · 4 vencidos');
    final s = (await cache.summaryAt(DateTime(2026, 12, 13)))!;
    expect(s.proximos, hasLength(1));
  });

  test('sin nada para hoy ni vencido', () async {
    await cache.save([reminder('x', due: DateTime(2026, 12, 20, 9))]);
    expect(await cache.lineAt(DateTime(2026, 12, 13)), 'Nada para hoy');
  });

  test('si nunca se guardó, invita a abrir Remi', () async {
    expect(await cache.summaryAt(DateTime(2026, 12, 13)), isNull);
    expect(await cache.lineAt(DateTime(2026, 12, 13)), 'Abre Remi para ver tu día');
  });

  test('dañado: como si no hubiera nada', () async {
    store.values[SummaryCache.dueKey] = '{roto';
    expect(await cache.load(), isNull);
  });

  group('"Hecho" con Remi bloqueado (markDone)', () {
    test('lo que no se repite deja de contarse', () async {
      await cache.save(items);
      expect(await cache.markDone('b', occurrence: DateTime(2026, 12, 13, 18)), isTrue);
      expect(await cache.lineAt(DateTime(2026, 12, 13)), '2 para hoy · 1 vencido');
      // Ya no está: no cambia nada.
      expect(await cache.markDone('b'), isFalse);
      expect(await cache.markDone('no-existe'), isFalse);
    });

    test('si su vencimiento es posterior a la repetición tocada, no se toca', () async {
      await cache.save(items);
      expect(await cache.markDone('e', occurrence: DateTime(2026, 12, 13, 9)), isFalse);
      expect(await cache.load(), hasLength(5));
    });

    test('lo que se repite pasa a su próximo vencimiento, como en el repositorio', () async {
      final now = DateTime(2026, 12, 13, 21);
      await cache.save([
        reminder('med', type: ReminderType.medicina, due: DateTime(2026, 12, 10, 20),
            repeat: const RepeatRule(freq: RepeatFreq.diaria)),
        reminder('luz', type: ReminderType.factura, due: DateTime(2026, 10, 5, 9),
            repeat: const RepeatRule(freq: RepeatFreq.mensual)),
      ]);
      expect(await cache.markDone('med', now: now), isTrue);
      expect(await cache.markDone('luz', now: now), isTrue);
      final dues = (await cache.load())!.map((d) => d.due).toList();
      // La medicina atrasada sigue desde hoy; la factura no saltea ninguna.
      expect(dues, [DateTime(2026, 11, 5, 9), DateTime(2026, 12, 13, 20)]);
      // Dos "Hecho" seguidos avanzan dos veces.
      expect(await cache.markDone('luz', now: now), isTrue);
      expect((await cache.load())!.first.due, DateTime(2026, 12, 5, 9));
    });

    test('lo guardado sigue sin títulos ni ids (solo una huella)', () async {
      await cache.save([reminder('id-secreto-123', title: 'Pagar a Juan', due: DateTime(2026, 12, 13))]);
      final text = store.values[SummaryCache.dueKey]!;
      expect(text, isNot(contains('id-secreto-123')));
      expect(text, isNot(contains('Juan')));
      expect(await cache.markDone('id-secreto-123'), isTrue);
    });

    test('lee el formato anterior', () async {
      store.values[SummaryCache.dueKey] =
          '{"v":1,"d":[["2026-12-13T00:00:00",1],["2026-12-13T18:00:00"]]}';
      expect(await cache.load(), [
        CachedDue(DateTime(2026, 12, 13), allDay: true),
        CachedDue(DateTime(2026, 12, 13, 18)),
      ]);
    });
  });

  test('recuerda el día del último resumen mostrado', () async {
    expect(await cache.lastShownDay(), isNull);
    await cache.markShown(DateTime(2026, 12, 13, 0, 0, 30));
    expect(await cache.lastShownDay(), DateTime(2026, 12, 13));
  });
}
