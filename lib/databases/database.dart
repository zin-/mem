import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:mem/databases/migrations/version_6.dart';
import 'package:mem/databases/migrations/version_7.dart';
import 'package:mem/databases/table_definitions/acts.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/databases/table_definitions/mem_items.dart';
import 'package:mem/databases/table_definitions/mem_notifications.dart';
import 'package:mem/databases/table_definitions/mem_parents.dart';
import 'package:mem/databases/table_definitions/mem_preposts.dart';
import 'package:mem/databases/table_definitions/mems.dart';
import 'package:mem/features/routines/routine_table.dart';
import 'package:mem/features/targets/rate_table.dart';
import 'package:mem/features/targets/target_table.dart';
import 'package:path_provider/path_provider.dart';
import 'package:mem/databases/database_file_name.dart';
import 'package:path/path.dart' as path;

part 'database.g.dart';

@DriftDatabase(tables: [
  Mems,
  MemItems,
  Acts,
  MemRepeatedNotifications,
  Targets,
  Rates,
  Routines,
  MemPrePosts,
  MemParents,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// 永続ファイルを使わない SQLite。単体テストで本番 DB と干渉しないようにするため。
  AppDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => schemaVersionWithRoutines;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (Migrator m) async {
        await m.createAll();
        // Targets は移行・ダウングレード用に @DriftDatabase に残しているため、新規作成時は消して 5→6 移行後と揃える
        await m.drop(targets);
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from < 2) {
          await m.addColumn(acts, acts.actKind);
          await backfillFinishedActKind(this);
        }
        if (from < 3) {
          await m.addColumn(targets, targets.secondsAfterLastAct);
        }
        if (from < 4) {
          await m.createTable(memParents);
        }
        if (from < 5) {
          await m.createTable(memPrePosts);
          final relations = await customSelect(
            "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'mem_relations'",
          ).get();
          if (relations.isNotEmpty) {
            await customStatement('''
INSERT INTO mem_preposts (
  id,
  source_mem_id,
  target_mem_id,
  minutes,
  created_at,
  updated_at,
  archived_at
)
SELECT
  id,
  source_mem_id,
  target_mem_id,
  value,
  created_at,
  updated_at,
  archived_at
FROM mem_relations
WHERE type = 'prePost'
''');
            await customStatement('DROP TABLE mem_relations');
          }
        }
        // schema 5 以下の onUpgrade は targets をまだ読む。6 へ上げるときだけ移して消す
        if (from < schemaVersionWithRates && to >= schemaVersionWithRates) {
          await migrate5To6(this, m);
        }
        // 6 以下から 7 へ上げるとき、時刻と曜日を routines へ移す
        if (from < schemaVersionWithRoutines &&
            to >= schemaVersionWithRoutines) {
          await migrate6To7(this, m);
        }
        // 7 未満へ戻すときは repeat と曜日を先に復帰する。そのあと 6 未満なら targets も戻す
        if (from > to &&
            from >= schemaVersionWithRoutines &&
            to < schemaVersionWithRoutines) {
          await migrate7To6(this, m);
        }
        if (from > to &&
            from >= schemaVersionWithRates &&
            to < schemaVersionWithRates) {
          await migrate6To5(this, m);
        }
      },
    );
  }
}

Future<void> backfillFinishedActKind(AppDatabase db) => (db.update(db.acts)
          ..where(
            (row) => row.start.isNotNull() & row.end.isNotNull(),
          ))
        .write(
      ActsCompanion(actKind: Value(ActKind.finished.name)),
    );

bool _onTest = false;

void setOnTest(bool value) {
  _onTest = value;
}

Future<String> getDatabaseFilePath() async {
  final dbFolder = await getApplicationDocumentsDirectory();
  final dbName = _onTest ? testDatabaseFileName : databaseFileName;
  return path.join(dbFolder.path, dbName);
}

Future<File?> getDatabaseFile() async {
  final p = await getDatabaseFilePath();
  final f = File(p);
  return (await f.exists()) ? f : null;
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final p = await getDatabaseFilePath();
    return NativeDatabase(File(p));
  });
}
