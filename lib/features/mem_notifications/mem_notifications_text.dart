import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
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
          final counts = ref.watch(listPeriodCountByMemIdProvider);
          final memId = _memId;
          // 件。期間の件数マップに無い mem は 0 件
          const noPeriodActs = 0;

          return _MemNotificationText(
            mem,
            ref.watch(preferenceProvider(startOfDayKey)),
            memId == null || !counts.hasValue
                ? null
                : counts.value![memId] ?? noPeriodActs,
          );
        },
        {
          '_memId': _memId,
        },
      );
}

class _MemNotificationText extends StatelessWidget {
  final MemEntity? _mem;
  final TimeOfDay _startOfDay;
  final int? _periodCount;

  const _MemNotificationText(
    this._mem,
    this._startOfDay,
    this._periodCount,
  );

  @override
  Widget build(BuildContext context) => v(
        () {
          final l10n = buildL10n(context);
          final dueAt = _dueAt();
          if (dueAt == null) {
            return Text(
              l10n.noNotifications,
              style: const TextStyle(
                color: secondaryGreyColor,
              ),
            );
          }

          final localizations = MaterialLocalizations.of(context);
          final locale = Localizations.localeOf(context);
          String everyNDay(int nDay) {
            // 1 日ごとだけ「毎日」。それ以外は日数を入れる
            const everyDay = 1;
            if (nDay == everyDay) return l10n.repeatEverydayNotificationText;
            return l10n.repeatEveryNDayNotificationText('$nDay');
          }

          return Text(
            dueAt.text(
              _notifications(),
              (time) => time.format(context),
              everyNDay,
              (weekday) => weekdayLabel(localizations, locale, weekday),
              weekdaysInLocalizedOrder(localizations),
              l10n.afterActStartedNotificationText,
            ),
            style: TextStyle(
              color: DateTime.now().isAfter(dueAt.at) ? warningColor : null,
            ),
          );
        },
        {
          '_mem': _mem,
          '_startOfDay': _startOfDay,
          '_periodCount': _periodCount,
        },
      );

  MemDueAt? _dueAt() {
    final mem = _mem;
    if (mem == null) return null;
    return MemDueAt.from(
      MemDueAt.of(
        mem: mem.toDomain(),
        startOfToday: DateTimeExt.startOfToday(_startOfDay),
        memNotifications: _notifications(),
        target: mem.target,
        rates: mem.progressRates,
      ).atFor(_periodCount),
    );
  }

  Iterable<MemNotification> _notifications() =>
      _mem?.repeatedNotifications
          ?.map((notification) => notification.toDomain()) ??
      const [];
}
