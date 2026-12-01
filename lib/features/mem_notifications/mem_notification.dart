import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/targets/notify_rate.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/framework/date_and_time/time_of_day.dart';
import 'package:mem/features/logger/log_service.dart';

const _repeatedMessage = "Repeat";
const _repeatByDayOfWeekMessage = "Repeat by day of week";
const _afterActStartedMessage = "Finish?";

enum MemNotificationType {
  repeat,
  repeatByNDay,
  repeatByDayOfWeek,
  afterActStarted;

  factory MemNotificationType.fromName(String name) =>
      MemNotificationType.values.singleWhere(
        (element) => element.name == name,
        orElse: () => throw Exception('Unexpected name: "$name".'),
      );
}

class MemNotification {
  // 未保存のMemに紐づくMemNotificationはmemIdをintで持つことができないため暫定的にnullableにしている
  final int? memId;
  final MemNotificationType type;

  // repeat: seconds(at day, hours * 60 * 60 + minutes * 60)
  final int? time;
  final String message;

  MemNotification(this.memId, this.type, this.time, this.message);

  static MemNotification by(
    int? memId,
    MemNotificationType type,
    int? time,
    String? message,
  ) =>
      v(
        () {
          switch (type) {
            case MemNotificationType.repeat:
              return RepeatMemNotification(memId, time, message);
            case MemNotificationType.repeatByNDay:
              return RepeatByNDayMemNotification(memId, time, message);
            case MemNotificationType.repeatByDayOfWeek:
              return MemNotification(
                  memId, type, time, message ?? _repeatByDayOfWeekMessage);
            case MemNotificationType.afterActStarted:
              return MemNotification(
                  memId, type, time, message ?? _afterActStartedMessage);
          }
        },
        {
          'memId': memId,
          'type': type,
          'time': time,
          'message': message,
        },
      );

  bool isEnabled() => time != null;

  bool isRepeated() => type == MemNotificationType.repeat;

  bool isRepeatByNDay() => type == MemNotificationType.repeatByNDay;

  bool isRepeatByDayOfWeek() => type == MemNotificationType.repeatByDayOfWeek;

  bool isAfterActStarted() => type == MemNotificationType.afterActStarted;

  static DateTime? nextNotifyAt(
    Iterable<MemNotification> memNotifications,
    DateTime startOfToday,
    Act? scheduleAnchor, {
    Iterable<Rate> rates = const [],
  }) =>
      v(
        () {
          final enabled = memNotifications
              .where((notification) => notification.isEnabled());
          // 移した Rate の N を、今の repeatByNDay.time として使う
          final span = NotifyDaySpan.of(enabled, rates: rates);
          if (enabled.isEmpty && !span.stepsPastSkip) {
            return null;
          } else {
            var notifyAt = startOfToday;

            // repeat
            final repeat = enabled.singleWhereOrNull(
              (e) => e.isRepeated(),
            );
            if (repeat != null) {
              final timeOfDay = (repeat as RepeatMemNotification).timeOfDay;
              notifyAt = DateTime(
                notifyAt.year,
                notifyAt.month,
                notifyAt.day,
                timeOfDay!.hour,
                timeOfDay.minute,
              );
              if (notifyAt.compareTo(startOfToday) < 0) {
                notifyAt = notifyAt.add(Duration(days: 1));
              }
            }

            // repeatByNDay
            if (scheduleAnchor != null && scheduleAnchor.isScheduleAnchor) {
              final scheduleAnchorStartIsLessThanToday = scheduleAnchor
                  .period!.start!.dateTime
                  .add(Duration(days: span.days))
                  .compareTo(startOfToday);
              if (scheduleAnchorStartIsLessThanToday > -1) {
                notifyAt = DateTime(
                  scheduleAnchor.period!.start!.dateTime.year,
                  scheduleAnchor.period!.start!.dateTime.month,
                  scheduleAnchor.period!.start!.dateTime.day + span.days,
                  notifyAt.hour,
                  notifyAt.minute,
                );
              }
            }

            // repeatByDayOfWeek
            final repeatByDayOfWeekList = enabled
                .where((e) => e.isRepeatByDayOfWeek())
                .map((e) => e.time)
                .sorted((a, b) => a!.compareTo(b!));
            if (repeatByDayOfWeekList.isNotEmpty) {
              while (!repeatByDayOfWeekList.contains(notifyAt.weekday)) {
                notifyAt = notifyAt.add(const Duration(days: 1));
              }
            }

            return notifyAt;
          }
        },
        {
          'memNotifications': memNotifications,
          'startOfToday': startOfToday,
          'scheduleAnchor': scheduleAnchor,
        },
      );

  static String? toOneLine(
    Iterable<MemNotification> memNotifications,
    String Function(int weekday) formatWeekday,
    List<int> weekdayOrder,
    String Function(String at) buildAfterActStartedNotificationText,
    String Function(TimeOfDay time) formatTime,
  ) =>
      v(
        () {
          final enables =
              memNotifications.where((element) => element.isEnabled());

          if (enables.isEmpty) {
            return null;
          } else {
            final repeatByDayOfWeeks =
                enables.where((element) => element.isRepeatByDayOfWeek());
            final afterActStarted = enables
                .singleWhereOrNull((element) => element.isAfterActStarted());

            final text = [
              if (repeatByDayOfWeeks.isNotEmpty)
                _oneLineRepeatByDaysOfWeek(
                  repeatByDayOfWeeks,
                  formatWeekday,
                  weekdayOrder,
                ),
              if (afterActStarted != null)
                _oneLineAfterAct(
                  afterActStarted,
                  buildAfterActStartedNotificationText,
                  formatTime,
                ),
            ].join(", ");

            return text.isEmpty ? null : text;
          }
        },
        {
          'memNotifications': memNotifications,
        },
      );

  static String _oneLineRepeatByDaysOfWeek(
    Iterable<MemNotification> repeatByDayOfWeeks,
    String Function(int weekday) formatWeekday,
    List<int> weekdayOrder,
  ) =>
      v(
        () {
          final selected = repeatByDayOfWeeks.map((e) => e.time!).toSet();
          return weekdayOrder
              .where(selected.contains)
              .map(formatWeekday)
              .join(", ");
        },
        {
          'repeatByDayOfWeeks': repeatByDayOfWeeks,
        },
      );

  static String _oneLineAfterAct(
    MemNotification afterActStarted,
    String Function(String at) buildAfterActStartedNotificationText,
    String Function(TimeOfDay time) formatTime,
  ) =>
      buildAfterActStartedNotificationText(
        formatTime(TimeOfDayExt.fromSeconds(afterActStarted.time!)),
      );

  @override
  String toString() => "${super.toString()}: ${{
        'memId': memId,
        'type': type,
        'time': time,
        'message': message,
      }}";
}

class RepeatMemNotification extends MemNotification {
  RepeatMemNotification(int? memId, int? time, String? message)
      : super(memId, MemNotificationType.repeat, time,
            message ?? _repeatedMessage);

  TimeOfDay? get timeOfDay {
    if (time == null) {
      return null;
    } else {
      return TimeOfDayExt.fromSeconds(time!);
    }
  }
}

class RepeatByNDayMemNotification extends MemNotification {
  RepeatByNDayMemNotification(int? memId, int? time, String? message)
      : super(memId, MemNotificationType.repeatByNDay, time,
            message ?? _repeatedMessage);
}

class NotifyDaySpan {
  final int days;
  final bool stepsPastSkip;

  NotifyDaySpan._(this.days, this.stepsPastSkip);

  static NotifyDaySpan of(
    Iterable<MemNotification> notifications, {
    Iterable<Rate> rates = const [],
  }) {
    final notify = NotifyRate.of(rates);
    final notificationDays = [
      for (final notification in notifications)
        if (notification.isEnabled() && notification.isRepeatByNDay())
          notification.time,
    ].whereType<int>();
    return NotifyDaySpan._(
      notify.daySpan(notificationDays),
      notify.stepsByDays || notificationDays.isNotEmpty,
    );
  }
}
