import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/framework/date_and_time/time_text_form_field.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/reminders/reminder_edits.dart';

const keyMemAfterActStartedNotification =
    Key("mem-after-act-started-notification");

class AfterActStartedNotificationView extends ConsumerWidget {
  final int? _memId;

  const AfterActStartedNotificationView(this._memId, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final reminders = ref.watch(memByMemIdProvider(_memId))?.reminders;
          Reminder? saved;
          if (reminders != null) {
            for (final reminder in reminders) {
              if (reminder.kind == ReminderKind.afterActStarted) {
                saved = reminder;
                break;
              }
            }
          }
          final reminder = ReminderEdits.pick(
            ref.watch(reminderEditsProvider),
            _memId,
            saved,
          );

          return KeyedSubtree(
            // TextFormField は initialValue を最初しか見ない。保存済みは読み込み後に届く
            key: ValueKey((saved?.elapsed, saved?.message)),
            child: _AfterActStartedNotificationView(
              reminder?.elapsed.inSeconds,
              reminder?.message ?? ReminderKind.afterActStarted.defaultMessage,
              onTimeChanged: (picked) =>
                  ref.read(reminderEditsProvider.notifier).changeElapsed(
                        _memId,
                        picked == null ? null : Duration(seconds: picked),
                        saved,
                      ),
              onMessageChanged: (value) =>
                  ref.read(reminderEditsProvider.notifier).changeMessage(
                        _memId,
                        value,
                        saved,
                      ),
            ),
          );
        },
        {
          '_memId': _memId,
        },
      );
}

class _AfterActStartedNotificationView extends StatelessWidget {
  final int? _time;
  final String _message;
  final void Function(int? picked) _onTimeChanged;
  final void Function(String value) _onMessageChanged;

  const _AfterActStartedNotificationView(
    this._time,
    this._message, {
    required void Function(int? picked) onTimeChanged,
    required void Function(String value) onMessageChanged,
  })  : _onTimeChanged = onTimeChanged,
        _onMessageChanged = onMessageChanged,
        super(
          key: keyMemAfterActStartedNotification,
        );

  @override
  Widget build(BuildContext context) => v(
        () => Flex(
          direction: Axis.vertical,
          children: [
            ListTile(
              leading: const Icon(Icons.start),
              title: TimeTextFormField(
                _time,
                _onTimeChanged,
              ),
              trailing: _time == null
                  ? null
                  : IconButton(
                      onPressed: () => _onTimeChanged(null),
                      icon: const Icon(Icons.clear),
                    ),
            ),
            ListTile(
              leading: const SizedBox(width: 24.0),
              title: TextFormField(
                initialValue: _message,
                onChanged: _onMessageChanged,
                enabled: _time != null,
              ),
            )
          ],
        ),
        {
          '_time': _time,
          '_message': _message,
        },
      );
}
