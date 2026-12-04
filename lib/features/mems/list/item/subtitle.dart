import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/mems/mem_period.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_notifications/mem_notifications_text.dart';
import 'package:mem/features/mems/states.dart';

class MemListItemSubtitle extends ConsumerWidget {
  final int _memId;
  final DateTime? _listAt;

  const MemListItemSubtitle(this._memId, this._listAt, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final mem = ref.watch(memByMemIdProvider(_memId));
          return _MemListItemSubtitle(
            _memId,
            mem?.period,
            mem?.repeatedNotifications
                    ?.map((notification) => notification.toDomain()) ??
                const <MemNotification>[],
            _listAt,
          );
        },
        {
          '_memId': _memId,
          '_listAt': _listAt,
        },
      );
}

class _MemListItemSubtitle extends StatelessWidget {
  final int _memId;
  final DateAndTimePeriod? _memPeriod;
  final Iterable<MemNotification> _notifications;
  final DateTime? _listAt;

  const _MemListItemSubtitle(
    this._memId,
    this._memPeriod,
    this._notifications,
    this._listAt,
  );

  @override
  Widget build(BuildContext context) => v(
        () {
          final listAt = _listAt;
          final enabled =
              _notifications.where((notification) => notification.isEnabled());
          final hasRepeatClock =
              enabled.any((notification) => notification.isRepeated());
          return Wrap(
            children: [
              if (_memPeriod != null) MemPeriodTexts(_memId),
              if (enabled.isNotEmpty)
                MemNotificationText(
                  _memId,
                  listAt: hasRepeatClock ? listAt : null,
                ),
              if (listAt != null && !hasRepeatClock)
                renderClockTime(
                  context,
                  TimeOfDay.fromDateTime(listAt),
                  listAt,
                ),
            ],
          );
        },
        {
          '_memId': _memId,
          '_memPeriod': _memPeriod,
          '_notifications': _notifications,
          '_listAt': _listAt,
        },
      );
}
