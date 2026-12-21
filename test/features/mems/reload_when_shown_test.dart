import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/databases/database.dart' hide Act;
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/act_repository.dart';
import 'package:mem/features/acts/act_service.dart';
import 'package:mem/features/acts/client.dart';
import 'package:mem/features/acts/list/view.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/features/mems/detail/page.dart';
import 'package:mem/features/mems/list/widget.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/framework/notifications/notification_ids.dart';
import 'package:mem/framework/notifications/mem_notifications.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/home_screen.dart';
import 'package:mem/main.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../acts/skip_act_by_states_test.mocks.dart';

void main() {
  late AppDatabase db;
  late MockNotificationClient mockNotification;
  late ProviderContainer container;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    setOnTest(true);
    db = AppDatabase.memory();
    await Migrator(db).createAll();
    DriftDatabaseAccessor.reset();
    Singleton.reset<ActRepository>();
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
    ActService.resetSingleton();
    ActsClient.resetSingleton();
    NotificationClient.resetSingleton();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(db),
    );
    mockNotification = MockNotificationClient();
    when(mockNotification.cancelMemNotifications(any)).thenAnswer((_) async {});
    when(mockNotification.cancelActNotification(any)).thenAnswer((_) async {});
    when(mockNotification.registerMemNotifications(any))
        .thenAnswer((_) async => null);
    when(mockNotification.setNotificationAfterInactivity())
        .thenAnswer((_) async {});
    final mockActCounterRepository = MockActCounterRepository();
    when(mockActCounterRepository.replace(any)).thenAnswer((_) async {});
    ActsClient(
      actRepository: ActRepository(),
      actQueryService: ActQueryService(),
      notificationClient: mockNotification,
      actCounterRepository: mockActCounterRepository,
    );
    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    await DriftRepository.close();
    DriftDatabaseAccessor.reset();
    Singleton.reset<ActRepository>();
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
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

  Future<void> tapFinishNotification(int memId) =>
      onNotificationResponseReceived(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: finishActiveActNotificationActionId,
          payload: jsonEncode({memIdKey: memId}),
        ),
      );

  Future<void> pumpScoped(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> resumeApp(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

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

  testWidgets(
    'Home shows a finished latest act after finish notification and resume',
    (tester) async {
      final memId = await insertMemWithActiveAct();
      await pumpScoped(tester, HomeScreen());

      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(latestActInUi(memId), isA<ActiveAct>());

      await tapFinishNotification(memId);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(latestActInUi(memId), isA<ActiveAct>());

      await resumeApp(tester);

      expect(find.byIcon(Icons.pause), findsNothing);
      expect(latestActInUi(memId), isA<FinishedAct>());
    },
  );

  testWidgets(
    'Mem list shows a finished latest act after finish notification and resume',
    (tester) async {
      final memId = await insertMemWithActiveAct();
      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      await pumpScoped(
        tester,
        Scaffold(body: MemListWidget(scrollController)),
      );

      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(latestActInUi(memId), isA<ActiveAct>());

      await tapFinishNotification(memId);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(latestActInUi(memId), isA<ActiveAct>());

      await resumeApp(tester);

      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.pause), findsNothing);
      expect(latestActInUi(memId), isA<FinishedAct>());
    },
  );

  testWidgets(
    'Act list shows a finished act after finish notification and resume',
    (tester) async {
      final memId = await insertMemWithActiveAct();
      await pumpScoped(
        tester,
        Scaffold(body: ActList(memId, null)),
      );

      expect(actEndInUi(memId), isNull);

      await tapFinishNotification(memId);
      await tester.pumpAndSettle();

      expect(actEndInUi(memId), isNull);

      await resumeApp(tester);

      expect(actEndInUi(memId), isNotNull);
    },
  );

  testWidgets(
    'Mem detail loads a finished latest act when shown after finish notification',
    (tester) async {
      final memId = await insertMemWithActiveAct();
      await pumpScoped(tester, MemDetailPage(memId));

      expect(latestActInUi(memId), isA<ActiveAct>());

      await tapFinishNotification(memId);
      await tester.pumpAndSettle();

      expect(latestActInUi(memId), isA<ActiveAct>());

      await pumpScoped(tester, const Scaffold(body: SizedBox.shrink()));
      await pumpScoped(tester, MemDetailPage(memId));

      expect(latestActInUi(memId), isA<FinishedAct>());
    },
  );

  testWidgets(
    'Mem detail shows a finished latest act after finish notification and resume',
    (tester) async {
      final memId = await insertMemWithActiveAct();
      await pumpScoped(tester, MemDetailPage(memId));

      expect(latestActInUi(memId), isA<ActiveAct>());

      await tapFinishNotification(memId);
      await tester.pumpAndSettle();

      expect(latestActInUi(memId), isA<ActiveAct>());

      await resumeApp(tester);

      expect(latestActInUi(memId), isA<FinishedAct>());
    },
  );

  testWidgets(
    'Home shows a finished latest act when shown again after finish notification',
    (tester) async {
      final memId = await insertMemWithActiveAct();
      await pumpScoped(tester, HomeScreen());

      expect(find.byIcon(Icons.pause), findsOneWidget);

      await tapFinishNotification(memId);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(latestActInUi(memId), isA<ActiveAct>());

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: SizedBox.shrink()),
        ),
      );
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.pause), findsNothing);
      expect(latestActInUi(memId), isA<FinishedAct>());
    },
  );
}
