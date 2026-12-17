import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/framework/date_and_time/time_of_day_view.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/routines/routine_edits.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';

const keyMemRepeatedNotification = Key('mem-repeated-notification');

class MemRepeatedNotificationView extends ConsumerWidget {
  final int? _memId;

  const MemRepeatedNotificationView(this._memId, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final saved = ref.watch(memByMemIdProvider(_memId))?.routine;
          final routine = RoutineEdits.pick(
            ref.watch(routineEditsProvider),
            _memId,
            saved,
          );

          return _MemRepeatedNotificationView(
            routine?.timeOfDay,
            ref.watch(preferenceProvider(startOfDayKey)),
            (picked) => ref.read(routineEditsProvider.notifier).changeTime(
                  _memId,
                  picked,
                  saved,
                ),
          );
        },
        {
          '_memId': _memId,
        },
      );
}

class _MemRepeatedNotificationView extends StatelessWidget {
  final TimeOfDay? _time;
  final TimeOfDay _defaultTime;
  final void Function(TimeOfDay? picked) _onTimeChanged;

  const _MemRepeatedNotificationView(
    this._time,
    this._defaultTime,
    this._onTimeChanged,
  );

  @override
  Widget build(BuildContext context) => v(
        () => ListTile(
          key: keyMemRepeatedNotification,
          title: TimeOfDayTextFormField(
            timeOfDay: _time ?? _defaultTime,
            onChanged: _onTimeChanged,
          ),
          trailing: _time == null
              ? null
              : IconButton(
                  onPressed: () => _onTimeChanged(null),
                  icon: const Icon(Icons.clear),
                ),
        ),
        {
          '_time': _time,
        },
      );
}
