import 'package:material_ui/material_ui.dart';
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
