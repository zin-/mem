import '../../../entity_factories.dart';
import 'helpers.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart'
    hide Act, Mem, Rate, Reminder, Target;
import 'package:mem/features/acts/act.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mem_items/mem_item.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/list/filter_value.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/framework/lazy.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/singleton.dart';

void main() {
  group('compareMemListEntries', () {
    final startOfToday = DateTime(2024, 10, 12, 9, 0);

    MemEntity finishedMem({
      required int id,
      DateTime? doneAt,
      DateTime? archivedAt,
    }) =>
        savedMem(
          id: id,
          name: 'Mem $id',
          createdAt: DateTime(2024, 6, 1),
          updatedAt: DateTime(2024, 6, 1),
          doneAt: doneAt,
          archivedAt: archivedAt,
        );

    test('sorts two ActiveAct mems by start descending', () {
      final earlier = savedMem(
        id: 1,
        name: 'Earlier',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
        latestAct: ActiveAct(1, DateAndTime(2024, 6, 1, 8, 0)),
      );
      final later = savedMem(
        id: 2,
        name: 'Later',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
        latestAct: ActiveAct(2, DateAndTime(2024, 6, 1, 10, 0)),
      );

      expect(
        compareMemListEntries(
          later,
          earlier,
        ),
        lessThan(0),
      );
    });

    test('sorts archived mem after non-archived', () {
      final archived = finishedMem(id: 1, archivedAt: DateTime(2024, 6, 1));
      final normal = finishedMem(id: 2);

      expect(
        compareMemListEntries(
          archived,
          normal,
        ),
        greaterThan(0),
      );
      expect(
        compareMemListEntries(
          normal,
          archived,
        ),
        lessThan(0),
      );
    });

    test('sorts done mem after not-done', () {
      final done = finishedMem(id: 1, doneAt: DateTime(2024, 6, 1));
      final notDone = finishedMem(id: 2);

      expect(
        compareMemListEntries(
          done,
          notDone,
        ),
        greaterThan(0),
      );
      expect(
        compareMemListEntries(
          notDone,
          done,
        ),
        lessThan(0),
      );
    });

    test('sorts mem with dueAt before mem without dueAt', () {
      final notifications = [
        savedRepeatAtHourNotification(id: 1, memId: 2, hour: 10),
      ];
      // 件。回数目標が無いので、通知の時刻が期限になる
      const noPeriodCount = 0;
      final withNotify = withSavedNotifications(
        finishedMem(id: 2),
        notifications,
      ).withDueAt(startOfToday, periodCount: noPeriodCount);
      final withoutNotify = finishedMem(id: 1);

      expect(
        compareMemListEntries(
          withNotify,
          withoutNotify,
        ),
        lessThan(0),
      );
      expect(
        compareMemListEntries(
          withoutNotify,
          withNotify,
        ),
        greaterThan(0),
      );
    });

    test('ignores an afterActStarted reminder and falls back to id', () {
      // 分。経過が無い Reminder は作れない。並びは有無を見ない
      const elapsedMinutes = 15;
      final withReminder = finishedMem(id: 2).updatedWith(
        reminders: () => [
          Reminder.of(
            kind: ReminderKind.afterActStarted,
            elapsed: const Duration(minutes: elapsedMinutes),
          )!,
        ],
      );
      final withoutReminder = finishedMem(id: 1);

      expect(
        compareMemListEntries(
          withReminder,
          withoutReminder,
        ),
        greaterThan(0),
      );
      expect(
        compareMemListEntries(
          withoutReminder,
          withReminder,
        ),
        lessThan(0),
      );
    });

    test('orders by the held due time', () {
      // 時。一日の開始 9 時より前なので、再計算すると翌日 8 時になる
      const beforeStartOfDay = 8;
      // 時。再計算すると当日 10 時になり、載っている翌日より前に出る
      const afterStartOfDay = 10;
      final earlier = finishedMem(id: 2).updatedWith(
        repeatedNotifications: () => [
          repeatAtHourNotificationEntity(
            id: 1,
            memId: 2,
            hour: beforeStartOfDay,
          ),
        ],
        dueAt: () => Lazy.of(
          MemDueAt.from(DateTime(2024, 10, 12, beforeStartOfDay)),
        ),
      );
      final later = finishedMem(id: 1).updatedWith(
        repeatedNotifications: () => [
          repeatAtHourNotificationEntity(
            id: 2,
            memId: 1,
            hour: afterStartOfDay,
          ),
        ],
        dueAt: () => Lazy.of(
          MemDueAt.from(DateTime(2024, 10, 13, afterStartOfDay)),
        ),
      );

      expect(
        compareMemListEntries(
          earlier,
          later,
        ),
        lessThan(0),
      );
    });

    test('falls back to id when sort criteria are equal', () {
      final memA = finishedMem(id: 1);
      final memB = finishedMem(id: 2);

      expect(
        compareMemListEntries(
          memA,
          memB,
        ),
        lessThan(0),
      );
    });
  });

  group('archive and done filters', () {
    test('return to defaults when the list is left', () async {
      final active = savedMem(
        id: 1,
        name: 'active',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
      );
      final archived = savedMem(
        id: 2,
        name: 'archived',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
        archivedAt: DateTime(2024, 6, 2),
      );
      final done = savedMem(
        id: 3,
        name: 'done',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
        doneAt: DateTime(2024, 6, 3),
      );
      final container = memListTestContainer([active, archived, done]);
      addTearDown(container.dispose);

      final subscription = container.listen(memListProvider, (_, __) {});
      container.read(memListFilterStateProvider.notifier).updatedBy(
            const MemListFilterValue(
              showNotArchived: false,
              showArchived: true,
            ),
          );

      expect(sortedMemIds(container), [archived.id]);

      container.read(memListFilterStateProvider.notifier).updatedBy(
            const MemListFilterValue(
              showNotDone: false,
              showDone: true,
            ),
          );

      expect(sortedMemIds(container), [done.id]);

      subscription.close();
      await container.pump();

      expect(
        container.read(memListFilterStateProvider),
        const MemListFilterValue(),
      );
      expect(sortedMemIds(container), [active.id]);
    });
  });

  group('search text', () {
    test('keeps every mem when empty and keeps name matches otherwise', () {
      final alpha = savedMem(
        id: 1,
        name: 'Alpha',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
      );
      final beta = savedMem(
        id: 2,
        name: 'Beta',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
      );
      final container = memListTestContainer([alpha, beta]);
      addTearDown(container.dispose);
      final subscription = container.listen(memListProvider, (_, __) {});
      addTearDown(subscription.close);

      expect(sortedMemIds(container), [alpha.id, beta.id]);

      container.read(searchTextProvider.notifier).updatedBy('');
      expect(sortedMemIds(container), [alpha.id, beta.id]);

      container.read(searchTextProvider.notifier).updatedBy('Alp');
      expect(sortedMemIds(container), [alpha.id]);
    });

    test(
        'shows matching done and archived mems and hides them when search is empty or closed',
        () {
      final active = savedMem(
        id: 1,
        name: 'Alpha',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
      );
      final done = savedMem(
        id: 2,
        name: 'Alpha done',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
        doneAt: DateTime(2024, 6, 3),
      );
      final archived = savedMem(
        id: 3,
        name: 'Alpha archived',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
        archivedAt: DateTime(2024, 6, 2),
      );
      final other = savedMem(
        id: 4,
        name: 'Beta',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
      );
      final container = memListTestContainer([archived, done, active, other]);
      addTearDown(container.dispose);
      final subscription = container.listen(memListProvider, (_, __) {});
      addTearDown(subscription.close);

      expect(sortedMemIds(container), [active.id, other.id]);

      container.read(searchTextProvider.notifier).updatedBy('');
      expect(sortedMemIds(container), [active.id, other.id]);

      container.read(searchTextProvider.notifier).updatedBy('Alp');
      expect(sortedMemIds(container), [active.id, done.id, archived.id]);

      container.read(searchTextProvider.notifier).updatedBy(null);
      expect(sortedMemIds(container), [active.id, other.id]);
    });

    test('keeps a mem when only its memo matches', () {
      final createdAt = DateTime(2024, 6, 1);
      final memoOnly = savedMem(
        id: 1,
        name: 'Beta',
        createdAt: createdAt,
        updatedAt: createdAt,
      ).updatedWith(
        items: () => [
          MemItemEntity(
            1,
            MemItemType.memo,
            'Alpha note',
            1,
            createdAt,
            createdAt,
            null,
          ),
        ],
      );
      final neither = savedMem(
        id: 2,
        name: 'Gamma',
        createdAt: createdAt,
        updatedAt: createdAt,
      ).updatedWith(
        items: () => [
          MemItemEntity(
            2,
            MemItemType.memo,
            'unrelated',
            2,
            createdAt,
            createdAt,
            null,
          ),
        ],
      );
      final container = memListTestContainer([neither, memoOnly]);
      addTearDown(container.dispose);
      final subscription = container.listen(memListProvider, (_, __) {});
      addTearDown(subscription.close);

      expect(sortedMemIds(container), [memoOnly.id, neither.id]);

      container.read(searchTextProvider.notifier).updatedBy('Alp');
      expect(sortedMemIds(container), [memoOnly.id]);
    });
  });

  group('listPeriodCountByMemIdProvider', () {
    test('counts a week rate and omits a mem that has no count period',
        () async {
      final db = AppDatabase.memory();
      await Migrator(db).createAll();
      DriftDatabaseAccessor.reset();
      Singleton.override<DriftDatabaseAccessor>(
        DriftDatabaseAccessor.withDatabase(db),
      );
      addTearDown(() async {
        await db.close();
        DriftDatabaseAccessor.reset();
      });

      final createdAt = DateTime(2024, 6, 1);
      // 回。週の目標値
      const threeTimes = 3;
      final weekly = savedMem(
        id: 1,
        name: 'weekly',
        createdAt: createdAt,
        updatedAt: createdAt,
      ).updatedWith(
        rates: () => [
          Rate(
            type: TargetType.equalTo,
            periodUnitCount: 1,
            unit: TargetUnit.count,
            amount: threeTimes,
            periodUnit: PeriodUnit.week,
          ),
        ],
      );
      final plain = savedMem(
        id: 2,
        name: 'plain',
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final container = memListTestContainer([weekly, plain]);
      addTearDown(container.dispose);

      expect(
        await container.read(listPeriodCountByMemIdProvider.future),
        {weekly.id: 0},
      );
    });
  });

  group('memListProvider', () {
    test('sorts PausedAct mems by pausedAt descending', () {
      final olderPaused = savedMem(
        id: 1,
        name: 'Older pause',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
        latestAct: PausedAct(1, DateTime(2024, 6, 1, 10, 0)),
      );
      final newerPaused = savedMem(
        id: 2,
        name: 'Newer pause',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
        latestAct: PausedAct(2, DateTime(2024, 6, 1, 12, 0)),
      );

      final container = memListTestContainer([olderPaused, newerPaused]);
      addTearDown(container.dispose);

      expect(sortedMemIds(container), [2, 1]);
    });

    test('keeps ActiveAct mem above PausedAct mem', () {
      final active = savedMem(
        id: 1,
        name: 'Active',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
        latestAct: ActiveAct(1, DateAndTime(2024, 6, 1, 8, 0)),
      );
      final paused = savedMem(
        id: 2,
        name: 'Paused',
        createdAt: DateTime(2024, 6, 1),
        updatedAt: DateTime(2024, 6, 1),
        latestAct: PausedAct(2, DateTime(2024, 6, 1, 12, 0)),
      );

      final container = memListTestContainer([paused, active]);
      addTearDown(container.dispose);

      expect(sortedMemIds(container), [1, 2]);
    });
  });

  group('memList section date', () {
    final startOfToday = DateTime(2024, 10, 12, 9, 0);
    final skipDay = DateAndTime(2024, 10, 12, 12, 0);

    Act skippedOnToday(int memId) => Act.by(
          memId,
          startWhen: skipDay,
          endWhen: skipDay,
          completionKind: ActKind.skipped,
        );

    MemEntity memWithSkipped({
      required int id,
      Act? scheduleAnchorAct,
    }) =>
        savedMem(
          id: id,
          name: 'Skipped today',
          createdAt: DateTime(2024, 10, 1),
          updatedAt: DateTime(2024, 10, 12),
          latestAct: skippedOnToday(id),
        ).updatedWith(
          scheduleAnchorAct: () => scheduleAnchorAct,
        );

    test(
        'skipped on today with weekly anchor is not grouped under skip day section',
        () {
      final anchor = Act.by(
        1,
        startWhen: DateAndTime(2024, 10, 5, 12, 0),
        endWhen: DateAndTime(2024, 10, 5, 12, 0),
        completionKind: ActKind.finished,
      );
      final notifications = [
        MemNotification.by(
          0,
          MemNotificationType.repeatByNDay,
          7,
          'repeat by 7 day',
        ),
      ];

      final sectionDate = memWithSkipped(id: 1, scheduleAnchorAct: anchor)
          .toDomain()
          .memListSectionDate(startOfToday, notifications);

      expect(sectionDate, isNot(DateAndTime(2024, 10, 12)));
      expect(sectionDate, DateAndTime(2024, 10, 19));
    });

    test('section date uses the held due time', () {
      // 時。通知は 15 時。載っている 8 時は一日の開始より前なので、見出しは前日
      const heldHour = 8;
      const notificationHour = 15;
      final mem = savedMem(
        id: 1,
        name: 'Held morning',
        createdAt: DateTime(2024, 10, 1),
        updatedAt: DateTime(2024, 10, 1),
      ).updatedWith(
        repeatedNotifications: () => [
          repeatAtHourNotificationEntity(
            id: 1,
            memId: 1,
            hour: notificationHour,
          ),
        ],
        dueAt: () => Lazy.of(
          MemDueAt.from(DateTime(2024, 10, 12, heldHour)),
        ),
      );

      expect(
        mem.memListSectionDate(startOfToday),
        DateAndTime(2024, 10, 11),
      );
    });

    test('skip alone on today is not grouped under skip day section', () {
      final notifications = [
        MemNotification.by(
          0,
          MemNotificationType.repeatByNDay,
          2,
          'repeat by 2 day',
        ),
      ];

      final sectionDate = memWithSkipped(id: 1)
          .toDomain()
          .memListSectionDate(startOfToday, notifications);

      expect(sectionDate, isNot(DateAndTime(2024, 10, 12)));
      expect(sectionDate, DateAndTime(2024, 10, 14));
    });
  });

  group('startOfToday', () {
    const startOfDay = TimeOfDay(hour: 9, minute: 0);
    final now = DateTime(2024, 10, 12, 3, 0);

    test('before start of day returns previous calendar day at startOfDay', () {
      expect(
        DateTimeExt.startOfToday(startOfDay, now),
        DateTime(2024, 10, 11, 9, 0),
      );
    });

    test('after start of day returns same calendar day at startOfDay', () {
      expect(
        DateTimeExt.startOfToday(
          startOfDay,
          DateTime(2024, 10, 12, 15, 0),
        ),
        DateTime(2024, 10, 12, 9, 0),
      );
    });

    test('repeat at 8:00 section date uses same startOfToday as sort', () {
      final sortStartOfToday = DateTimeExt.startOfToday(startOfDay, now);
      final mem = Mem(1, 'Daily repeat', null, null);
      final notifications = [repeatAtHourMemNotification(1, 8)];

      expect(
        mem.memListSectionDate(sortStartOfToday, notifications),
        DateAndTime(2024, 10, 11),
      );
    });

    test('memListProvider dueAt order uses same startOfToday as section date',
        () {
      final sortStartOfToday = DateTimeExt.startOfToday(startOfDay, now);
      final mem = savedMem(
        id: 1,
        name: 'Daily repeat',
        createdAt: DateTime(2024, 10, 1),
        updatedAt: DateTime(2024, 10, 1),
      );
      final notification = savedRepeatAtHourNotification(
        id: 1,
        memId: 1,
        hour: 8,
      );

      final container =
          memListTestContainer([mem], notifications: [notification]);
      addTearDown(container.dispose);

      final sortedMem = container.read(memListProvider).single.toDomain();
      final notificationsForMem = [notification.value];

      expect(
        sortedMem.memListSectionDate(sortStartOfToday, notificationsForMem),
        DateAndTime(2024, 10, 11),
      );
      expect(
        sortedMem.dueAt(sortStartOfToday, notificationsForMem)?.at,
        DateTime(2024, 10, 12, 8, 0),
      );
    });
  });

  group('mem list section by count', () {
    final startOfToday = DateTime(2024, 10, 12);
    const dailyTargetValue = 3;
    const belowDailyTarget = 2;
    const weeklyTargetValue = 2;
    const belowWeeklyTarget = 1;
    const notifyHour = 10;
    const earlyNotifyHour = 8;
    const laterNotifyHour = 15;
    const middayHour = 12;
    const eveningHour = 22;
    const hoursUntilToday = 3;
    const intervalHours = 4;
    const hourSeconds = Duration.secondsPerHour;

    Target countTarget({
      required int memId,
      required int value,
      required Period period,
      int? secondsAfterLastAct,
    }) =>
        Target(
          memId: memId,
          targetType: TargetType.equalTo,
          targetUnit: TargetUnit.count,
          value: value,
          period: period,
          secondsAfterLastAct: secondsAfterLastAct,
        );

    Act finishedAt(int memId, DateTime end) {
      final ended = DateAndTime.from(end, timeOfDay: end);
      return Act.by(
        memId,
        startWhen: ended.subtract(const Duration(minutes: 30)),
        endWhen: ended,
      );
    }

    Mem memEnded(int id, DateTime end) => Mem(
          id,
          'Mem $id',
          null,
          null,
          latestAct: finishedAt(id, end),
        );

    List<MemNotification> repeatAt(int memId, int hour) => [
          MemNotification.by(
            memId,
            MemNotificationType.repeat,
            hour * hourSeconds,
            'repeat at $hour:00',
          ),
        ];

    List<MemNotification> repeatOnWednesday(int memId, int hour) => [
          ...repeatAt(memId, hour),
          MemNotification.by(
            memId,
            MemNotificationType.repeatByDayOfWeek,
            DateTime.wednesday,
            'wednesday',
          ),
        ];

    MemEntity entity({
      required int id,
      required DateTime end,
      required Target target,
    }) =>
        savedMem(
          id: id,
          name: 'Mem $id',
          createdAt: DateTime(2024, 10, 1),
          updatedAt: DateTime(2024, 10, 1),
          latestAct: finishedAt(id, end),
          target: target,
        );

    test('groups a daily count below the target on today', () {
      final section = memEnded(1, DateTime(2024, 10, 12, 9)).memListSectionDate(
        startOfToday,
        repeatAt(1, notifyHour),
        target: countTarget(
          memId: 1,
          value: dailyTargetValue,
          period: Period.aDay,
          secondsAfterLastAct: hourSeconds,
        ),
        periodCount: belowDailyTarget,
      );

      expect(section, DateAndTime(2024, 10, 12));
    });

    test(
        'groups a daily count below the target on today when the interval alone is tomorrow',
        () {
      final section =
          memEnded(1, DateTime(2024, 10, 12, 22)).memListSectionDate(
        startOfToday,
        repeatAt(1, notifyHour),
        target: countTarget(
          memId: 1,
          value: dailyTargetValue,
          period: Period.aDay,
          secondsAfterLastAct: intervalHours * hourSeconds,
        ),
        periodCount: belowDailyTarget,
      );

      expect(section, DateAndTime(2024, 10, 12));
    });

    test('groups a reached daily count by dueAt after the last act', () {
      final section =
          memEnded(1, DateTime(2024, 10, 11, eveningHour)).memListSectionDate(
        startOfToday,
        repeatAt(1, notifyHour),
        target: countTarget(
          memId: 1,
          value: dailyTargetValue,
          period: Period.aDay,
          secondsAfterLastAct: hoursUntilToday * hourSeconds,
        ),
        periodCount: dailyTargetValue,
      );

      expect(section, DateAndTime(2024, 10, 12));
    });

    test('sorts a reached daily count with dueAt against a mem still on today',
        () {
      final notifications = [
        savedRepeatAtHourNotification(id: 1, memId: 2, hour: notifyHour),
        savedRepeatAtHourNotification(id: 2, memId: 1, hour: laterNotifyHour),
      ];
      // 件。回数目標が無いので、通知の時刻が期限になる
      const noPeriodCount = 0;
      final reached = withSavedNotifications(
        entity(
          id: 2,
          end: DateTime(2024, 10, 11, eveningHour),
          target: countTarget(
            memId: 2,
            value: dailyTargetValue,
            period: Period.aDay,
            secondsAfterLastAct: hoursUntilToday * hourSeconds,
          ),
        ),
        notifications,
      ).withDueAt(startOfToday, periodCount: dailyTargetValue);
      final stillToday = withSavedNotifications(
        savedMem(
          id: 1,
          name: 'Still today',
          createdAt: DateTime(2024, 10, 1),
          updatedAt: DateTime(2024, 10, 1),
        ),
        notifications,
      ).withDueAt(startOfToday, periodCount: noPeriodCount);

      expect(
        compareMemListEntries(
          reached,
          stillToday,
        ),
        lessThan(0),
      );
    });

    test('groups a weekly count below the target by dueAt', () {
      final onToday = memEnded(1, DateTime(2024, 10, 11, laterNotifyHour))
          .memListSectionDate(
        startOfToday,
        repeatAt(1, notifyHour),
        target: countTarget(
          memId: 1,
          value: weeklyTargetValue,
          period: Period.aWeek,
        ),
        periodCount: belowWeeklyTarget,
      );
      final onALaterNotification =
          memEnded(1, DateTime(2024, 10, 12, laterNotifyHour))
              .memListSectionDate(
        startOfToday,
        repeatOnWednesday(1, notifyHour),
        target: countTarget(
          memId: 1,
          value: weeklyTargetValue,
          period: Period.aWeek,
        ),
        periodCount: belowWeeklyTarget,
      );

      expect(onToday, DateAndTime(2024, 10, 12));
      expect(onALaterNotification, DateAndTime(2024, 10, 16));
    });

    test('moves a reached weekly count off today when dueAt is still today',
        () {
      const startOfDay = TimeOfDay(hour: 9, minute: 0);
      final start = DateTime(2024, 10, 12, startOfDay.hour, startOfDay.minute);
      final endedBeforeStartOfDay = DateTime(2024, 10, 12, earlyNotifyHour);
      final target = countTarget(
        memId: 1,
        value: weeklyTargetValue,
        period: Period.aWeek,
      );

      expect(
        memEnded(1, endedBeforeStartOfDay).memListSectionDate(
          start,
          repeatAt(1, earlyNotifyHour),
          target: target,
          periodCount: weeklyTargetValue,
        ),
        DateAndTime(2024, 10, 13),
      );
      expect(
        memEnded(1, DateTime(2024, 10, 11, laterNotifyHour)).memListSectionDate(
          startOfToday,
          repeatAt(1, notifyHour),
          target: target,
          periodCount: weeklyTargetValue,
        ),
        DateAndTime(2024, 10, 13),
      );
    });

    test('sorts a reached weekly count after a mem still on today', () {
      final notifications = [
        savedRepeatAtHourNotification(id: 1, memId: 1, hour: notifyHour),
        savedRepeatAtHourNotification(id: 2, memId: 2, hour: laterNotifyHour),
      ];
      // 件。回数目標が無いので、通知の時刻が期限になる
      const noPeriodCount = 0;
      final reached = withSavedNotifications(
        entity(
          id: 1,
          end: DateTime(2024, 10, 11, laterNotifyHour),
          target: countTarget(
            memId: 1,
            value: weeklyTargetValue,
            period: Period.aWeek,
          ),
        ),
        notifications,
      ).withDueAt(startOfToday, periodCount: weeklyTargetValue);
      final stillToday = withSavedNotifications(
        savedMem(
          id: 2,
          name: 'Still today',
          createdAt: DateTime(2024, 10, 1),
          updatedAt: DateTime(2024, 10, 1),
        ),
        notifications,
      ).withDueAt(startOfToday, periodCount: noPeriodCount);

      expect(
        compareMemListEntries(
          reached,
          stillToday,
        ),
        greaterThan(0),
      );
    });

    test(
        'moves a reached monthly or yearly count off today and keeps unmet on today',
        () {
      // 回。月次・年次の目標値
      const periodTargetValue = 3;
      // 回。目標値未満
      const belowPeriodTarget = 2;

      for (final unit in [PeriodUnit.month, PeriodUnit.year]) {
        final rate = Rate(
          type: TargetType.equalTo,
          periodUnitCount: 1,
          unit: TargetUnit.count,
          amount: periodTargetValue,
          periodUnit: unit,
        );

        expect(
          memEnded(1, DateTime(2024, 10, 11, laterNotifyHour))
              .memListSectionDate(
            startOfToday,
            repeatAt(1, notifyHour),
            rates: [rate],
            periodCount: periodTargetValue,
          ),
          DateAndTime(2024, 10, 13),
        );
        expect(
          memEnded(1, DateTime(2024, 10, 11, laterNotifyHour))
              .memListSectionDate(
            startOfToday,
            repeatAt(1, notifyHour),
            rates: [rate],
            periodCount: belowPeriodTarget,
          ),
          DateAndTime(2024, 10, 12),
        );
      }
    });

    test('moves a reached multi-day rate off today and keeps unmet on today',
        () {
      // 日。2日に3回の複数日目標
      const twoDays = 2;
      // 回。2日に3回の目標値
      const threeTimes = 3;
      // 回。目標値未満
      const twoTimes = 2;
      final threePerTwoDays = Rate(
        type: TargetType.equalTo,
        periodUnitCount: twoDays,
        unit: TargetUnit.count,
        amount: threeTimes,
        periodUnit: PeriodUnit.day,
      );

      expect(
        memEnded(1, DateTime(2024, 10, 11, laterNotifyHour)).memListSectionDate(
          startOfToday,
          repeatAt(1, notifyHour),
          rates: [threePerTwoDays],
          periodCount: threeTimes,
        ),
        DateAndTime(2024, 10, 13),
      );
      expect(
        memEnded(1, DateTime(2024, 10, 11, laterNotifyHour)).memListSectionDate(
          startOfToday,
          repeatAt(1, notifyHour),
          rates: [threePerTwoDays],
          periodCount: twoTimes,
        ),
        DateAndTime(2024, 10, 12),
      );
    });

    test('sorts a reached weekly count by the notification time on that day',
        () {
      const startOfDay = TimeOfDay(hour: 9, minute: 0);
      final start = DateTime(2024, 10, 12, startOfDay.hour, startOfDay.minute);
      final end = DateTime(2024, 10, 12, earlyNotifyHour);
      Target weekly(int memId) => countTarget(
            memId: memId,
            value: weeklyTargetValue,
            period: Period.aWeek,
          );
      final notifications = [
        savedRepeatAtHourNotification(id: 1, memId: 2, hour: notifyHour),
        savedRepeatAtHourNotification(id: 2, memId: 1, hour: laterNotifyHour),
      ];
      final early = withSavedNotifications(
        entity(id: 2, end: end, target: weekly(2)),
        notifications,
      ).withDueAt(start, periodCount: weeklyTargetValue);
      final later = withSavedNotifications(
        entity(id: 1, end: end, target: weekly(1)),
        notifications,
      ).withDueAt(start, periodCount: weeklyTargetValue);

      expect(
        compareMemListEntries(
          early,
          later,
        ),
        lessThan(0),
      );
    });

    test(
        'groups a weekly count on the usual notification day after a week from the last act',
        () {
      final section = memEnded(1, DateTime(2024, 10, 4, laterNotifyHour))
          .memListSectionDate(
        startOfToday,
        repeatOnWednesday(1, notifyHour),
        target: countTarget(
          memId: 1,
          value: weeklyTargetValue,
          period: Period.aWeek,
        ),
        periodCount: weeklyTargetValue,
      );

      expect(section, DateAndTime(2024, 10, 16));
    });

    test('keeps dueAt order when the interval alone places the mem', () {
      Target daily(int memId) => countTarget(
            memId: memId,
            value: dailyTargetValue,
            period: Period.aDay,
            secondsAfterLastAct: 2 * hourSeconds,
          );
      final notifications = [
        savedRepeatAtHourNotification(id: 1, memId: 1, hour: laterNotifyHour),
        savedRepeatAtHourNotification(id: 2, memId: 2, hour: laterNotifyHour),
      ];
      final earlier = withSavedNotifications(
        entity(
          id: 1,
          end: DateTime(2024, 10, 12, earlyNotifyHour),
          target: daily(1),
        ),
        notifications,
      );
      final later = withSavedNotifications(
        entity(
          id: 2,
          end: DateTime(2024, 10, 12, middayHour),
          target: daily(2),
        ),
        notifications,
      );
      final earlierHeld =
          earlier.withDueAt(startOfToday, periodCount: belowDailyTarget);
      final laterHeld =
          later.withDueAt(startOfToday, periodCount: belowDailyTarget);

      final listed = compareMemListEntries(
        earlierHeld,
        laterHeld,
      );
      final byDueAt = earlier
          .toDomain()
          .dueAt(
            startOfToday,
            notifications
                .where((e) => e.value.memId == earlier.id)
                .map((e) => e.value),
            target: earlier.target,
            periodCount: belowDailyTarget,
          )!
          .at
          .compareTo(
            later
                .toDomain()
                .dueAt(
                  startOfToday,
                  notifications
                      .where((e) => e.value.memId == later.id)
                      .map((e) => e.value),
                  target: later.target,
                  periodCount: belowDailyTarget,
                )!
                .at,
          );

      expect(listed, byDueAt);
      expect(listed, lessThan(0));
    });
  });
}
