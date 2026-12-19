import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/acts_by_mem_id_and_day.dart';
import 'package:mem/features/mems/list/list_acts_period.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/date_and_time/weekday.dart';
import 'package:mem/l10n/l10n.dart';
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
          final startOfDay = ref.watch(preferenceProvider(startOfDayKey));
          return _MemNotificationText(
            mem,
            startOfDay,
            _dueActs(ref, mem, startOfDay),
          );
        },
        {
          '_memId': _memId,
        },
      );
}

List<Act>? _dueActs(WidgetRef ref, MemEntity? mem, TimeOfDay startOfDay) {
  if (mem == null) return const [];
  final rates = mem.progressRates;
  if (!rates.any((rate) => rate.periodUnit != PeriodUnit.all)) {
    return const [];
  }
  final now = DateTime.now();
  final period = ListActsPeriod.of(
    target: mem.target,
    rates: rates,
    latestAct: mem.latestAct,
    scheduleAnchorAct: mem.scheduleAnchorAct,
    startOfDay: startOfDay,
    now: now,
  )?.period;
  final start = period?.start;
  final end = period?.end;
  if (start != null && end != null) {
    return ref.watch(actsByMemIdAndPeriodProvider(mem.id, start, end)).value;
  }
  final day = DateAndTime.from(now, timeOfDay: now).logicalDay(startOfDay);
  return ref
      .watch(
        actsByMemIdAndDayProvider(
          mem.id,
          DateTime(day.year, day.month, day.day),
        ),
      )
      .value;
}

class _MemNotificationText extends StatelessWidget {
  final MemEntity? _mem;
  final TimeOfDay _startOfDay;
  final List<Act>? _acts;

  const _MemNotificationText(
    this._mem,
    this._startOfDay,
    this._acts,
  );

  @override
  Widget build(BuildContext context) => v(
        () {
          final l10n = buildL10n(context);

          if (_mem == null) {
            return Text(
              l10n.noNotifications,
              style: const TextStyle(
                color: secondaryGreyColor,
              ),
            );
          }

          final memNotifications = _mem.repeatedNotifications
                  ?.map((notification) => notification.toDomain()) ??
              const [];

          final dueAt = _mem.dueAtFor(
            DateTimeExt.startOfToday(_startOfDay),
            acts: _acts ?? const [],
          );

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
            // TODO ここまでをまとめて1関数にした方がいい気がする
            dueAt.text(
              memNotifications,
              (time) => time.format(context),
              everyNDay,
              (weekday) => weekdayLabel(localizations, locale, weekday),
              weekdaysInLocalizedOrder(localizations),
              l10n.afterActStartedNotificationText,
              reminders: _mem.reminders,
            ),
            style: TextStyle(
              color: DateTime.now().isAfter(dueAt.at) ? warningColor : null,
            ),
          );
        },
        {
          '_mem': _mem,
          '_startOfDay': _startOfDay,
          '_acts': _acts,
        },
      );
}
