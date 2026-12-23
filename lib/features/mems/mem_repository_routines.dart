part of 'mem_repository.dart';

// 移行が書く曜日と同じ区切り。7→6 がこの文字列を曜日番号に戻す
const _weekdaySeparator = ',';

bool _isEveryDay(Set<int> days) {
  if (days.length != DateTime.daysPerWeek) return false;
  for (var day = DateTime.monday; day <= DateTime.sunday; day++) {
    if (!days.contains(day)) return false;
  }
  return true;
}

// 空もすべての曜日も、すべての日
String? _storedWeekdays(Set<int> days) {
  if (days.isEmpty || _isEveryDay(days)) return null;
  return (days.toList()..sort()).join(_weekdaySeparator);
}

Set<int> _weekdaysFrom(String? text) {
  if (text == null || text.isEmpty) return const {};
  return {
    for (final part in text.split(_weekdaySeparator))
      if (part.isNotEmpty) int.parse(part),
  };
}

mixin MemRepositoryRoutines on DriftRepository {
  Future<void> replaceRoutine(
    int memId, {
    required Routine? routine,
  }) =>
      v(
        () => driftDb.transaction(() async {
          await (driftDb.delete(driftDb.routines)
                ..where((row) => row.memId.equals(memId)))
              .go();
          if (routine == null) return;
          final seconds = _timeOfDaySeconds(routine.timeOfDay);
          final weekdays = _storedWeekdays(routine.weekdays);
          final weekdayTimes = _storedWeekdayTimes(routine.weekdayTimes);
          // 時刻も曜日も曜日ごとの時刻も無い行は作らない。すべての曜日は null なので、時計が無いと残るものがない
          if (seconds == null && weekdays == null && weekdayTimes == null) {
            return;
          }
          await driftDb.into(driftDb.routines).insert(
                drift_schema.RoutinesCompanion.insert(
                  memId: memId,
                  timeOfDaySeconds: drift.Value(seconds),
                  weekdays: drift.Value(weekdays),
                  weekdayTimes: drift.Value(weekdayTimes),
                  createdAt: DateTime.now(),
                ),
              );
        }),
        {
          'memId': memId,
          'routine': routine,
        },
      );

  // null を返す関数は行を消す
  Future<MemEntity> _storeRoutine(
    MemEntity saved,
    Routine? Function() routine,
  ) async {
    final next = routine();
    await replaceRoutine(saved.id, routine: next);
    return saved.updatedWith(routine: () => next);
  }

  Future<Map<int, Routine>> _routinesByMemId(Iterable<int> memIds) async {
    // 7 から 6 に戻した直後は routines が無い
    if (!await _routinesTableExists()) return {};
    final list = memIds.toSet().toList();
    final out = <int, Routine>{};
    for (var i = 0; i < list.length; i += _latestActPerMemChunkSize) {
      final end = math.min(i + _latestActPerMemChunkSize, list.length);
      final chunk = list.sublist(i, end);
      final rows = await (driftDb.select(driftDb.routines)
            ..where((t) => t.memId.isIn(chunk))
            ..orderBy([(t) => drift.OrderingTerm.asc(t.id)]))
          .get();
      for (final row in rows) {
        final routine = Routine.of(
          timeOfDay: _timeOfDay(row.timeOfDaySeconds),
          weekdays: _weekdaysFrom(row.weekdays),
          weekdayTimes: _weekdayTimesFrom(row.weekdayTimes),
        );
        if (routine == null) continue;
        out[row.memId] = routine;
      }
    }
    return out;
  }

  Future<bool> _routinesTableExists() async {
    final rows = await driftDb.customSelect(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [
        drift.Variable.withString(driftDb.routines.actualTableName),
      ],
    ).get();
    return rows.isNotEmpty;
  }

  int? _timeOfDaySeconds(TimeOfDay? time) {
    if (time == null) return null;
    return time.hour * Duration.secondsPerHour +
        time.minute * Duration.secondsPerMinute;
  }

  TimeOfDay? _timeOfDay(int? seconds) =>
      seconds == null ? null : TimeOfDayExt.fromSeconds(seconds);

  // 曜日と秒。無い曜日は既定の時刻
  static const _weekdayTimeSeparator = ':';

  String? _storedWeekdayTimes(Map<int, TimeOfDay> times) {
    if (times.isEmpty) return null;
    final days = times.keys.toList()..sort();
    return [
      for (final day in days)
        '$day$_weekdayTimeSeparator${_timeOfDaySeconds(times[day])}',
    ].join(_weekdaySeparator);
  }

  Map<int, TimeOfDay> _weekdayTimesFrom(String? text) {
    if (text == null || text.isEmpty) return const {};
    final times = <int, TimeOfDay>{};
    for (final part in text.split(_weekdaySeparator)) {
      if (part.isEmpty) continue;
      final bits = part.split(_weekdayTimeSeparator);
      final time = _timeOfDay(int.parse(bits[1]));
      if (time == null) continue;
      times[int.parse(bits[0])] = time;
    }
    return times;
  }
}
