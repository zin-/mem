import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Act, Mem;
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/notifications/android_alarm_manager_wrapper.dart';
import 'package:mem/framework/notifications/mem_notifications.dart';
import 'package:mem/framework/notifications/notification/notification.dart';
import 'package:mem/framework/notifications/notification/type.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/framework/notifications/notification_ids.dart';
import 'package:mem/framework/notifications/notification_repository.dart';
import 'package:mem/framework/notifications/schedule_client.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/values/constants.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 秒。無操作通知までの待ち
const _inactivityWaitSeconds = 60;

void main() {
  late AppDatabase db;
  late _RecordingAlarmScheduler scheduler;
  late _RecordingNotifications notifications;
  late NotificationClient client;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, (call) async => true);
    SharedPreferences.setMockInitialValues({
      'notify_after_inactivity': _inactivityWaitSeconds,
    });
    setOnTest(true);
    db = AppDatabase.memory();
    await Migrator(db).createAll();
    DriftDatabaseAccessor.reset();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(db),
    );
    NotificationClient.resetSingleton();
    ScheduleClient.resetSingleton();
    Singleton.reset<MemRepository>();
    scheduler = _RecordingAlarmScheduler();
    notifications = _RecordingNotifications();
    ScheduleClient(scheduler: scheduler);
    client = NotificationClient(null, notifications);
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, null);
    await db.close();
    DriftDatabaseAccessor.reset();
    NotificationClient.resetSingleton();
    ScheduleClient.resetSingleton();
    Singleton.reset<MemRepository>();
    setOnTest(false);
  });

  Future<int> insertMem({DateTime? doneAt}) async {
    return (await db.into(db.mems).insertReturning(
              MemsCompanion.insert(
                name: 'm',
                createdAt: DateTime.now(),
                doneAt: Value(doneAt),
              ),
            ))
        .id;
  }

  test('cancelMemNotifications discards every mem notification id', () async {
    const memId = 7;

    await client.cancelMemNotifications(memId);

    expect(notifications.discarded, AllMemNotificationsId.of(memId));
  });

  test('show cancels notifications for a done mem', () async {
    final memId = await insertMem(doneAt: DateTime.now());

    await client.show(NotificationType.repeat, memId);

    expect(notifications.discarded, AllMemNotificationsId.of(memId));
    expect(notifications.received, isEmpty);
  });

  test('show skips startMem while an act is active', () async {
    final memId = await insertMem();
    await db.into(db.acts).insert(
          ActsCompanion.insert(
            memId: memId,
            createdAt: DateTime.now(),
            start: Value(DateTime.now()),
          ),
        );

    await client.show(NotificationType.startMem, memId);

    expect(notifications.received, isEmpty);
  });

  test('show startMem when no act is active', () async {
    final memId = await insertMem();

    await client.show(NotificationType.startMem, memId);

    expect(
      notifications.received.single.key,
      memStartNotificationId(memId),
    );
  });

  test('registerMemNotifications cancels a done mem', () async {
    final memId = await insertMem(doneAt: DateTime.now());
    final loaded =
        (await MemRepository().ship(id: memId, loadLatestAct: true)).single;

    expect(await client.registerMemNotifications(loaded.toDomain()), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(notifications.discarded, AllMemNotificationsId.of(memId));
  });

  test('registerMemNotifications returns the earlier of period and repeat',
      () async {
    final memId = await insertMem();
    // 時。開始の方が繰り返しより先なので、戻り値は開始になる
    const startHour = 8;
    const endHour = 18;
    final now = DateTime(2026, 6, 15, 7);
    final start = DateTime(2026, 6, 16, startHour);
    final end = DateTime(2026, 6, 16, endHour);
    await (db.update(db.mems)..where((t) => t.id.equals(memId))).write(
          MemsCompanion(
            notifyOn: Value(start),
            notifyAt: Value(start),
            endOn: Value(end),
            endAt: Value(end),
          ),
        );
    final loaded =
        (await MemRepository().ship(id: memId, loadLatestAct: true)).single;

    expect(
      await client.registerMemNotifications(loaded.toDomain(), now: now),
      start,
    );
  });

  test('pauseActNotification shows paused and registers again', () async {
    final memId = await insertMem();

    await client.pauseActNotification(memId);

    expect(
      notifications.received.single.key,
      pausedActNotificationId(memId),
    );
  });

  test('resetAll registers notifications for undone mems', () async {
    await insertMem();

    await client.resetAll();

    expect(notifications.discardedAll, isTrue);
  });

  test('setNotificationAfterInactivity schedules when nothing is running',
      () async {
    final before = DateTime.now();

    await client.setNotificationAfterInactivity();

    final after = DateTime.now();
    final startAt = scheduler.alarms[notifyAfterInactivityNotificationId()];
    expect(startAt, isNotNull);
    expect(
      startAt!.isBefore(
        before.add(const Duration(seconds: _inactivityWaitSeconds)),
      ),
      isFalse,
    );
    expect(
      startAt.isAfter(
        after.add(const Duration(seconds: _inactivityWaitSeconds)),
      ),
      isFalse,
    );
  });

  test('setNotificationAfterInactivity discards while an act is running',
      () async {
    final memId = await insertMem();
    await db.into(db.acts).insert(
          ActsCompanion.insert(
            memId: memId,
            createdAt: DateTime.now(),
            start: Value(DateTime.now()),
          ),
        );
    scheduler.alarms[notifyAfterInactivityNotificationId()] = DateTime.now();

    await client.setNotificationAfterInactivity();

    expect(
      scheduler.alarms.containsKey(notifyAfterInactivityNotificationId()),
      isFalse,
    );
  });

  test('AllMemNotificationsId lists every mem notification id', () {
    const memId = 3;

    expect(AllMemNotificationsId.of(memId), [
      memStartNotificationId(memId),
      memEndNotificationId(memId),
      memRepeatedNotificationId(memId),
      activeActNotificationId(memId),
      pausedActNotificationId(memId),
      afterActStartedNotificationId(memId),
    ]);
  });
}

class _RecordingAlarmScheduler implements AlarmScheduler {
  final alarms = <int, DateTime>{};

  @override
  Future<void> oneShotAt({
    required int id,
    required DateTime startAt,
    required Map<String, dynamic> params,
    required Function callback,
    required bool exact,
    required bool allowWhileIdle,
    required bool wakeup,
    required bool rescheduleOnReboot,
  }) async {
    alarms[id] = startAt;
  }

  @override
  Future<void> cancel(int id) async {
    alarms.remove(id);
  }
}

class _RecordingNotifications extends NotificationRepository {
  final received = <Notification>[];
  final discarded = <int>[];
  var discardedAll = false;

  @override
  Future<void> receive(Notification entity) async {
    received.add(entity);
  }

  @override
  Future<void> discard(int key) async {
    discarded.add(key);
  }

  @override
  Future<void> discardAll() async {
    discardedAll = true;
  }
}
