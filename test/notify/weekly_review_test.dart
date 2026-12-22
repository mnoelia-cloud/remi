// "Revisión del domingo": fechas, ids, programación, apagado y toque.
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_ids.dart';
import 'package:remi/notify/notification_plan.dart';
import 'package:remi/notify/notification_platform.dart';
import 'package:remi/notify/notification_service.dart';
import 'package:remi/notify/notification_texts.dart';
import 'package:remi/notify/ports.dart';
import 'package:remi/notify/weekly_review.dart';
import 'package:timezone/timezone.dart' as tz;

import 'fakes.dart';

void main() {
  setUpAll(initTimeZones);

  group('fechas e ids', () {
    test('los próximos domingos a las 19:00', () {
      final list = upcomingReviews(DateTime(2026, 12, 22, 10)); // martes
      expect(list, hasLength(kReviewWeeks));
      expect(list.first, DateTime(2026, 12, 27, 19));
      expect(list[1], DateTime(2027, 1, 3, 19));
      expect(list, everyElement(predicate<DateTime>(
          (d) => d.weekday == DateTime.sunday && d.hour == 19 && d.minute == 0)));
    });

    test('el domingo entra hasta justo antes de las 19:00', () {
      expect(upcomingReviews(DateTime(2026, 12, 27, 18, 59)).first, DateTime(2026, 12, 27, 19));
      expect(upcomingReviews(DateTime(2026, 12, 27, 18, 59, 58)).first, DateTime(2027, 1, 3, 19));
      expect(upcomingReviews(DateTime(2026, 12, 27, 19)).first, DateTime(2027, 1, 3, 19));
    });

    test('ids propios, distintos y fuera de los de recordatorios', () {
      final ids = [for (final d in upcomingReviews(DateTime(2026, 12, 22))) reviewId(d)];
      expect(ids.toSet(), hasLength(kReviewWeeks));
      for (final id in ids) {
        expect(isReviewId(id), isTrue);
        expect(NotificationIds.isManaged(id), isFalse);
        expect(id, greaterThan(NotificationIds.trayHint));
      }
      expect(reviewId(DateTime(2026, 12, 27, 19)), reviewId(DateTime(2026, 12, 27)));
    });
  });

  group('servicio', () {
    late TestClock clock;
    late FakeNotificationPlatform platform;
    late MemoryKeyValueStore store;

    NotificationService service() => NotificationService(
          platform: platform,
          store: store,
          clock: clock.call,
          listenToBackground: false,
          scheduleWeeklyReview: true,
        );

    setUp(() {
      clock = TestClock(DateTime(2026, 12, 22, 12));
      platform = FakeNotificationPlatform(clock: clock.call);
      store = MemoryKeyValueStore();
    });

    Iterable<Notice> reviews() =>
        platform.scheduled.values.where((n) => n.style == NoticeStyle.review);

    test('se programa al iniciar, aunque Remi quede bloqueado', () async {
      await service().init();
      expect(reviews(), hasLength(kReviewWeeks));
      final first = reviews().first;
      expect(first.title, 'Revisión del domingo');
      expect(first.body, NotificationTexts.reviewBody);
      expect(first.payload, NotificationPayloads.review);
      expect(first.hasReminderButtons, isFalse);
      expect(first.at!.hour, 19);
      final details = FlutterNotificationPlatform.detailsFor(first);
      expect(details.android!.actions, isEmpty);
      expect(details.windows!.actions, isEmpty);
    });

    test('reschedule, refresh y reabrir no la borran ni la duplican', () async {
      final s = service();
      await s.init();
      final ids = platform.scheduled.keys.toSet();
      await s.reschedule([reminder('t', due: DateTime(2026, 12, 23, 9))]);
      await s.reschedule([]);
      await s.refresh();
      await service().init();
      expect(platform.scheduled.keys.toSet(), ids);
      expect(platform.duplicateSchedules, 0);
      expect(platform.cancelled.where(isReviewId), isEmpty);
    });

    test('con el tiempo se completan los domingos, sin cancelar el que ya sonó', () async {
      final s = service();
      await s.init();
      final shown = reviewId(DateTime(2026, 12, 27));
      platform.scheduled.remove(shown); // Ya sonó.
      clock.now = DateTime(2026, 12, 28, 9);
      await s.refresh();
      expect(reviews(), hasLength(kReviewWeeks));
      expect(platform.cancelled, isNot(contains(shown)));
    });

    test('si el sistema perdió los avisos, se vuelven a programar', () async {
      final s = service();
      await s.init();
      platform.scheduled.clear();
      await s.refresh();
      expect(reviews(), hasLength(kReviewWeeks));
    });

    test('apagar la cancela y queda apagada; encender la repone', () async {
      final s = service();
      await s.init();
      expect(await s.weeklyReview, isTrue);
      await s.setWeeklyReview(false);
      expect(await s.weeklyReview, isFalse);
      expect(reviews(), isEmpty);
      final other = service();
      await other.init();
      await other.reschedule([]);
      expect(reviews(), isEmpty);
      await other.setWeeklyReview(true);
      expect(reviews(), hasLength(kReviewWeeks));
      expect(platform.duplicateSchedules, 0);
    });

    test('cambiar de zona horaria las mueve sin duplicar', () async {
      final s = service();
      await s.init();
      platform.location = tz.getLocation('Europe/Madrid');
      await s.refresh();
      expect(reviews(), hasLength(kReviewWeeks));
      expect(reviews().map((n) => n.at!.location.name).toSet(), {'Europe/Madrid'});
      expect(reviews().map((n) => n.at!.hour).toSet(), {19});
      expect(platform.duplicateSchedules, 0);
    });

    test('cancelAll también las cancela', () async {
      final s = service();
      await s.init();
      await s.cancelAll();
      expect(reviews(), isEmpty);
    });

    test('tocarla entrega "revision", también si estaba bloqueado', () async {
      platform.launch = parseNotificationResponse(payload: NotificationPayloads.review);
      final s = service();
      await s.init();
      await settle();
      final got = <NotificationAction>[];
      s.onAction.listen(got.add);
      await settle();
      expect(got.map((a) => a.kind), [NotificationActionKind.revision]);
      expect(got.single.needsAcknowledge, isFalse);
      // Windows entrega el payload como actionId.
      expect(
        parseNotificationResponse(actionId: NotificationPayloads.review),
        const ParsedResponse(ResponseKind.revision),
      );
    });
  });
}
