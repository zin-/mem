import 'package:drift/drift.dart';
import 'package:mem/databases/table_definitions/base.dart';
import 'package:mem/databases/table_definitions/mems.dart';

class Routines extends Table with BaseColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get timeOfDaySeconds => integer().nullable()();
  TextColumn get weekdays => text().nullable()();
  TextColumn get weekdayTimes => text().nullable()();
  IntColumn get memId => integer().unique().references(Mems, #id)();
}
