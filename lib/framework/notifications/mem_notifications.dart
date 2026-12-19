import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/targets/rate.dart';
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
    Iterable<Rate> rates = const [],
    Iterable<Act> acts = const [],
    Routine? routine,
  }) =>
      v(
        () {
          return Schedule.of(
            mem.id,
            nextRepeatNotifyAt(
              mem,
              memNotifications,
              startOfDay,
              now,
              rates: rates,
              acts: acts,
              routine: routine,
            ),
            NotificationType.repeat,
          );
        },
        {
          'mem': mem,
          'startOfDay': startOfDay,
          'memNotifications': memNotifications,
          'now': now,
          'rates': rates,
          'acts': acts,
          'routine': routine,
        },
      );

  static DateTime? nextRepeatNotifyAt(
    Mem mem,
    Iterable<MemNotification> memNotifications,
    TimeOfDay startOfDay,
    DateTime now, {
    Iterable<Rate> rates = const [],
    Iterable<Act> acts = const [],
    Routine? routine,
  }) =>
      v(
        () {
          // 実行中は通知を消す。一覧の dueAt は期間のまま残す
          if (mem.latestAct?.isActive == true) return null;

          final startOfToday = DateTimeExt.startOfToday(startOfDay, now);
          DateTime? dueAt(DateTime at) => mem
              .dueAt(
                startOfToday,
                rates: rates,
                acts: acts,
                routine: routine,
                now: at,
              )
              ?.at;

          final due = dueAt(startOfToday);
          if (due == null) return null;
          if (!due.isBefore(now)) return due;
          return dueAt(now);
        },
        {
          'mem': mem,
          'memNotifications': memNotifications,
          'startOfDay': startOfDay,
          'now': now,
          'rates': rates,
          'acts': acts,
          'routine': routine,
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
