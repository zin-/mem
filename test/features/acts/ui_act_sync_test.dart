import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/application.dart';
import 'package:mem/databases/database.dart' hide Act;
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/act_repository.dart';
import 'package:mem/features/acts/act_service.dart';
import 'package:mem/features/acts/client.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/features/acts/ui_act_sync.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/framework/notifications/mem_notifications.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/framework/notifications/notification_ids.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/main.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'counter/silent_act_counter_repository.dart';
import 'skip_act_by_states_test.mocks.dart';

void main() {
  late AppDatabase db;
  late MockNotificationClient mockNotification;
  late ProviderContainer container;
  late ActQueryService query;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    setOnTest(true);
    db = AppDatabase.memory();
    await Migrator(db).createAll();
    DriftDatabaseAccessor.reset();
    Singleton.reset<ActRepository>();
    ActService.resetSingleton();
    ActsClient.resetSingleton();
    NotificationClient.resetSingleton();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(db),
    );
    query = ActQueryService();
    mockNotification = MockNotificationClient();
    when(mockNotification.cancelMemNotifications(any)).thenAnswer((_) async {});
    when(mockNotification.cancelActNotification(any)).thenAnswer((_) async {});
    when(mockNotification.registerMemNotifications(any))
        .thenAnswer((_) async => null);
    when(mockNotification.setNotificationAfterInactivity())
        .thenAnswer((_) async {});
    ActsClient(
      actRepository: ActRepository(),
      actQueryService: query,
      notificationClient: mockNotification,
      actCounterRepository: SilentActCounterRepository(),
    );
    container = ProviderContainer();
  });

  tearDown(() async {
    releaseUiProviderContainer();
    container.dispose();
    await db.close();
    DriftDatabaseAccessor.reset();
    Singleton.reset<ActRepository>();
    ActService.resetSingleton();
    ActsClient.resetSingleton();
    NotificationClient.resetSingleton();
    setOnTest(false);
  });

  Future<int> insertMemWithActiveAct() async {
    // 時間。終了は DateAndTime.now() なので、開始はそれより前にする
    const startedHoursAgo = 1;
    final startedAt = DateTime.now().subtract(
      const Duration(hours: startedHoursAgo),
    );
    final mem = await db.into(db.mems).insertReturning(
          MemsCompanion.insert(name: 'm', createdAt: startedAt),
        );
    await db.into(db.acts).insert(
          ActsCompanion.insert(
            memId: mem.id,
            createdAt: startedAt,
            start: Value(startedAt),
          ),
        );
    return mem.id;
  }

  Future<void> loadUiActs(int memId) async {
    await container.read(memEntitiesProvider.notifier).loadByMemId(memId);
    await container.read(actEntitiesProvider.notifier).fetch(memId, Period.all);
  }

  Future<void> tapFinishNotification(int memId) =>
      onNotificationResponseReceived(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: finishActiveActNotificationActionId,
          payload: jsonEncode({memIdKey: memId}),
        ),
      );

  Act? latestActInUi(int memId) => container
      .read(memEntitiesProvider)
      .singleWhere((mem) => mem.id == memId)
      .latestAct;

  DateAndTime? actEndInUi(int memId) => container
      .read(actEntitiesProvider)
      .singleWhere((act) => act.value.memId == memId)
      .value
      .period
      ?.end;

  test(
    'finish notification action reloads latest act and actEntities when UI container is held',
    () async {
      final memId = await insertMemWithActiveAct();
      holdUiProviderContainer(container);
      await loadUiActs(memId);

      expect(latestActInUi(memId), isA<ActiveAct>());
      expect(actEndInUi(memId), isNull);

      await tapFinishNotification(memId);

      expect(latestActInUi(memId), isA<FinishedAct>());
      expect(actEndInUi(memId), isNotNull);
    },
  );

  test(
    'finish notification action updates db and does not throw when UI container is absent',
    () async {
      final memId = await insertMemWithActiveAct();
      releaseUiProviderContainer();

      await tapFinishNotification(memId);

      final latest = await query.fetchLatestByMemIds(memId);
      expect(latest?.end, isNotNull);
      expect(container.read(memEntitiesProvider), isEmpty);
    },
  );

  testWidgets(
    'resume reloads latest act and actEntities from db',
    (tester) async {
      final memId = await insertMemWithActiveAct();
      holdUiProviderContainer(container);
      await loadUiActs(memId);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MemApplication(),
        ),
      );
      await tester.pumpAndSettle();

      expect(latestActInUi(memId), isA<ActiveAct>());
      expect(actEndInUi(memId), isNull);

      await ActsClient().finish(memId, DateAndTime.now());

      expect(latestActInUi(memId), isA<ActiveAct>());
      expect(actEndInUi(memId), isNull);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(latestActInUi(memId), isA<FinishedAct>());
      expect(actEndInUi(memId), isNotNull);
    },
  );
}
