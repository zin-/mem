import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/mems/mem_period.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_notifications/mem_notifications_text.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/rate.dart';

class MemListItemSubtitle extends ConsumerWidget {
  final int _memId;
  final DateTime? _listAt;

  const MemListItemSubtitle(this._memId, this._listAt, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final mem = ref.watch(memByMemIdProvider(_memId));
          final notifications = mem?.repeatedNotifications
                  ?.map((notification) => notification.toDomain()) ??
              const <MemNotification>[];
          final shown = _shownClock(
            notifications,
            mem,
            ref.watch(preferenceProvider(startOfDayKey)),
          );
          return _MemListItemSubtitle(
            _memId,
            mem?.period,
            shown?.time,
            shown?.at,
          );
        },
        {
          '_memId': _memId,
          '_listAt': _listAt,
        },
      );

  ({TimeOfDay time, DateTime at})? _shownClock(
    Iterable<MemNotification> notifications,
    MemEntity? mem,
    TimeOfDay startOfDay,
  ) {
    final listAt = _listAt;
    if (listAt != null) {
      return (time: TimeOfDay.fromDateTime(listAt), at: listAt);
    }
    final enabled =
        notifications.where((notification) => notification.isEnabled());
    final time =
        enabled.whereType<RepeatMemNotification>().singleOrNull?.timeOfDay;
    if (time == null) return null;
    final at = MemNotification.nextNotifyAt(
      enabled,
      DateTimeExt.startOfToday(startOfDay),
      mem?.resolvedScheduleAnchor,
      rates: mem?.rates ?? const <Rate>[],
    );
    if (at == null) return null;
    return (time: time, at: at);
  }
}

class _MemListItemSubtitle extends StatelessWidget {
  final int _memId;
  final DateAndTimePeriod? _memPeriod;
  final TimeOfDay? _time;
  final DateTime? _at;

  const _MemListItemSubtitle(
    this._memId,
    this._memPeriod,
    this._time,
    this._at,
  );

  @override
  Widget build(BuildContext context) => v(
        () {
          final time = _time;
          final at = _at;
          return Wrap(
            children: [
              if (_memPeriod != null) MemPeriodTexts(_memId),
              if (time != null && at != null)
                renderClockTime(context, time, at),
            ],
          );
        },
        {
          '_memId': _memId,
          '_memPeriod': _memPeriod,
          '_time': _time,
          '_at': _at,
        },
      );
}
