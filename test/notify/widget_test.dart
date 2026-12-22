// Widget de Android: cantidades por día, cuándo se actualiza, el botón (+) y
// que los archivos nativos coincidan con lo que escribe Dart.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/today.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_service.dart';
import 'package:remi/notify/notification_texts.dart';
import 'package:remi/notify/ports.dart';
import 'package:remi/notify/summary_cache.dart';
import 'package:remi/notify/widget_counts.dart';
import 'package:remi/notify/widget_port.dart';

import 'fakes.dart';

void main() {
  setUpAll(initTimeZones);

  group('widgetCounts', () {
    final now = DateTime(2026, 12, 22, 15, 30);

    test('30 días desde hoy, con la misma cuenta que summarize', () {
      final items = [
        reminder('a', due: DateTime(2026, 12, 20, 9)),
        reminder('b', due: DateTime(2026, 12, 22, 8)),
        reminder('c', due: DateTime(2026, 12, 22), allDay: true),
        reminder('d', due: DateTime(2026, 12, 24, 23, 59)),
        reminder('e', due: DateTime(2027, 3, 1)),
      ];
      final counts = widgetCounts(
        [for (final r in items) CachedDue(r.due, allDay: r.allDay)],
        now,
      );
      expect(counts, hasLength(30));
      expect(counts.keys.first, '2026-12-22');
      expect(counts.keys.last, '2027-01-20');
      expect(counts['2026-12-22'], [2, 1]);
      expect(counts['2026-12-23'], [0, 3]);
      expect(counts['2026-12-24'], [1, 3]);
      expect(counts['2026-12-25'], [0, 4]);
      for (var i = 0; i < 30; i++) {
        final day = DateTime(2026, 12, 22 + i);
        final s = summarize(items, day);
        expect(counts[widgetDayKey(day)], [s.hoy.length, s.vencidos.length]);
      }
    });

    test('solo fechas del calendario y números', () {
      final text = encodeWidgetCounts(widgetCounts([CachedDue(DateTime(2026, 12, 22, 8, 45))], now));
      expect(text, matches(RegExp(r'^\{("\d{4}-\d{2}-\d{2}":\[\d+,\d+\],?)+\}$')));
      expect(text, isNot(contains('08:45')));
    });

    test('sin vencimientos, ceros (no "sin datos")', () {
      expect(widgetCounts(const [], now).values, everyElement([0, 0]));
    });
  });

  group('servicio', () {
    late TestClock clock;
    late FakeNotificationPlatform platform;
    late MemoryKeyValueStore store;
    late FakeWidgetPort widget;

    NotificationService service() => NotificationService(
          platform: platform,
          store: store,
          clock: clock.call,
          listenToBackground: false,
          widget: widget,
        );

    setUp(() {
      clock = TestClock(DateTime(2026, 12, 22, 12));
      platform = FakeNotificationPlatform(clock: clock.call);
      store = MemoryKeyValueStore();
      widget = FakeWidgetPort();
    });

    final tarea = reminder('secreto-1', title: 'Pagarle a Juan', due: DateTime(2026, 12, 22, 15));

    List<dynamic> today() =>
        (jsonDecode(widget.published.last) as Map)['2026-12-22'] as List<dynamic>;

    test('sin nada guardado no publica: el widget dice "Abre Remi"', () async {
      await service().init();
      expect(widget.published, isEmpty);
    });

    test('cada reschedule publica cantidades sin ids ni títulos', () async {
      final s = service();
      await s.init();
      await s.reschedule([tarea]);
      expect(today(), [1, 0]);
      expect(widget.published.last, isNot(contains('secreto')));
      expect(widget.published.last, isNot(contains('Juan')));
      await s.reschedule([]);
      expect(today(), [0, 0]);
    });

    test('"Hecho" con Remi bloqueado actualiza, y refresh no lo revive', () async {
      final s = service();
      await s.init();
      await s.reschedule([tarea]);
      platform.tap(ParsedResponse(ResponseKind.hecho, tarea.id, tarea.due));
      await settle();
      expect(today(), [0, 0]);
      await s.refresh(); // Con la lista vieja, sin desbloquear.
      expect(today(), [0, 0]);
      expect(await s.summaryCache.lineAt(clock.now), NotificationTexts.summaryEmpty);
    });

    test('"Hecho" en algo diario pasa al siguiente una sola vez', () async {
      final daily = reminder(
        'd',
        due: DateTime(2026, 12, 22, 15),
        repeat: const RepeatRule(freq: RepeatFreq.diaria),
      );
      final s = service();
      await s.init();
      await s.reschedule([daily]);
      platform.tap(ParsedResponse(ResponseKind.hecho, daily.id, daily.due));
      await settle();
      await s.refresh();
      await s.refresh();
      final data = jsonDecode(widget.published.last) as Map;
      expect(data['2026-12-22'], [0, 0]);
      expect(data['2026-12-23'], [1, 0]);
    });

    test('"Hecho" en el isolate de fondo (app cerrada) actualiza el widget', () async {
      final s = service();
      await s.init();
      await s.reschedule([tarea]);
      final background = FakeWidgetPort();
      await NotificationService.handleInBackground(
        ParsedResponse(ResponseKind.hecho, tarea.id, tarea.due),
        platform: platform,
        store: store,
        clock: clock.call,
        widget: background,
      );
      expect((jsonDecode(background.published.single) as Map)['2026-12-22'], [0, 0]);
    });

    test('(+) que abrió Remi espera al desbloqueo y llega una sola vez', () async {
      widget.launch = Uri.parse(kWidgetNewUri);
      final s = service();
      await s.init();
      widget.taps.add(Uri.parse(kWidgetNewUri));
      await settle();
      final got = <NotificationAction>[];
      final sub = s.onAction.listen(got.add);
      await settle();
      expect(got.map((a) => a.kind), [NotificationActionKind.nuevo]);
      expect(got.single.needsAcknowledge, isFalse);
      await sub.cancel();
      final again = <NotificationAction>[];
      s.onAction.listen(again.add);
      await settle();
      expect(again, isEmpty);
      expect(store.values.containsKey(NotificationService.pendingActionsKey), isFalse);
    });

    test('(+) con la app desbloqueada llega al momento y pide mostrarla', () async {
      final s = service();
      var opened = 0;
      s.onOpenRequested = () => opened++;
      await s.init();
      final got = <NotificationAction>[];
      s.onAction.listen(got.add);
      widget.taps.add(Uri.parse(kWidgetNewUri));
      await settle();
      expect(got.map((a) => a.kind), [NotificationActionKind.nuevo]);
      expect(opened, 1);
    });

    test('otras Uris no hacen nada', () async {
      widget.launch = Uri.parse('remi://widget/borrar');
      final s = service();
      await s.init();
      final got = <NotificationAction>[];
      s.onAction.listen(got.add);
      for (final uri in ['remi://widget/nuevo?x=1', 'remi:hecho:abc', 'https://nuevo']) {
        widget.taps.add(Uri.parse(uri));
      }
      widget.taps.add(null);
      await settle();
      expect(got, isEmpty);
    });
  });

  group('archivos de Android', () {
    String read(String path) => File('android/app/src/main/$path').readAsStringSync();

    test('el proveedor usa la misma clave, Uri y nombre de clase', () {
      final kotlin = read('kotlin/com/remiapp/remi/RemiWidgetProvider.kt');
      expect(kotlin, contains('"$kWidgetDataKey"'));
      expect(kotlin, contains('"$kWidgetNewUri"'));
      expect(HomeWidgetPort.androidProvider, 'com.remiapp.remi.RemiWidgetProvider');
      expect(read('AndroidManifest.xml'), contains('android:name=".RemiWidgetProvider"'));
    });

    test('los textos son los del resumen del día', () {
      final strings = read('res/values/remi_widget_strings.xml');
      expect(strings, contains('>${NotificationTexts.summaryUnknown}<'));
      expect(strings, contains('>${NotificationTexts.summaryEmpty}<'));
      expect(strings, contains(r'>%1$d para hoy<'));
      expect(strings, contains(r'>%1$d vencido<'));
      expect(strings, contains(r'>%1$d vencidos<'));
    });
  });
}
