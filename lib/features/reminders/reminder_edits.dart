import 'package:flutter_riverpod/legacy.dart';

import 'reminder.dart';

// 通知画面を閉じても、詳細の保存まで編集を残す
final reminderEditsProvider =
    StateNotifierProvider<ReminderEdits, Map<int?, Reminder?>>(
  (ref) => ReminderEdits(),
);

class ReminderEdits extends StateNotifier<Map<int?, Reminder?>> {
  ReminderEdits() : super(const {});

  static Reminder? pick(
    Map<int?, Reminder?> edits,
    int? memId,
    Reminder? saved,
  ) =>
      edits.containsKey(memId) ? edits[memId] : saved;

  void changeElapsed(int? memId, Duration? elapsed, Reminder? saved) {
    final current = pick(state, memId, saved);
    state = {
      ...state,
      memId: Reminder.of(
        kind: ReminderKind.afterActStarted,
        elapsed: elapsed,
        message: current?.message,
      ),
    };
  }

  void changeMessage(int? memId, String message, Reminder? saved) {
    final current = pick(state, memId, saved);
    state = {
      ...state,
      memId: Reminder.of(
        kind: ReminderKind.afterActStarted,
        elapsed: current?.elapsed,
        message: message,
      ),
    };
  }

  Iterable<Reminder>? replacement(int? memId, Iterable<Reminder> saved) {
    if (!state.containsKey(memId)) return null;
    final edited = state[memId];
    return [
      for (final reminder in saved)
        if (reminder.kind != ReminderKind.afterActStarted) reminder,
      if (edited != null) edited,
    ];
  }

  void saved(int? memId) {
    if (!state.containsKey(memId)) return;
    state = {
      for (final entry in state.entries)
        if (entry.key != memId) entry.key: entry.value,
    };
  }
}
