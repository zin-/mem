import 'package:flutter_riverpod/legacy.dart';
import 'package:material_ui/material_ui.dart';

import 'routine.dart';

// 通知画面を閉じても、詳細の保存まで編集を残す
final routineEditsProvider =
    StateNotifierProvider<RoutineEdits, Map<int?, Routine?>>(
  (ref) => RoutineEdits(),
);

class RoutineEdits extends StateNotifier<Map<int?, Routine?>> {
  RoutineEdits() : super(const {});

  static Routine? pick(
    Map<int?, Routine?> edits,
    int? memId,
    Routine? saved,
  ) =>
      edits.containsKey(memId) ? edits[memId] : saved;

  void changeTime(int? memId, TimeOfDay? time, Routine? saved) {
    final current = pick(state, memId, saved);
    state = {
      ...state,
      memId: Routine.of(
        timeOfDay: time,
        weekdays: current?.weekdays,
      ),
    };
  }

  void changeWeekdays(int? memId, Iterable<int> weekdays, Routine? saved) {
    final current = pick(state, memId, saved);
    state = {
      ...state,
      memId: Routine.of(
        timeOfDay: current?.timeOfDay,
        weekdays: weekdays,
      ),
    };
  }

  Routine? Function()? replacement(int? memId) {
    if (!state.containsKey(memId)) return null;
    final routine = state[memId];
    return () => routine;
  }

  void saved(int? memId) {
    if (!state.containsKey(memId)) return;
    state = {
      for (final entry in state.entries)
        if (entry.key != memId) entry.key: entry.value,
    };
  }
}
