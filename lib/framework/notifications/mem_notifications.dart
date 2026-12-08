import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';

import 'notification_client.dart';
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
          final id = memRepeatedNotificationId(mem.id!);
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
          final nextAt = hasRepeat
              ? nextRepeatNotifyAt(
                  mem,
                  memNotifications,
                  startOfDay,
                  now,
                  target: target,
                  rates: rates,
                  periodCount: periodCount,
                )
              : null;
          if (nextAt == null) return CancelSchedule(id);
          return PeriodicSchedule(
            id,
            nextAt,
            const Duration(days: 1),
            {
              memIdKey: mem.id,
              notificationTypeKey: NotificationType.repeat.name,
            },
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
        () => MemDueAt.repeat(
          mem: mem,
          memNotifications: memNotifications,
          startOfDay: startOfDay,
          now: now,
          target: target,
          rates: rates,
          periodCount: periodCount,
        )?.at,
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
