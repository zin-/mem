import 'package:drift/drift.dart';
import 'package:mem/databases/table_definitions/base.dart';
import 'package:mem/databases/table_definitions/mems.dart';

class Rates extends Table with BaseColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => text()();
  IntColumn get periodUnitCount => integer().nullable()();
  TextColumn get unit => text()();
  IntColumn get amount => integer()();
  TextColumn get periodUnit => text().nullable()();
  TextColumn get weekdays => text().nullable()();
  IntColumn get memId => integer().references(Mems, #id)();
}
