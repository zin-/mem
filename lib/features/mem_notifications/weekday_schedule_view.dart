import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/routines/routine.dart';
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

Key keyDeleteWeekday(int weekday) => Key('weekday-delete-$weekday');

Key keyAddWeekdayChoice(int weekday) => Key('weekday-add-$weekday');

const keyAddWeekday = Key('weekday-add');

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
            AsyncData(:final value) => _WeekdayScheduleEditor(
                memId: _memId,
                routine: routine,
                saved: saved,
                editing: value,
                localizations: localizations,
                locale: locale,
                l10n: l10n,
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

class _WeekdayScheduleEditor extends ConsumerWidget {
  final int? _memId;
  final Routine? _routine;
  final Routine? _saved;
  final RateEditing _editing;
  final MaterialLocalizations _localizations;
  final Locale _locale;
  final AppLocalizations _l10n;

  const _WeekdayScheduleEditor({
    required int? memId,
    required Routine? routine,
    required Routine? saved,
    required RateEditing editing,
    required MaterialLocalizations localizations,
    required Locale locale,
    required AppLocalizations l10n,
  })  : _memId = memId,
        _routine = routine,
        _saved = saved,
        _editing = editing,
        _localizations = localizations,
        _locale = locale,
        _l10n = l10n;

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final weekdays = weekdaysInLocalizedOrder(_localizations);
          final shown = [
            for (final weekday in weekdays)
              if (_editing.showsWeekday(
                weekday,
                hasTime: _routine?.clockOn(weekday) != null,
              ))
                weekday,
          ];
          final unused = [
            for (final weekday in weekdays)
              if (!shown.contains(weekday)) weekday,
          ];

          return Column(
            children: [
              for (final weekday in shown)
                WeekdayScheduleRow(
                  weekday: weekday,
                  label: weekdayLabel(_localizations, _locale, weekday),
                  time: _routine?.clockOn(weekday),
                  count: _editing.dailyCountOn(weekday),
                  l10n: _l10n,
                  onTime: (picked) => ref
                      .read(routineEditsProvider.notifier)
                      .changeWeekdayTime(_memId, weekday, picked, _saved),
                  onCount: (count) => ref
                      .read(targetStateProvider(_memId).notifier)
                      .replacedDailyCount(weekday, count),
                  onDelete: () {
                    ref
                        .read(routineEditsProvider.notifier)
                        .changeWeekdayTime(_memId, weekday, null, _saved);
                    ref
                        .read(targetStateProvider(_memId).notifier)
                        .removedWeekday(weekday);
                  },
                ),
              if (unused.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: PopupMenuButton<int>(
                    key: keyAddWeekday,
                    icon: const Icon(Icons.add),
                    onSelected: (weekday) => ref
                        .read(targetStateProvider(_memId).notifier)
                        .addedWeekday(weekday),
                    itemBuilder: (context) => [
                      for (final weekday in unused)
                        PopupMenuItem(
                          key: keyAddWeekdayChoice(weekday),
                          value: weekday,
                          child: Text(
                            weekdayLabel(_localizations, _locale, weekday),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
        {
          '_memId': _memId,
          '_routine': _routine,
          '_editing': _editing,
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
  final void Function() _onDelete;

  const WeekdayScheduleRow({
    required this.weekday,
    required String label,
    required TimeOfDay? time,
    required int count,
    required AppLocalizations l10n,
    required void Function(TimeOfDay? picked) onTime,
    required void Function(int count) onCount,
    required void Function() onDelete,
    super.key,
  })  : _label = label,
        _time = time,
        _count = count,
        _l10n = l10n,
        _onTime = onTime,
        _onCount = onCount,
        _onDelete = onDelete;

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
              IconButton(
                key: keyDeleteWeekday(weekday),
                onPressed: _onDelete,
                icon: const Icon(Icons.delete),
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
