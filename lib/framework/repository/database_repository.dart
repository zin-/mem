import 'dart:io';
import 'package:mem/databases/database.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/repository/repository.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

class DatabaseRepository extends Repository {
  DatabaseRepository._();

  factory DatabaseRepository() =>
      Singleton.of(() => DatabaseRepository._());

  Future<DriftDatabaseAccessor> receive() => v(
        () async => DriftDatabaseAccessor(),
        {},
      );

  Future<File?> shipFileByNameIs(String name) => v(
        () async => getDatabaseFile(),
        {"name": name},
      );

  Future<File?> shipClosedCopy() => v(
        () async {
          await DriftRepository.close();

          final current = await getDatabaseFile();
          if (current == null) {
            await receive();
            return null;
          }

          final tempDir = await getTemporaryDirectory();
          final copyPath = path.join(tempDir.path, path.basename(current.path));
          final copy = await current.copy(copyPath);

          await receive();
          return copy;
        },
        {},
      );

  Future<void> replace(String name, File backup) => v(
        () async {
          await DriftRepository.close();

          final current = (await getDatabaseFile())!;
          final originalPath = current.path;
          final currentName = path.basename(originalPath);
          await current.rename(
              originalPath.replaceFirst(currentName, "past-$currentName"));

          await backup.copy(originalPath);
        },
        {'name': name, 'backup': backup},
      );
}
