import 'package:drift/drift.dart';
import 'package:mem/databases/database.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart'
    show MemNotification, MemNotificationType;

// repeat の時刻と repeatByDayOfWeek の曜日を routines へ移した版
const schemaVersionWithRoutines = 7;

// 上げるときと戻すときで、曜日の区切りを同じにする
const _weekdaySeparator = ',';

Future<void> migrate6To7(
  AppDatabase db,
  Migrator m,
  int from,
  int to,
) async {
  if (from >= schemaVersionWithRoutines || to < schemaVersionWithRoutines) {
    return;
  }
  await m.createTable(db.routines);
  await _copyRepeatAndWeekdays(db);
}

Future<void> _copyRepeatAndWeekdays(AppDatabase db) async {
  bool isEveryDay(Set<int> days) {
    if (days.length != DateTime.daysPerWeek) return false;
    for (var day = DateTime.monday; day <= DateTime.sunday; day++) {
      if (!days.contains(day)) return false;
    }
    return true;
  }

  // 空もすべての曜日も、Routine があるときのすべての日
  String? weekdaysText(Iterable<int> days) {
    final selected = days.toSet();
    if (selected.isEmpty || isEveryDay(selected)) return null;
    return (selected.toList()..sort()).join(_weekdaySeparator);
  }

  final notifications = await db.select(db.memRepeatedNotifications).get();
  final byMem = <int, List<MemRepeatedNotification>>{};
  for (final notification in notifications) {
    if (notification.type != MemNotificationType.repeat.name &&
        notification.type != MemNotificationType.repeatByDayOfWeek.name) {
      continue;
    }
    (byMem[notification.memId] ??= []).add(notification);
  }

  for (final entry in byMem.entries) {
    final rows = entry.value..sort((a, b) => a.id.compareTo(b.id));
    // Mem につき時刻は一つ。先に保存された repeat を残す
    MemRepeatedNotification? repeat;
    final weekdayNumbers = <int>[];
    for (final row in rows) {
      if (row.type == MemNotificationType.repeat.name) {
        repeat ??= row;
      } else {
        weekdayNumbers.add(row.timeOfDaySeconds);
      }
    }
    final weekdays = weekdaysText(weekdayNumbers);
    // 時刻も曜日も無い行は作らない
    if (repeat == null && weekdays == null) continue;
    // 時刻の行が時計の出所。曜日だけなら先に保存された行
    final metadata = repeat ?? rows.first;
    await db.into(db.routines).insert(
          RoutinesCompanion.insert(
            memId: entry.key,
            timeOfDaySeconds: Value(repeat?.timeOfDaySeconds),
            weekdays: Value(weekdays),
            createdAt: metadata.createdAt,
            updatedAt: Value(metadata.updatedAt),
            archivedAt: Value(metadata.archivedAt),
          ),
        );
  }

  await (db.delete(db.memRepeatedNotifications)
        ..where(
          (row) => row.type.isIn([
            MemNotificationType.repeat.name,
            MemNotificationType.repeatByDayOfWeek.name,
          ]),
        ))
      .go();
}

Future<void> migrate7To6(
  AppDatabase db,
  Migrator m,
  int from,
  int to,
) async {
  if (from <= to ||
      from < schemaVersionWithRoutines ||
      to >= schemaVersionWithRoutines) {
    return;
  }
  await _restoreRepeatAndWeekdays(db);
  await m.drop(db.routines);
}

Future<void> _restoreRepeatAndWeekdays(AppDatabase db) async {
  List<int> weekdayNumbers(String? text) {
    if (text == null || text.isEmpty) return const [];
    return [
      for (final part in text.split(_weekdaySeparator))
        if (part.isNotEmpty) int.parse(part),
    ];
  }

  Future<void> insertNotification({
    required int memId,
    required MemNotificationType type,
    required int time,
    required DateTime createdAt,
    required DateTime? updatedAt,
    required DateTime? archivedAt,
  }) async {
    final message = MemNotification.by(memId, type, time, null).message;
    await db.into(db.memRepeatedNotifications).insert(
          MemRepeatedNotificationsCompanion.insert(
            memId: memId,
            type: type.name,
            timeOfDaySeconds: time,
            message: message,
            createdAt: createdAt,
            updatedAt: Value(updatedAt),
            archivedAt: Value(archivedAt),
          ),
        );
  }

  final routines = await db.select(db.routines).get();
  for (final routine in routines) {
    final time = routine.timeOfDaySeconds;
    if (time != null) {
      await insertNotification(
        memId: routine.memId,
        type: MemNotificationType.repeat,
        time: time,
        createdAt: routine.createdAt,
        updatedAt: routine.updatedAt,
        archivedAt: routine.archivedAt,
      );
    }
    for (final weekday in weekdayNumbers(routine.weekdays)) {
      await insertNotification(
        memId: routine.memId,
        type: MemNotificationType.repeatByDayOfWeek,
        time: weekday,
        createdAt: routine.createdAt,
        updatedAt: routine.updatedAt,
        archivedAt: routine.archivedAt,
      );
    }
  }
}
