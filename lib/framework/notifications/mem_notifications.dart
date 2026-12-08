import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';

import 'notification/type.dart';
import 'notification_ids.dart';
import 'schedule.dart';

const memIdKey = 'memId';

class MemNotifications {
  static Schedule periodicScheduleOf(
    Mem mem,
    TimeOfDay startOfDay,
    Iterable<MemNotification> memNotifications,
    DateTime now, {
    Target? target,
    Iterable<Rate> rates = const [],
    int periodCount = 0,
  }) =>
      v(
        () {
          final span = NotifyDaySpan.of(memNotifications, rates: rates);
          final hasRepeat = memNotifications
                  .where(
                    (e) =>
                        e.isEnabled() &&
                        (e.isRepeated() ||
                            e.isRepeatByNDay() ||
                            e.isRepeatByDayOfWeek()),
                  )
                  .isNotEmpty ||
              span.stepsPastSkip;
          return Schedule.of(
            mem.id,
            hasRepeat
                ? nextRepeatNotifyAt(
                    mem,
                    memNotifications,
                    startOfDay,
                    now,
                    target: target,
                    rates: rates,
                    periodCount: periodCount,
                  )
                : null,
            NotificationType.repeat,
          );
        },
        {
          'mem': mem,
          'startOfDay': startOfDay,
          'memNotifications': memNotifications,
          'now': now,
          'target': target,
          'rates': rates,
          'periodCount': periodCount,
        },
      );

  static DateTime? nextRepeatNotifyAt(
    Mem mem,
    Iterable<MemNotification> memNotifications,
    TimeOfDay startOfDay,
    DateTime now, {
    Target? target,
    Iterable<Rate> rates = const [],
    int periodCount = 0,
  }) =>
      v(
        () {
          final latestAct = mem.latestAct;
          final scheduleAnchor = mem.resolvedScheduleAnchor;
          final span = NotifyDaySpan.of(memNotifications, rates: rates);
          if (latestAct?.isActive == true) return null;
          if (memNotifications.where((e) => !e.isAfterActStarted()).isEmpty &&
              !span.stepsPastSkip) {
            return null;
          }

          final repeatAt = memNotifications
              .singleWhereOrNull((e) => e.isRepeated() && e.isEnabled())
              ?.time;
          final timeOfDay = repeatAt == null
              ? startOfDay
              : TimeOfDay(hour: 0, minute: (repeatAt / 60).floor());

          DateTime atTime(DateTime base) => base.copyWith(
                hour: timeOfDay.hour,
                minute: timeOfDay.minute,
                second: 0,
                millisecond: 0,
                microsecond: 0,
              );

          final withoutBase = atTime(now);
          final withBase =
              scheduleAnchor == null || !scheduleAnchor.isScheduleAnchor
                  ? withoutBase
                  : atTime(scheduleAnchor.period?.end ?? now).add(
                      Duration(days: span.days),
                    );

          var notifyAt = MemDueAt.choose(
            withBase: withBase,
            withoutBase: withoutBase,
            startOfDay: startOfDay,
            target: target,
            rates: rates,
            periodCount: periodCount,
            latestAct: latestAct,
          );

          while (notifyAt != null && now.compareTo(notifyAt) > 0) {
            notifyAt = notifyAt.add(const Duration(days: 1));
          }

          final daysOfWeeks = memNotifications
              .where((e) => e.isRepeatByDayOfWeek() && e.isEnabled());

          while (daysOfWeeks.isNotEmpty &&
              !daysOfWeeks.map((e) => e.time).contains(notifyAt?.weekday)) {
            notifyAt = notifyAt?.add(const Duration(days: 1));
          }

          return notifyAt;
        },
        {
          'mem': mem,
          'memNotifications': memNotifications,
          'startOfDay': startOfDay,
          'now': now,
          'target': target,
          'rates': rates,
          'periodCount': periodCount,
        },
      );
}

class AllMemNotificationsId {
  static List<int> of(int memId) => [
        memStartNotificationId(memId),
        memEndNotificationId(memId),
        memRepeatedNotificationId(memId),
        activeActNotificationId(memId),
        pausedActNotificationId(memId),
        afterActStartedNotificationId(memId),
      ];
}
