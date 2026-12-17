part of 'mem_repository.dart';

mixin MemRepositoryReminders on DriftRepository {
  Future<void> replaceReminders(
    int memId, {
    required Iterable<Reminder> reminders,
  }) =>
      v(
        () => driftDb.transaction(() async {
          await (driftDb.delete(driftDb.reminders)
                ..where((row) => row.memId.equals(memId)))
              .go();
          for (final reminder in reminders) {
            await driftDb.into(driftDb.reminders).insert(
                  drift_schema.RemindersCompanion.insert(
                    memId: memId,
                    kind: reminder.kind.name,
                    seconds: reminder.elapsed.inSeconds,
                    message: reminder.message,
                    createdAt: DateTime.now(),
                  ),
                );
          }
        }),
        {
          'memId': memId,
          'reminders': reminders,
        },
      );

  Future<MemEntity> _storeReminders(
    MemEntity saved,
    Iterable<Reminder> reminders,
  ) async {
    await replaceReminders(saved.id, reminders: reminders);
    return saved.updatedWith(reminders: () => reminders);
  }

  Future<Map<int, List<Reminder>>> _remindersByMemId(
    Iterable<int> memIds,
  ) async {
    // 8 から 7 に戻した直後は reminders が無い
    if (!await _remindersTableExists()) return {};
    final list = memIds.toSet().toList();
    final out = <int, List<Reminder>>{};
    for (var i = 0; i < list.length; i += _latestActPerMemChunkSize) {
      final end = math.min(i + _latestActPerMemChunkSize, list.length);
      final chunk = list.sublist(i, end);
      final rows = await (driftDb.select(driftDb.reminders)
            ..where((t) => t.memId.isIn(chunk))
            ..orderBy([(t) => drift.OrderingTerm.asc(t.id)]))
          .get();
      for (final row in rows) {
        final reminder = Reminder.of(
          kind: ReminderKind.values.byName(row.kind),
          elapsed: Duration(seconds: row.seconds),
          message: row.message,
        );
        if (reminder == null) continue;
        (out[row.memId] ??= <Reminder>[]).add(reminder);
      }
    }
    return out;
  }

  Future<bool> _remindersTableExists() async {
    final rows = await driftDb.customSelect(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [
        drift.Variable.withString(driftDb.reminders.actualTableName),
      ],
    ).get();
    return rows.isNotEmpty;
  }
}
