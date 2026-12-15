import 'dart:io';

import 'package:mem/features/settings/files_client.dart';
import 'package:mem/databases/database_file_name.dart';
import 'package:mem/framework/repository/database_repository.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

class BackupClient {
  final DatabaseRepository _databaseRepository;
  final FilesClient _filesClient;

  Future<String> createBackup() => v(
        () async {
          await DriftRepository.close();
          final current =
              (await _databaseRepository.shipFileByNameIs(databaseFileName))!;
          final copy = await current.copy(
            path.join(
              (await getTemporaryDirectory()).path,
              path.basename(current.path),
            ),
          );
          await _databaseRepository.receive();
          return _filesClient.saveOrShare(copy);
        },
      );

  Future<String?> restore() => v(
        () async {
          final pickedFiles = await _filesClient.pick();

          if (pickedFiles != null && pickedFiles.length == 1) {
            final pickedFile = pickedFiles.single;
            // FIXME とりあえず.dbファイルを置き換えているだけ
            //  対象ファイルが不正だった場合などを考慮していない
            //  置き換え後、repositoryなどの再読み込みが必要かもしれないが考慮していない
            await _databaseRepository.replace(
                databaseFileName, File(pickedFile.path));

            return pickedFile.name;
          }

          return null;
        },
      );

  BackupClient._(
    this._databaseRepository,
    this._filesClient,
  );
  static BackupClient? _instance;
  factory BackupClient({
    BackupClient? mock,
    FilesClient? filesClient,
  }) =>
      _instance ??= mock ??
          BackupClient._(
            DatabaseRepository(),
            filesClient ?? FilesClient(),
          );

  static void resetSingleton() => _instance = null;
}
