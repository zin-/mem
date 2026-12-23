import 'package:drift/drift.dart';
import 'package:mem/databases/database.dart';

// 曜日ごとの時刻と、1日の回数の曜日を足した版
const schemaVersionWithWeekdaySchedule = 10;

Future<void> migrate9To10(
  AppDatabase db,
  Migrator m,
  int from,
  int to,
) async {
  if (from >= schemaVersionWithWeekdaySchedule ||
      to < schemaVersionWithWeekdaySchedule) {
    return;
  }
  // 5→6 と 6→7 は今の表定義で作る。既にある列は足さない
  if (!await _columnExists(db, db.routines.actualTableName, 'weekday_times')) {
    await m.addColumn(db.routines, db.routines.weekdayTimes);
  }
  if (!await _columnExists(db, db.rates.actualTableName, 'weekdays')) {
    await m.addColumn(db.rates, db.rates.weekdays);
  }
}

Future<void> migrate10To9(
  AppDatabase db,
  Migrator m,
  int from,
  int to,
) async {
  if (from <= to ||
      from < schemaVersionWithWeekdaySchedule ||
      to >= schemaVersionWithWeekdaySchedule) {
    return;
  }
  if (await _columnExists(db, db.routines.actualTableName, 'weekday_times')) {
    await m.dropColumn(db.routines, 'weekday_times');
  }
  if (await _columnExists(db, db.rates.actualTableName, 'weekdays')) {
    await m.dropColumn(db.rates, 'weekdays');
  }
}

Future<bool> _columnExists(
  AppDatabase db,
  String table,
  String column,
) async {
  final rows = await db.customSelect('PRAGMA table_info($table)').get();
  return rows.any((row) => row.read<String>('name') == column);
}
