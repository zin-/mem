import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem;
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/framework/notifications/notification_actions.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/framework/notifications/notification_ids.dart';
import 'package:mem/framework/notifications/notification_repository.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import '../../entity_factories.dart';

@GenerateMocks([
  MemService,
  NotificationClient,
  NotificationRepository,
])
import 'mem_client_test.mocks.dart';

void main() {
  late MockMemService mockMemService;
  late MockNotificationClient mockNotification;
  late MockNotificationRepository mockNotificationRepository;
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
    mockNotificationRepository = MockNotificationRepository();
    client = MemClient(
      memService: mockMemService,
      notificationClient: mockNotification,
      notificationRepository: mockNotificationRepository,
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
    when(mockNotificationRepository.discard(any)).thenAnswer((_) async {});
  }

  void verifyDiscardedRemindersThenRegistered() {
    verifyInOrder([
      mockMemService.save(
        any,
        undo: anyNamed('undo'),
        rates: anyNamed('rates'),
      ),
      mockNotificationRepository.discard(memStartNotificationId(memId)),
      mockNotificationRepository.discard(memEndNotificationId(memId)),
      mockNotificationRepository.discard(memRepeatedNotificationId(memId)),
      mockNotification.registerMemNotifications(any),
    ]);
    verifyNever(
      mockNotificationRepository.discard(activeActNotificationId(memId)),
    );
  }

  test('discards shown start, end, and repeat notifications, then registers',
      () async {
    // 名前だけ保存する。時刻が同じでも、出ているリマインダーは一度消して掛け直す
    stubSave();
    stubRegister();

    await client.save(
      MemViewData(Mem(memId, 'm', null, null)),
      [],
      [],
      null,
      null,
    );

    verifyDiscardedRemindersThenRegistered();
  });

  test('discards shown reminders after a new mem is saved, then registers',
      () async {
    // 保存前には id が無い。消すのは保存で付いた id
    stubSave();
    stubRegister();

    await client.save(
      MemViewData.newMem(),
      [],
      [],
      null,
      null,
    );

    verifyDiscardedRemindersThenRegistered();
  });

  test('uses the app notification client when none is given', () {
    // setUp は通知クライアントを渡す。渡さないときの生成を通す
    MemClient.resetSingleton();

    final created = MemClient(memService: mockMemService);

    expect(MemClient(), same(created));
  });
}
