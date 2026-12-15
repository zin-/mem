import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem;
import 'package:mem/databases/database_file_name.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/repository/database_repository.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

void main() {
  late Directory documentsDir;
  late Directory temporaryDir;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    documentsDir = Directory.systemTemp.createTempSync('mem_docs_');
    temporaryDir = Directory.systemTemp.createTempSync('mem_tmp_');
    PathProviderPlatform.instance = _TempPathProvider(
      documentsPath: documentsDir.path,
      temporaryPath: temporaryDir.path,
    );
    setOnTest(true);
    DriftDatabaseAccessor.reset();
  });

  tearDown(() async {
    await DriftRepository.close();
    setOnTest(false);
    if (documentsDir.existsSync()) {
      documentsDir.deleteSync(recursive: true);
    }
    if (temporaryDir.existsSync()) {
      temporaryDir.deleteSync(recursive: true);
    }
  });

  test(
    'shipClosedCopy keeps open path and copies recent rows to another file',
    () async {
      // 直近に書いた行が写しに入り、開いているパスは変わらないこと
      const memName = 'closed-copy-row';
      final repository = DatabaseRepository();
      final accessor = await repository.receive();
      await accessor.driftDatabase.into(accessor.driftDatabase.mems).insert(
            MemsCompanion.insert(
              name: memName,
              createdAt: DateTime(2024, 6, 1),
            ),
          );

      final pathBefore = await getDatabaseFilePath();

      final copy = await repository.shipClosedCopy();

      expect(await getDatabaseFilePath(), pathBefore);
      expect(copy, isNotNull);
      expect(copy!.path, isNot(pathBefore));
      expect(path.basename(copy.path), testDatabaseFileName);

      final reopened = await repository.receive();
      expect(
        (await reopened.driftDatabase.select(reopened.driftDatabase.mems).get())
            .map((row) => row.name),
        [memName],
      );

      await DriftRepository.close();
      PathProviderPlatform.instance = _TempPathProvider(
        documentsPath: copy.parent.path,
        temporaryPath: temporaryDir.path,
      );
      final copyAccessor = await repository.receive();
      expect(
        (await copyAccessor.driftDatabase
                .select(copyAccessor.driftDatabase.mems)
                .get())
            .map((row) => row.name),
        [memName],
      );
    },
  );
}

class _TempPathProvider extends PathProviderPlatform {
  _TempPathProvider({
    required this.documentsPath,
    required this.temporaryPath,
  });

  final String documentsPath;
  final String temporaryPath;

  @override
  Future<String?> getApplicationDocumentsPath() async => documentsPath;

  @override
  Future<String?> getTemporaryPath() async => temporaryPath;
}
