import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';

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
          // 実行中は通知を消す。一覧の dueAt は期間のまま残す
          if (mem.latestAct?.isActive == true) return null;

          final startOfToday = DateTimeExt.startOfToday(startOfDay, now);
          final chosen = MemDueAt.of(
            mem: mem,
            startOfToday: startOfToday,
            memNotifications: memNotifications,
            target: target,
            rates: rates,
          ).chosen(periodCount: periodCount);
          if (chosen == null) return null;

          var notifyAt = chosen;
          while (notifyAt.isBefore(now)) {
            notifyAt = notifyAt.add(const Duration(days: 1));
          }

          final repeatByDayOfWeekList = memNotifications
              .where((e) => e.isEnabled() && e.isRepeatByDayOfWeek())
              .map((e) => e.time)
              .sorted((a, b) => a!.compareTo(b!));
          if (repeatByDayOfWeekList.isNotEmpty) {
            while (!repeatByDayOfWeekList.contains(notifyAt.weekday)) {
              notifyAt = notifyAt.add(const Duration(days: 1));
            }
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
