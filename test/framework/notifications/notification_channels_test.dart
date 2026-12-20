import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Act;
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/notifications/notification/type.dart';
import 'package:mem/framework/notifications/notification_channels.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/l10n/l10n.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    db = AppDatabase.memory();
    await Migrator(db).createAll();
    DriftDatabaseAccessor.reset();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(db),
    );
  });

  tearDown(() async {
    await db.close();
    DriftDatabaseAccessor.reset();
  });

  Future<int> insertMem() async {
    return (await db.into(db.mems).insertReturning(
              MemsCompanion.insert(name: 'm', createdAt: DateTime.now()),
            ))
        .id;
  }

  test('builds start, end, paused, and inactivity bodies', () async {
    final memId = await insertMem();
    final channels = NotificationChannels(buildL10n());

    expect(
      (await channels.buildNotification(NotificationType.startMem, memId)).body,
      'start',
    );
    expect(
      (await channels.buildNotification(NotificationType.endMem, memId)).body,
      'end',
    );
    expect(
      (await channels.buildNotification(NotificationType.pausedAct, memId)).body,
      pauseActNotificationBody,
    );
    expect(
      (await channels.buildNotification(
        NotificationType.notifyAfterInactivity,
        memId,
      ))
          .body,
      'The specified time has passed without any activity.',
    );
  });

  test('uses a fallback title when memId is absent', () async {
    final notification = await NotificationChannels(buildL10n())
        .buildNotification(NotificationType.notifyAfterInactivity, null);

    expect(notification.title, 'Want to do something?');
  });
}
