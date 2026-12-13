import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem;
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/framework/notifications/notification/type.dart';
import 'package:mem/framework/notifications/notification_actions.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/framework/notifications/notification_ids.dart';
import 'package:mem/framework/notifications/schedule.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import '../../entity_factories.dart';

@GenerateMocks([
  MemService,
  NotificationClient,
])
import 'mem_client_test.mocks.dart';

void main() {
  late MockMemService mockMemService;
  late MockNotificationClient mockNotification;
  late MemClient client;

  // 保存済み mem の id。通知のキャンセルと再登録はこの id に向く
  const memId = 7;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    setOnTest(true);
  });

  setUp(() {
    MemClient.resetSingleton();
    mockMemService = MockMemService();
    mockNotification = MockNotificationClient();
    client = MemClient(
      memService: mockMemService,
      notificationClient: mockNotification,
    );
  });

  tearDown(() {
    MemClient.resetSingleton();
  });

  test('cancels shown notifications after done is saved', () async {
    // 完了日時。null でなければ done 済みの mem になる
    final done = savedMem(
      id: memId,
      name: 'm',
      doneAt: DateTime(2024, 8, 1),
    );
    when(mockMemService.doneByMemId(memId)).thenAnswer((_) async => done);
    when(mockNotification.cancelMemNotifications(any)).thenAnswer((_) async {});

    final result = await client.done(memId);

    expect(result, same(done));
    verifyInOrder([
      mockMemService.doneByMemId(memId),
      mockNotification.cancelMemNotifications(memId),
    ]);
  });

  test('registers notifications after undone is saved', () async {
    final undone = savedMem(id: memId, name: 'm');
    late Mem registered;
    when(mockMemService.undoneByMemId(memId)).thenAnswer((_) async => undone);
    when(mockNotification.registerMemNotifications(any)).thenAnswer(
      (invocation) async {
        registered = invocation.positionalArguments.single as Mem;
        return null;
      },
    );

    final result = await client.undone(memId);

    expect(result, same(undone));
    verifyInOrder([
      mockMemService.undoneByMemId(memId),
      mockNotification.registerMemNotifications(any),
    ]);
    expect(registered.id, memId);
    expect(registered.isDone, isFalse);
  });

  test('done notification action saves done and dismisses shown notifications',
      () async {
    final done = savedMem(
      id: memId,
      name: 'm',
      doneAt: DateTime(2024, 8, 1),
    );
    when(mockMemService.doneByMemId(memId)).thenAnswer((_) async => done);
    when(mockNotification.cancelMemNotifications(any)).thenAnswer((_) async {});

    final action = buildNotificationActions().singleWhere(
      (action) => action.id == doneMemNotificationActionId,
    );
    await action.onTapped(memId);

    verifyInOrder([
      mockMemService.doneByMemId(memId),
      mockNotification.cancelMemNotifications(memId),
    ]);
  });

  List<Schedule> reminderSchedules({
    DateTime? start,
    DateTime? end,
    DateTime? repeat,
  }) =>
      [
        Schedule.of(memId, start, NotificationType.startMem),
        Schedule.of(memId, end, NotificationType.endMem),
        Schedule.of(memId, repeat, NotificationType.repeat),
      ];

  void stubSave() {
    when(mockMemService.save(
      any,
      undo: anyNamed('undo'),
      rates: anyNamed('rates'),
    )).thenAnswer((_) async => (
          <MemItemEntityV1>[],
          null,
          null,
          null,
          savedMem(id: memId, name: 'm'),
        ));
  }

  void stubRegister() {
    when(mockNotification.registerMemNotifications(any))
        .thenAnswer((_) async => null);
    when(mockNotification.discardShown(any)).thenAnswer((_) async {});
  }

  Future<List<DateTime>> saveWithReminderSchedules(
    List<Schedule> before,
    List<Schedule> after,
  ) async {
    final capturedNow = <DateTime>[];
    when(mockNotification.reminderSchedules(memId, now: anyNamed('now')))
        .thenAnswer((invocation) async {
      capturedNow.add(invocation.namedArguments[#now] as DateTime);
      return capturedNow.length == 1 ? before : after;
    });
    stubSave();
    stubRegister();

    await client.save(
      MemViewData(Mem(memId, 'm', null, null)),
      [],
      [],
      null,
      null,
    );
    return capturedNow;
  }

  test('does not discard shown reminders when the times are unchanged',
      () async {
    // 開始も終了も保存の前後で同じ。繰り返しは両方ともキャンセル
    final startAt = DateTime(2026, 12, 13, 9);
    final endAt = DateTime(2026, 12, 13, 18);
    final schedules = reminderSchedules(start: startAt, end: endAt);

    final capturedNow = await saveWithReminderSchedules(schedules, schedules);

    // 保存中に時刻が進んでも、前後の繰り返し判定がずれない
    expect(capturedNow, hasLength(2));
    expect(capturedNow.first, same(capturedNow.last));
    verifyInOrder([
      mockNotification.reminderSchedules(memId, now: anyNamed('now')),
      mockMemService.save(
        any,
        undo: anyNamed('undo'),
        rates: anyNamed('rates'),
      ),
      mockNotification.reminderSchedules(memId, now: anyNamed('now')),
      mockNotification.registerMemNotifications(any),
    ]);
    verifyNever(mockNotification.discardShown(any));
  });

  test('discards only the shown reminder whose time changed, then registers',
      () async {
    // 開始は保存の前後で同じ。この通知は消さない
    final startAt = DateTime(2026, 12, 13, 9);
    // 保存前の終了
    final endBefore = DateTime(2026, 12, 13, 18);
    // 1時間後。この終了通知だけ消す
    final endAfter = DateTime(2026, 12, 13, 19);

    final capturedNow = await saveWithReminderSchedules(
      reminderSchedules(start: startAt, end: endBefore),
      reminderSchedules(start: startAt, end: endAfter),
    );

    expect(capturedNow, hasLength(2));
    expect(capturedNow.first, same(capturedNow.last));
    verifyInOrder([
      mockNotification.reminderSchedules(memId, now: anyNamed('now')),
      mockMemService.save(
        any,
        undo: anyNamed('undo'),
        rates: anyNamed('rates'),
      ),
      mockNotification.reminderSchedules(memId, now: anyNamed('now')),
      mockNotification.discardShown(memEndNotificationId(memId)),
      mockNotification.registerMemNotifications(any),
    ]);
    verifyNever(mockNotification.discardShown(memStartNotificationId(memId)));
    verifyNever(
      mockNotification.discardShown(memRepeatedNotificationId(memId)),
    );
    verifyNever(mockNotification.discardShown(activeActNotificationId(memId)));
  });

  test('does not snapshot an unsaved mem', () async {
    stubSave();
    stubRegister();
    when(mockNotification.reminderSchedules(any, now: anyNamed('now')))
        .thenAnswer((_) async => []);

    await client.save(
      MemViewData.newMem(),
      [],
      [],
      null,
      null,
    );

    verifyNever(mockNotification.reminderSchedules(any, now: anyNamed('now')));
    verifyNever(mockNotification.discardShown(any));
    verifyInOrder([
      mockMemService.save(
        any,
        undo: anyNamed('undo'),
        rates: anyNamed('rates'),
      ),
      mockNotification.registerMemNotifications(any),
    ]);
  });

  test('uses the app notification client when none is given', () {
    // setUp は通知クライアントを渡す。渡さないときの生成を通す
    MemClient.resetSingleton();

    final created = MemClient(memService: mockMemService);

    expect(MemClient(), same(created));
  });
}
