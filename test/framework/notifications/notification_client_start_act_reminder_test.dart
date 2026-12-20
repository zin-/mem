import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Act, Mem, Reminder;
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/notifications/android_alarm_manager_wrapper.dart';
import 'package:mem/framework/notifications/notification/notification.dart';
import 'package:mem/framework/notifications/notification/type.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/framework/notifications/notification_ids.dart';
import 'package:mem/framework/notifications/notification_repository.dart';
import 'package:mem/framework/notifications/schedule_client.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/values/constants.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 分。開始からこの時間後に予約する。通知行の 1 時間とは違う
const _elapsedMinutes = 15;
// 秒。移し残した afterActStarted。Reminder の 15 分と違うので、どちらを見たか分かる
const _leftoverSeconds = 60 * 60;
// Reminder の文言。通知行の Finish? とは違う
const _reminderMessage = 'Still going?';
const _leftoverMessage = 'Finish?';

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
    SharedPreferences.setMockInitialValues({});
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

  Future<int> saveMemWithReminder() async {
    final saved = await MemRepository().receive(
      Mem(null, 'm', null, null),
      reminders: [
        Reminder.of(
          kind: ReminderKind.afterActStarted,
          elapsed: const Duration(minutes: _elapsedMinutes),
          message: _reminderMessage,
        )!,
      ],
    );
    return saved.id;
  }

  Future<int> saveMemWithReminderAndLeftoverRow() async {
    final memId = await saveMemWithReminder();
    await db.into(db.memRepeatedNotifications).insert(
          MemRepeatedNotificationsCompanion.insert(
            memId: memId,
            type: MemNotificationType.afterActStarted.name,
            timeOfDaySeconds: _leftoverSeconds,
            message: _leftoverMessage,
            createdAt: DateTime.now(),
          ),
        );
    return memId;
  }

  test('startActNotifications schedules afterActStarted from the reminder',
      () async {
    final memId = await saveMemWithReminderAndLeftoverRow();
    final before = DateTime.now();

    await client.startActNotifications(memId);

    final after = DateTime.now();
    final startAt = scheduler.alarms[afterActStartedNotificationId(memId)];
    final earliest = before.add(const Duration(minutes: _elapsedMinutes));
    final latest = after.add(const Duration(minutes: _elapsedMinutes));
    expect(startAt, isNotNull);
    expect(startAt!.isBefore(earliest), isFalse);
    expect(startAt.isAfter(latest), isFalse);
  });

  test('shows the reminder message for afterActStarted', () async {
    final memId = await saveMemWithReminderAndLeftoverRow();

    await client.show(NotificationType.afterActStarted, memId);

    final shown = notifications.received.singleWhere(
      (notification) =>
          notification.key == afterActStartedNotificationId(memId),
    );
    expect(shown.body, _reminderMessage);
  });

  test(
      'startActNotifications schedules afterActStarted from the reminder when the table is absent',
      () async {
    final memId = await saveMemWithReminder();
    await db.customStatement('DROP TABLE mem_repeated_notifications');
    final before = DateTime.now();

    await client.startActNotifications(memId);

    final after = DateTime.now();
    final startAt = scheduler.alarms[afterActStartedNotificationId(memId)];
    final earliest = before.add(const Duration(minutes: _elapsedMinutes));
    final latest = after.add(const Duration(minutes: _elapsedMinutes));
    expect(startAt, isNotNull);
    expect(startAt!.isBefore(earliest), isFalse);
    expect(startAt.isAfter(latest), isFalse);
  });

  test(
      'shows the reminder message for afterActStarted when the table is absent',
      () async {
    final memId = await saveMemWithReminder();
    await db.customStatement('DROP TABLE mem_repeated_notifications');

    await client.show(NotificationType.afterActStarted, memId);

    final shown = notifications.received.singleWhere(
      (notification) =>
          notification.key == afterActStartedNotificationId(memId),
    );
    expect(shown.body, _reminderMessage);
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

  @override
  Future<void> receive(Notification entity) async {
    received.add(entity);
  }

  @override
  Future<void> discard(int key) async {}

  @override
  Future<void> discardAll() async {}
}
