import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/date_and_time/weekday.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/values/colors.dart';

class MemNotificationText extends ConsumerWidget {
  final int? _memId;

  const MemNotificationText(this._memId, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final mem = ref.watch(
            memEntitiesProvider.select(
              (mems) => mems.singleWhereOrNull((entity) => entity.id == _memId),
            ),
          );

          return _MemNotificationText(
            mem?.repeatedNotifications
                    ?.map((notification) => notification.toDomain()) ??
                const <MemNotification>[],
            ref.watch(preferenceProvider(startOfDayKey)),
            mem,
          );
        },
        {
          '_memId': _memId,
        },
      );
}

class _MemNotificationText extends StatelessWidget {
  final Iterable<MemNotification> _notifications;
  final TimeOfDay _startOfDay;
  final MemEntity? _mem;

  const _MemNotificationText(
    this._notifications,
    this._startOfDay,
    this._mem,
  );

  @override
  Widget build(BuildContext context) => v(
        () {
          final l10n = buildL10n(context);
          final localizations = MaterialLocalizations.of(context);
          final locale = Localizations.localeOf(context);

          final enables =
              _notifications.where((notification) => notification.isEnabled());

          final oneLine = MemNotification.toOneLine(
            enables,
            (weekday) => weekdayLabel(localizations, locale, weekday),
            weekdaysInLocalizedOrder(localizations),
            l10n.afterActStartedNotificationText,
            (time) => time.format(context),
          );
          final nextNotifyAt = MemNotification.nextNotifyAt(
            enables,
            DateTimeExt.startOfToday(_startOfDay),
            _mem?.resolvedScheduleAnchor,
            rates: _mem?.rates ?? const <Rate>[],
          );
          final repeatMemNotification =
              enables.whereType<RepeatMemNotification>().singleOrNull;
          final nDayMemNotification =
              enables.whereType<RepeatByNDayMemNotification>().singleOrNull;

          return enables.isEmpty
              ? Text(
                  l10n.noNotifications,
                  style: TextStyle(
                    color: secondaryGreyColor,
                  ),
                )
              : Wrap(
                  spacing: 4.0,
                  children: [
                    if (repeatMemNotification != null && nextNotifyAt != null)
                      renderRepeatMemNotification(
                        context,
                        repeatMemNotification,
                        nextNotifyAt,
                      ),
                    if (nDayMemNotification != null)
                      renderRepeatByNDayMemNotification(
                        context,
                        nDayMemNotification,
                      ),
                    if (oneLine != null)
                      Text(
                        oneLine,
                        style: TextStyle(
                          color: null,
                        ),
                      )
                  ],
                );
        },
        {
          '_notifications': _notifications,
          '_startOfDay': _startOfDay,
        },
      );
}

Widget renderRepeatMemNotification(
  BuildContext context,
  RepeatMemNotification repeat,
  DateTime at,
) =>
    v(
      () => renderClockTime(context, repeat.timeOfDay!, at),
      {
        'context': context,
        'repeatMemNotification': repeat,
        'at': at,
      },
    );

Widget renderClockTime(
  BuildContext context,
  TimeOfDay time,
  DateTime at,
) =>
    Text(
      time.format(context),
      style: TextStyle(
        color: DateTime.now().isAfter(at) ? warningColor : null,
      ),
    );

Widget renderRepeatByNDayMemNotification(
  BuildContext context,
  RepeatByNDayMemNotification repeatByNDay,
) =>
    v(
      () {
        final l10n = buildL10n(context);

        if (repeatByNDay.time == 1) {
          return Text(l10n.repeatEverydayNotificationText);
        } else {
          return Text(
            l10n.repeatEveryNDayNotificationText(repeatByNDay.time.toString()),
          );
        }
      },
      {
        'context': context,
        'repeatMemNotification': repeatByNDay,
      },
    );
