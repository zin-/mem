import 'package:day_picker/day_picker.dart';
// day_picker 2.3.0 のボタンは package:flutter/material.dart の Theme を読む
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/routines/routine_edits.dart';
import 'package:mem/framework/date_and_time/weekday.dart';

const keyMemRepeatByDaysOfWeekNotification =
    Key('mem-repeat-by-days-of-week-notification');

class MemRepeatByDaysOfWeekNotificationView extends ConsumerWidget {
  final int? _memId;

  const MemRepeatByDaysOfWeekNotificationView(this._memId, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final saved = ref.watch(memByMemIdProvider(_memId))?.routine;
          final routine = RoutineEdits.pick(
            ref.watch(routineEditsProvider),
            _memId,
            saved,
          );

          return _MemRepeatByDaysOfWeekNotificationView(
            routine?.weekdays ?? const {},
            (selected) =>
                ref.read(routineEditsProvider.notifier).changeWeekdays(
                      _memId,
                      selected,
                      saved,
                    ),
          );
        },
        {
          '_memId': _memId,
        },
      );
}

class _MemRepeatByDaysOfWeekNotificationView extends StatelessWidget {
  final Set<int> _weekdays;
  final void Function(Iterable<int> selected) _onChanged;

  const _MemRepeatByDaysOfWeekNotificationView(
    this._weekdays,
    this._onChanged,
  );

  @override
  Widget build(BuildContext context) => v(
        () {
          final localizations = MaterialLocalizations.of(context);
          final locale = Localizations.localeOf(context);
          final colorScheme = Theme.of(context).colorScheme;

          final selected = _weekdays.toList()..sort();
          return flutter_material.Theme(
            data: flutter_material.ThemeData(),
            child: SelectWeekDays(
              // day_picker は最初の選択を保持し、あとから渡した曜日を見ない
              key: ValueKey(selected.join(',')),
              onSelect: (days) => _onChanged(days.map(int.parse)),
              days: weekdaysInLocalizedOrder(localizations)
                  .map((weekday) => DayInWeek(
                        weekdayLabel(localizations, locale, weekday),
                        dayKey: weekday.toString(),
                        isSelected: _weekdays.contains(weekday),
                      ))
                  .toList(growable: false),
              backgroundColor: colorScheme.surface,
              selectedDaysFillColor: colorScheme.primary,
              selectedDayTextColor: colorScheme.onPrimary,
              unselectedDaysFillColor: Colors.transparent,
              unSelectedDayTextColor: colorScheme.onSurface,
              elevation: 0,
              border: false,
            ),
          );
        },
        {
          '_daysOfWeek': _weekdays,
        },
      );
}
