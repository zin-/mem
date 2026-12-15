import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem;
import 'package:mem/databases/database_file_name.dart';
import 'package:mem/features/settings/backup_client.dart';
import 'package:mem/features/settings/files_client.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/repository/database_repository.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  late Directory documentsDir;
  late Directory temporaryDir;
  late _CapturingFilesClient filesClient;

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
    BackupClient.resetSingleton();
    filesClient = _CapturingFilesClient();
    BackupClient(filesClient: filesClient);
  });

  tearDown(() async {
    await DriftRepository.close();
    BackupClient.resetSingleton();
    setOnTest(false);
    if (documentsDir.existsSync()) {
      documentsDir.deleteSync(recursive: true);
    }
    if (temporaryDir.existsSync()) {
      temporaryDir.deleteSync(recursive: true);
    }
  });

  test(
    'createBackup shares a closed copy of recent rows without changing open path',
    () async {
      // 直近に書いた行が Share へ渡す写しに入り、開いているパスは変わらないこと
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

      await BackupClient().createBackup();

      expect(await getDatabaseFilePath(), pathBefore);
      final copy = filesClient.shared;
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

class _CapturingFilesClient implements FilesClient {
  File? shared;

  @override
  Future<List<XFile>?> pick() async => null;

  @override
  Future<String> saveOrShare(File file) async {
    shared = file;
    return file.path;
  }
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
