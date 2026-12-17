import 'package:drift/drift.dart';
import 'package:mem/databases/table_definitions/base.dart';
import 'package:mem/databases/table_definitions/mems.dart';

class Reminders extends Table with BaseColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text()();
  IntColumn get seconds => integer()();
  TextColumn get message => text()();
  IntColumn get memId => integer().references(Mems, #id)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {memId, kind},
      ];
}
