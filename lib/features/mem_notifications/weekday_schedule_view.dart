import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/routines/routine_edits.dart';
import 'package:mem/features/targets/target_states.dart';
import 'package:mem/framework/date_and_time/time_of_day_view.dart';
import 'package:mem/framework/date_and_time/weekday.dart';
import 'package:mem/framework/view/integer_text_form_field.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/values/dimens.dart';

Key keyWeekdayScheduleRow(int weekday) => Key('weekday-schedule-$weekday');

Key keyWeekdayTime(int weekday) => Key('weekday-time-$weekday');

Key keyWeekdayCount(int weekday) => Key('weekday-count-$weekday');

// 回。回数の入力上限。Rate の入力と同じ
const _maxCountAmount = 999999;

class WeekdayScheduleView extends ConsumerWidget {
  final int? _memId;

  const WeekdayScheduleView(this._memId, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final saved = ref.watch(memByMemIdProvider(_memId))?.routine;
          final routine = RoutineEdits.pick(
            ref.watch(routineEditsProvider),
            _memId,
            saved,
          );
          final editing = ref.watch(targetStateProvider(_memId));
          final localizations = MaterialLocalizations.of(context);
          final locale = Localizations.localeOf(context);
          final l10n = buildL10n(context);

          return switch (editing) {
            AsyncData(:final value) => Column(
                children: [
                  for (final weekday in weekdaysInLocalizedOrder(localizations))
                    WeekdayScheduleRow(
                      weekday: weekday,
                      label: weekdayLabel(localizations, locale, weekday),
                      time: routine?.clockOn(weekday),
                      count: value.dailyCountOn(weekday),
                      l10n: l10n,
                      onTime: (picked) => ref
                          .read(routineEditsProvider.notifier)
                          .changeWeekdayTime(_memId, weekday, picked, saved),
                      onCount: (count) => ref
                          .read(targetStateProvider(_memId).notifier)
                          .replacedDailyCount(weekday, count),
                    ),
                ],
              ),
            AsyncError() => const Text('Oops, something unexpected happened'),
            _ => const CircularProgressIndicator(),
          };
        },
        {
          '_memId': _memId,
        },
      );
}

class WeekdayScheduleRow extends StatelessWidget {
  final int weekday;
  final String _label;
  final TimeOfDay? _time;
  final int _count;
  final AppLocalizations _l10n;
  final void Function(TimeOfDay? picked) _onTime;
  final void Function(int count) _onCount;

  const WeekdayScheduleRow({
    required this.weekday,
    required String label,
    required TimeOfDay? time,
    required int count,
    required AppLocalizations l10n,
    required void Function(TimeOfDay? picked) onTime,
    required void Function(int count) onCount,
    super.key,
  })  : _label = label,
        _time = time,
        _count = count,
        _l10n = l10n,
        _onTime = onTime,
        _onCount = onCount;

  @override
  Widget build(BuildContext context) => v(
        () => ListTile(
          key: keyWeekdayScheduleRow(weekday),
          title: Row(
            children: [
              Text(_label),
              SizedBox(width: defaultComponentPadding),
              Expanded(
                child: KeyedSubtree(
                  key: keyWeekdayTime(weekday),
                  child: TimeOfDayTextFormField(
                    timeOfDay: _time,
                    onChanged: _onTime,
                  ),
                ),
              ),
              if (_time != null)
                IconButton(
                  onPressed: () => _onTime(null),
                  icon: const Icon(Icons.clear),
                ),
              SizedBox(width: defaultComponentPadding),
              Expanded(
                child: IntegerTextFormField(
                  _count,
                  key: keyWeekdayCount(weekday),
                  minValue: 0,
                  maxValue: _maxCountAmount,
                  emptyErrorMessage: _l10n.requiredError,
                  nonNumericErrorMessage: _l10n.targetInputNumberError,
                  belowMinErrorMessage: _l10n.targetInputNegativeError,
                  aboveMaxErrorMessage: _l10n.targetInputMaxCountError,
                  onChanged: (value) {
                    if (value == null) return;
                    _onCount(value);
                  },
                ),
              ),
            ],
          ),
        ),
        {
          'weekday': weekday,
          '_time': _time,
          '_count': _count,
        },
      );
}
