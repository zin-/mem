import 'dart:async';

import '../../../entity_factories.dart';
import 'helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/features/mem_notifications/mem_notification_repository.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import 'mem_list_act_service_test.mocks.dart';
import 'mems_state_test.mocks.dart';

@GenerateMocks([
  MemRepository,
  MemNotificationRepository,
])
void main() {
  final mockMemRepository = MockMemRepository();
  final mockMemNotificationRepository = MockMemNotificationRepository();
  final mockActQueryService = MockActQueryService();

  setUp(() {
    reset(mockMemRepository);
    reset(mockMemNotificationRepository);
    reset(mockActQueryService);

    MemRepository(mock: mockMemRepository);
    MemNotificationRepository(mock: mockMemNotificationRepository);
    Singleton.override<ActQueryService>(mockActQueryService);

    when(mockMemRepository.shipParentMemIdsWithUndoneChildren())
        .thenAnswer((_) async => <int>{});
    when(mockMemRepository.repeatedNotificationsByMemId(any)).thenAnswer(
      (_) async => <int, List<MemNotificationEntity>>{},
    );
    when(mockActQueryService.fetchByMemIds(any, any))
        .thenAnswer((_) async => <ActEntity>[]);
  });

  tearDown(() {
    Singleton.reset<ActQueryService>();
  });

  group('loadRepeatedNotifications', () {
    test(
        'ships a missing id and upserts that mem, and does not query when notifications are already loaded',
        () async {
      const loadedId = 1;
      const missingId = 2;
      final fixedDate = DateTime(2024, 10, 1);
      final loadedNotification = repeatAtHourNotificationEntity(
        id: 1,
        memId: loadedId,
        hour: 8,
        fixedDate: fixedDate,
      );
      final loaded = savedMem(
        id: loadedId,
        name: 'loaded',
        createdAt: fixedDate,
        updatedAt: fixedDate,
      ).updatedWith(
        repeatedNotifications: () => [loadedNotification],
      );
      final shipped = savedMem(
        id: missingId,
        name: 'shipped',
        createdAt: fixedDate,
        updatedAt: fixedDate,
      ).updatedWith(
        repeatedNotifications: () => const <MemNotificationEntity>[],
      );

      when(mockMemRepository.ship(
        id: missingId,
        loadLatestAct: true,
      )).thenAnswer((_) async => [shipped]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);
      notifier.upsert([loaded]);

      await notifier.loadRepeatedNotifications([loadedId, missingId]);

      final byId = {
        for (final mem in container.read(memEntitiesProvider)) mem.id: mem,
      };
      expect(byId[loadedId]!.repeatedNotifications, [loadedNotification]);
      expect(byId[missingId]!.name, 'shipped');
      expect(byId[missingId]!.repeatedNotifications, isEmpty);
      verify(mockMemRepository.ship(
        id: missingId,
        loadLatestAct: true,
      )).called(1);
      verifyNever(mockMemRepository.ship(
        id: loadedId,
        loadLatestAct: anyNamed('loadLatestAct'),
      ));
      verifyNever(mockMemRepository.repeatedNotificationsByMemId(any));
    });

    test(
        'loads notifications only for mems that do not have them, and uses an empty list when no row exists',
        () async {
      const noRowId = 1;
      const withRowId = 2;
      const loadedId = 3;
      final fixedDate = DateTime(2024, 10, 1);
      final row = repeatAtHourNotificationEntity(
        id: 2,
        memId: withRowId,
        hour: 8,
        fixedDate: fixedDate,
      );
      final loadedNotification = repeatAtHourNotificationEntity(
        id: 3,
        memId: loadedId,
        hour: 8,
        fixedDate: fixedDate,
      );

      when(mockMemRepository.repeatedNotificationsByMemId(any))
          .thenAnswer((_) async => {
                withRowId: [row]
              });

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);
      notifier.upsert([
        savedMem(
          id: noRowId,
          name: 'no row',
          createdAt: fixedDate,
          updatedAt: fixedDate,
        ),
        savedMem(
          id: withRowId,
          name: 'with row',
          createdAt: fixedDate,
          updatedAt: fixedDate,
        ),
        savedMem(
          id: loadedId,
          name: 'loaded',
          createdAt: fixedDate,
          updatedAt: fixedDate,
        ).updatedWith(
          repeatedNotifications: () => [loadedNotification],
        ),
      ]);

      await notifier.loadRepeatedNotifications([noRowId, withRowId, loadedId]);

      final captured = verify(
        mockMemRepository.repeatedNotificationsByMemId(captureAny),
      ).captured.single as Iterable<int>;
      expect(captured.toSet(), {noRowId, withRowId});
      final byId = {
        for (final mem in container.read(memEntitiesProvider)) mem.id: mem,
      };
      expect(byId[noRowId]!.repeatedNotifications, isEmpty);
      expect(byId[withRowId]!.repeatedNotifications, [row]);
      expect(byId[loadedId]!.repeatedNotifications, [loadedNotification]);
      verifyNever(mockMemRepository.ship(
        id: anyNamed('id'),
        loadLatestAct: anyNamed('loadLatestAct'),
      ));
      verifyNever(mockMemNotificationRepository.ship(
        memId: anyNamed('memId'),
        memIdsIn: anyNamed('memIdsIn'),
      ));
    });

    test('skips an id that does not ship', () async {
      const missingId = 2;
      when(mockMemRepository.ship(
        id: missingId,
        loadLatestAct: true,
      )).thenAnswer((_) async => []);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      await notifier.loadRepeatedNotifications([missingId]);

      expect(container.read(memEntitiesProvider), isEmpty);
      verify(mockMemRepository.ship(
        id: missingId,
        loadLatestAct: true,
      )).called(1);
      verifyNever(mockMemRepository.repeatedNotificationsByMemId(any));
    });
  });

  group('loadMemList', () {
    test('ships archived false and done false by default', () async {
      when(mockMemRepository.ship(
        archived: false,
        done: false,
        loadLatestAct: true,
      )).thenAnswer((_) async => []);
      when(mockMemNotificationRepository.ship(
        memId: anyNamed('memId'),
        memIdsIn: anyNamed('memIdsIn'),
      )).thenAnswer((_) async => []);

      final container = ProviderContainer(
        overrides: [
          memEntitiesProvider.overrideWith(() => FakeMemEntities()),
          preferenceProvider(startOfDayKey)
              .overrideWith(() => FakeStartOfDayPreference()),
        ],
      );
      addTearDown(container.dispose);

      container.listen(memListProvider, (_, __) {});
      await container.read(loadMemListProvider.future);

      verify(mockMemRepository.ship(
        archived: false,
        done: false,
        loadLatestAct: true,
      )).called(1);
    });

    test('ships without archived or done while search is open', () async {
      when(mockMemRepository.ship(
        archived: false,
        done: false,
        loadLatestAct: true,
      )).thenAnswer((_) async => []);
      when(mockMemRepository.ship(
        loadLatestAct: true,
      )).thenAnswer((_) async => []);
      when(mockMemNotificationRepository.ship(
        memId: anyNamed('memId'),
        memIdsIn: anyNamed('memIdsIn'),
      )).thenAnswer((_) async => []);

      final container = ProviderContainer(
        overrides: [
          memEntitiesProvider.overrideWith(() => FakeMemEntities()),
          preferenceProvider(startOfDayKey)
              .overrideWith(() => FakeStartOfDayPreference()),
        ],
      );
      addTearDown(container.dispose);

      container.listen(memListProvider, (_, __) {});
      await container.read(loadMemListProvider.future);

      verify(mockMemRepository.ship(
        archived: false,
        done: false,
        loadLatestAct: true,
      )).called(1);

      container.read(searchTextProvider.notifier).updatedBy('');
      await container.pump();
      await container.read(loadMemListProvider.future);

      container.read(searchTextProvider.notifier).updatedBy('Alp');
      await container.pump();
      await container.read(loadMemListProvider.future);

      verify(mockMemRepository.ship(
        loadLatestAct: true,
      )).called(1);

      container.read(searchTextProvider.notifier).updatedBy(null);
      await container.pump();
      await container.read(loadMemListProvider.future);

      verify(mockMemRepository.ship(
        archived: false,
        done: false,
        loadLatestAct: true,
      )).called(1);
    });

    test('does not call MemNotificationRepository.ship', () async {
      final fixedDate = DateTime(2024, 10, 1);
      final notificationA = repeatAtHourNotificationEntity(
        id: 1,
        memId: 1,
        hour: 8,
        fixedDate: fixedDate,
      );
      final notificationB = repeatAtHourNotificationEntity(
        id: 2,
        memId: 2,
        hour: 8,
        fixedDate: fixedDate,
      );
      final memA = savedMem(
        id: 1,
        name: 'Mem A',
        createdAt: fixedDate,
        updatedAt: fixedDate,
      ).updatedWith(
        repeatedNotifications: () => [notificationA],
      );
      final memB = savedMem(
        id: 2,
        name: 'Mem B',
        createdAt: fixedDate,
        updatedAt: fixedDate,
      ).updatedWith(
        repeatedNotifications: () => [notificationB],
      );

      when(mockMemRepository.ship(
        id: anyNamed('id'),
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((_) async => [memA, memB]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);

      await container.read(memEntitiesProvider.notifier).loadMemList();

      verifyNever(mockMemNotificationRepository.ship(
        memId: anyNamed('memId'),
        memIdsIn: anyNamed('memIdsIn'),
      ));
      verifyNever(mockMemRepository.repeatedNotificationsByMemId(any));
      final byId = {
        for (final mem in container.read(memEntitiesProvider)) mem.id: mem,
      };
      expect(byId[1]!.repeatedNotifications, [notificationA]);
      expect(byId[2]!.repeatedNotifications, [notificationB]);
    });

    test('ships the given archived and done, and keeps rows that were absent',
        () async {
      final fixedDate = DateTime(2024, 10, 1);
      final active = savedMem(
        id: 1,
        name: 'active',
        createdAt: fixedDate,
        updatedAt: fixedDate,
      );
      final archived = savedMem(
        id: 2,
        name: 'archived',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        archivedAt: fixedDate,
      );
      final renamed = savedMem(
        id: 2,
        name: 'renamed',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        archivedAt: fixedDate,
      );

      when(mockMemRepository.ship(
        archived: false,
        done: false,
        loadLatestAct: true,
      )).thenAnswer((_) async => [active]);
      when(mockMemRepository.ship(
        archived: true,
        done: false,
        loadLatestAct: true,
      )).thenAnswer((_) async => [renamed]);
      when(mockMemNotificationRepository.ship(
        memId: anyNamed('memId'),
        memIdsIn: anyNamed('memIdsIn'),
      )).thenAnswer((_) async => []);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);
      notifier.upsert([archived]);

      await notifier.loadMemList(archived: false, done: false);

      expect(
        container.read(memEntitiesProvider).map((mem) => mem.id).toSet(),
        {active.id, archived.id},
      );

      await notifier.loadMemList(archived: true, done: false);

      expect(
        container.read(memEntitiesProvider).map((mem) => mem.name).toSet(),
        {'active', 'renamed'},
      );
      verify(mockMemRepository.ship(
        archived: false,
        done: false,
        loadLatestAct: true,
      )).called(1);
      verify(mockMemRepository.ship(
        archived: true,
        done: false,
        loadLatestAct: true,
      )).called(1);
    });

    test('ships without archived or done when filters are omitted', () async {
      when(mockMemRepository.ship(
        loadLatestAct: true,
      )).thenAnswer((_) async => []);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);

      await container.read(memEntitiesProvider.notifier).loadMemList();

      verify(mockMemRepository.ship(
        loadLatestAct: true,
      )).called(1);
    });

    test('upserts a response that finishes after a newer call', () async {
      final fixedDate = DateTime(2024, 10, 1);
      final active = savedMem(
        id: 1,
        name: 'active',
        createdAt: fixedDate,
        updatedAt: fixedDate,
      );
      final archived = savedMem(
        id: 2,
        name: 'archived',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        archivedAt: fixedDate,
      );
      final activeResponse = Completer<List<MemEntity>>();
      final archivedResponse = Completer<List<MemEntity>>();

      when(mockMemRepository.ship(
        id: anyNamed('id'),
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((invocation) {
        final archivedFilter = invocation.namedArguments[#archived] as bool?;
        return archivedFilter == true
            ? archivedResponse.future
            : activeResponse.future;
      });
      when(mockMemNotificationRepository.ship(
        memId: anyNamed('memId'),
        memIdsIn: anyNamed('memIdsIn'),
      )).thenAnswer((_) async => []);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      final activeCall = notifier.loadMemList(archived: false, done: false);
      final archivedCall = notifier.loadMemList(archived: true, done: false);

      archivedResponse.complete([archived]);
      await archivedCall;
      activeResponse.complete([active]);
      await activeCall;

      expect(
        container.read(memEntitiesProvider).map((mem) => mem.id).toSet(),
        {active.id, archived.id},
      );
    });

    test('keeps a newer latestAct when an earlier loadMemList returns later',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      // 時。終了より前なので、一覧が返す act は進行中のまま
      final startedHour = 8;
      // 時。開始の1時間後なので、refresh が返す act は終了済み
      final endedHour = 9;
      final active = ActiveAct(
        memId,
        DateAndTime(2024, 10, 1, startedHour),
      );
      final finished = FinishedAct(
        memId,
        DateAndTime(2024, 10, 1, startedHour),
        DateAndTime(2024, 10, 1, endedHour),
        actKind: ActKind.finished,
      );
      final stale = savedMem(
        id: memId,
        name: 'renamed',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: active,
      );
      final refreshed = savedMem(
        id: memId,
        name: 'original',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: finished,
      );
      final listResponse = Completer<List<MemEntity>>();

      when(mockMemRepository.ship(
        id: anyNamed('id'),
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((invocation) {
        final id = invocation.namedArguments[#id] as int?;
        if (id == memId) return Future.value([refreshed]);
        return listResponse.future;
      });
      when(mockMemNotificationRepository.ship(
        memId: anyNamed('memId'),
        memIdsIn: anyNamed('memIdsIn'),
      )).thenAnswer((_) async => []);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      final listCall = notifier.loadMemList(archived: false, done: false);
      await notifier.refreshLatestActForMem(memId);
      listResponse.complete([stale]);
      await listCall;

      final cached = container.read(memEntitiesProvider).single;
      expect(cached.name, 'renamed');
      expect(cached.latestAct, isA<FinishedAct>());
    });

    test('uses the shipped latestAct when loadMemList starts after refresh',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      // 時。終了より前なので、refresh が返す act はこの時刻に始まっている
      final startedHour = 8;
      // 時。開始の1時間後なので、refresh が返す act は終了済み
      final endedHour = 9;
      // 時。終了の1時間後なので、その後の一覧が返す act は再開している
      final restartedHour = 10;
      final finished = FinishedAct(
        memId,
        DateAndTime(2024, 10, 1, startedHour),
        DateAndTime(2024, 10, 1, endedHour),
        actKind: ActKind.finished,
      );
      final restarted = ActiveAct(
        memId,
        DateAndTime(2024, 10, 1, restartedHour),
      );
      final refreshed = savedMem(
        id: memId,
        name: 'original',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: finished,
      );
      final reloaded = savedMem(
        id: memId,
        name: 'renamed',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: restarted,
      );
      final listResponse = Completer<List<MemEntity>>();

      when(mockMemRepository.ship(
        id: anyNamed('id'),
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((invocation) {
        final id = invocation.namedArguments[#id] as int?;
        if (id == memId) return Future.value([refreshed]);
        return listResponse.future;
      });
      when(mockMemNotificationRepository.ship(
        memId: anyNamed('memId'),
        memIdsIn: anyNamed('memIdsIn'),
      )).thenAnswer((_) async => []);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      await notifier.refreshLatestActForMem(memId);
      final listCall = notifier.loadMemList(archived: false, done: false);
      listResponse.complete([reloaded]);
      await listCall;

      final cached = container.read(memEntitiesProvider).single;
      expect(cached.name, 'renamed');
      expect(cached.latestAct, isA<ActiveAct>());
    });
  });

  group('loadByMemId', () {
    test('keeps a newer latestAct when an earlier loadByMemId returns later',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      // 時。終了より前なので、先に始まった load が返す act は進行中のまま
      final startedHour = 8;
      // 時。開始の1時間後なので、refresh が返す act は終了済み
      final endedHour = 9;
      final active = ActiveAct(
        memId,
        DateAndTime(2024, 10, 1, startedHour),
      );
      final finished = FinishedAct(
        memId,
        DateAndTime(2024, 10, 1, startedHour),
        DateAndTime(2024, 10, 1, endedHour),
        actKind: ActKind.finished,
      );
      final stale = savedMem(
        id: memId,
        name: 'renamed',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: active,
      );
      final refreshed = savedMem(
        id: memId,
        name: 'original',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: finished,
      );
      final byIdResponse = Completer<List<MemEntity>>();
      var idShipCount = 0;

      when(mockMemRepository.ship(
        id: anyNamed('id'),
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((invocation) {
        final id = invocation.namedArguments[#id] as int?;
        if (id != memId) return Future.value(<MemEntity>[]);
        idShipCount += 1;
        // loadByMemId が先に ship する。その次が refresh
        if (idShipCount == 1) return byIdResponse.future;
        return Future.value([refreshed]);
      });

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      final byIdCall = notifier.loadByMemId(memId);
      await notifier.refreshLatestActForMem(memId);
      byIdResponse.complete([stale]);
      await byIdCall;

      final cached = container.read(memEntitiesProvider).single;
      expect(cached.name, 'renamed');
      expect(cached.latestAct, isA<FinishedAct>());
    });

    test('uses the shipped latestAct when loadByMemId starts after refresh',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      // 時。終了より前なので、refresh が返す act はこの時刻に始まっている
      final startedHour = 8;
      // 時。開始の1時間後なので、refresh が返す act は終了済み
      final endedHour = 9;
      // 時。終了の1時間後なので、その後の load が返す act は再開している
      final restartedHour = 10;
      final finished = FinishedAct(
        memId,
        DateAndTime(2024, 10, 1, startedHour),
        DateAndTime(2024, 10, 1, endedHour),
        actKind: ActKind.finished,
      );
      final restarted = ActiveAct(
        memId,
        DateAndTime(2024, 10, 1, restartedHour),
      );
      final refreshed = savedMem(
        id: memId,
        name: 'original',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: finished,
      );
      final reloaded = savedMem(
        id: memId,
        name: 'renamed',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: restarted,
      );
      final byIdResponse = Completer<List<MemEntity>>();
      var idShipCount = 0;

      when(mockMemRepository.ship(
        id: anyNamed('id'),
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((invocation) {
        final id = invocation.namedArguments[#id] as int?;
        if (id != memId) return Future.value(<MemEntity>[]);
        idShipCount += 1;
        // refresh が先に ship する。その次が loadByMemId
        if (idShipCount == 1) return Future.value([refreshed]);
        return byIdResponse.future;
      });

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      await notifier.refreshLatestActForMem(memId);
      final byIdCall = notifier.loadByMemId(memId);
      byIdResponse.complete([reloaded]);
      await byIdCall;

      final cached = container.read(memEntitiesProvider).single;
      expect(cached.name, 'renamed');
      expect(cached.latestAct, isA<ActiveAct>());
    });
  });

  group('loadDetail', () {
    setUp(() {
      when(mockMemRepository.shipParentByMemId(any))
          .thenAnswer((_) async => null);
      when(mockMemRepository.shipChildrenByParentMemId(any))
          .thenAnswer((_) async => []);
    });

    test('keeps a newer latestAct when an earlier loadDetail returns later',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      // 時。終了より前なので、先に始まった load が返す act は進行中のまま
      final startedHour = 8;
      // 時。開始の1時間後なので、refresh が返す act は終了済み
      final endedHour = 9;
      final active = ActiveAct(
        memId,
        DateAndTime(2024, 10, 1, startedHour),
      );
      final finished = FinishedAct(
        memId,
        DateAndTime(2024, 10, 1, startedHour),
        DateAndTime(2024, 10, 1, endedHour),
        actKind: ActKind.finished,
      );
      final stale = savedMem(
        id: memId,
        name: 'renamed',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: active,
      );
      final refreshed = savedMem(
        id: memId,
        name: 'original',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: finished,
      );
      final detailResponse = Completer<List<MemEntity>>();
      var idShipCount = 0;

      when(mockMemRepository.ship(
        id: anyNamed('id'),
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((invocation) {
        final id = invocation.namedArguments[#id] as int?;
        if (id != memId) return Future.value(<MemEntity>[]);
        idShipCount += 1;
        // loadDetail が先に ship する。その次が refresh
        if (idShipCount == 1) return detailResponse.future;
        return Future.value([refreshed]);
      });

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      final detailCall = notifier.loadDetail(memId);
      await notifier.refreshLatestActForMem(memId);
      detailResponse.complete([stale]);
      await detailCall;

      final cached = container.read(memEntitiesProvider).single;
      // act 以外は後から届いた詳細の値。親の取得済みもここに含まれる
      expect(cached.name, 'renamed');
      expect(cached.parentsLoaded, isTrue);
      expect(cached.latestAct, isA<FinishedAct>());
    });

    test('uses the shipped latestAct when loadDetail starts after refresh',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      // 時。終了より前なので、refresh が返す act はこの時刻に始まっている
      final startedHour = 8;
      // 時。開始の1時間後なので、refresh が返す act は終了済み
      final endedHour = 9;
      // 時。終了の1時間後なので、その後の load が返す act は再開している
      final restartedHour = 10;
      final finished = FinishedAct(
        memId,
        DateAndTime(2024, 10, 1, startedHour),
        DateAndTime(2024, 10, 1, endedHour),
        actKind: ActKind.finished,
      );
      final restarted = ActiveAct(
        memId,
        DateAndTime(2024, 10, 1, restartedHour),
      );
      final refreshed = savedMem(
        id: memId,
        name: 'original',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: finished,
      );
      final reloaded = savedMem(
        id: memId,
        name: 'renamed',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: restarted,
      );
      final detailResponse = Completer<List<MemEntity>>();
      var idShipCount = 0;

      when(mockMemRepository.ship(
        id: anyNamed('id'),
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((invocation) {
        final id = invocation.namedArguments[#id] as int?;
        if (id != memId) return Future.value(<MemEntity>[]);
        idShipCount += 1;
        // refresh が先に ship する。その次が loadDetail
        if (idShipCount == 1) return Future.value([refreshed]);
        return detailResponse.future;
      });

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      await notifier.refreshLatestActForMem(memId);
      final detailCall = notifier.loadDetail(memId);
      detailResponse.complete([reloaded]);
      await detailCall;

      final cached = container.read(memEntitiesProvider).single;
      expect(cached.name, 'renamed');
      expect(cached.parentsLoaded, isTrue);
      expect(cached.latestAct, isA<ActiveAct>());
    });
  });

  group('dueAt while counts load', () {
    late MockActQueryService query;

    setUp(() {
      query = MockActQueryService();
      Singleton.override<ActQueryService>(query);
    });

    tearDown(Singleton.reset<ActQueryService>);

    test('loadMemList writes dueAt before notification rows are loaded',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      final now = DateTime.now();
      // 時。一日の開始より後なので、期間の終わりが期限になる
      const dueHour = 18;
      final dueAt = DateTime(now.year, now.month, now.day, dueHour);
      final mem = savedMem(
        id: memId,
        name: 'period',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        notifyOn: DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 1)),
        endOn: dueAt,
        endAt: dueAt,
      );
      final notifications =
          Completer<Map<int, List<MemNotificationEntity>>>();
      // 秒。通知の取得が終わらないあいだに期限が載ることを待つ上限
      const waitSeconds = 1;
      // ミリ秒。期限の計算待ちを短く区切る
      const pollMs = 10;

      when(mockMemRepository.ship(
        id: anyNamed('id'),
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((_) async => [mem]);
      when(mockMemRepository.repeatedNotificationsByMemId(any))
          .thenAnswer((_) => notifications.future);
      when(query.fetchByMemIds(any, any)).thenAnswer((_) async => <ActEntity>[]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      addTearDown(() {
        if (!notifications.isCompleted) notifications.complete({});
      });
      final notifier = container.read(memEntitiesProvider.notifier);
      final loadCall = notifier.loadMemList();

      final deadline = DateTime.now().add(const Duration(seconds: waitSeconds));
      while (true) {
        final cached = container.read(memEntitiesProvider);
        if (cached.isNotEmpty && cached.single.dueAt.isComputed) break;
        if (DateTime.now().isAfter(deadline)) break;
        await Future<void>.delayed(const Duration(milliseconds: pollMs));
      }

      final cached = container.read(memEntitiesProvider).single;
      expect(cached.repeatedNotifications, isNull);
      expect(cached.computedDueAt?.at, dueAt);

      notifications.complete({});
      await loadCall;
    });

    test('loadRepeatedNotifications does not bring back a removed mem',
        () async {
      const memId = 1;
      // 時。通知があれば期限の集計に入る。このテストは時刻そのものを見ない
      const notifyHour = 9;
      final fixedDate = DateTime(2024, 10, 1);
      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);
      notifier.upsert([
        savedMem(
          id: memId,
          name: 'm',
          createdAt: fixedDate,
          updatedAt: fixedDate,
        ).updatedWith(
          repeatedNotifications: () => [
            repeatAtHourNotificationEntity(
              id: 1,
              memId: memId,
              hour: notifyHour,
              fixedDate: fixedDate,
            ),
          ],
        ),
      ]);
      when(query.fetchByMemIds(any, any)).thenAnswer((_) async {
        notifier.remove([memId]);
        return <ActEntity>[];
      });

      await notifier.loadRepeatedNotifications([memId]);

      expect(container.read(memEntitiesProvider), isEmpty);
    });

    test('refreshLatestActForMem does not bring back a removed mem', () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      final shipped = savedMem(
        id: memId,
        name: 'm',
        createdAt: fixedDate,
        updatedAt: fixedDate,
      ).updatedWith(
        repeatedNotifications: () => const <MemNotificationEntity>[],
      );
      when(mockMemRepository.ship(
        id: memId,
        loadLatestAct: true,
      )).thenAnswer((_) async => [shipped]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);
      when(query.fetchByMemIds(any, any)).thenAnswer((_) async {
        notifier.remove([memId]);
        return <ActEntity>[];
      });

      await notifier.refreshLatestActForMem(memId);

      expect(container.read(memEntitiesProvider), isEmpty);
    });

    test('refreshLatestActForMem writes dueAt without notification rows',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      final now = DateTime.now();
      // 時。一日の開始より後なので、期間の終わりが期限になる
      const dueHour = 18;
      final dueAt = DateTime(now.year, now.month, now.day, dueHour);
      final shipped = savedMem(
        id: memId,
        name: 'period',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        notifyOn: DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 1)),
        endOn: dueAt,
        endAt: dueAt,
      );
      when(mockMemRepository.ship(
        id: memId,
        loadLatestAct: true,
      )).thenAnswer((_) async => [shipped]);
      when(query.fetchByMemIds(any, any)).thenAnswer((_) async => <ActEntity>[]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      await notifier.refreshLatestActForMem(memId);

      final cached = container.read(memEntitiesProvider).single;
      expect(cached.repeatedNotifications, isNull);
      expect(cached.computedDueAt?.at, dueAt);
    });

    test(
        'refreshLatestActForMem keeps the newer dueAt when an older rewrite finishes later',
        () async {
      const memId = 1;
      // 時。一日の開始。9:00 の通知は同じ日の見出しになる
      const startHour = 0;
      // 時。一日の開始より後。未達はこの時刻、達成すると翌日の同じ時刻
      const notifyHour = 9;
      // 回。0 では未達のまま今日、この回数で達成になり翌日になる
      const dailyTargetCount = 2;
      // 時。今日の開始より後。基準の act があると、達成した期限は翌日になる
      const anchorHour = 12;
      // 時。開始の1時間後なので、終了済みになる
      const anchorEndHour = 13;
      final fixedDate = DateTime(2024, 10, 1);
      final today = DateTime.now();
      final startOfDay = const TimeOfDay(hour: startHour, minute: 0);
      final shipped = savedMem(
        id: memId,
        name: 'daily',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: FinishedAct(
          memId,
          DateAndTime(today.year, today.month, today.day, anchorHour),
          DateAndTime(today.year, today.month, today.day, anchorEndHour),
          actKind: ActKind.finished,
        ),
      ).updatedWith(
        rates: () => [
          Rate(
            type: TargetType.equalTo,
            periodUnitCount: minimumNaturalAmount,
            unit: TargetUnit.count,
            amount: dailyTargetCount,
            periodUnit: PeriodUnit.day,
          ),
        ],
        repeatedNotifications: () => [
          repeatAtHourNotificationEntity(
            id: 1,
            memId: memId,
            hour: notifyHour,
            fixedDate: fixedDate,
          ),
        ],
      );
      when(mockMemRepository.ship(
        id: memId,
        loadLatestAct: true,
      )).thenAnswer((_) async => [shipped]);

      ActEntity finishedAt(int id, int minute) {
        final at = DateAndTime(
          today.year,
          today.month,
          today.day,
          anchorHour,
          minute,
        );
        return ActEntity(
          memId,
          at,
          at,
          null,
          id,
          today,
          null,
          null,
          actKind: ActKind.finished,
        );
      }

      var calls = 0;
      final container = loadMemListTestContainer(startOfDay: startOfDay);
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);
      when(query.fetchByMemIds(any, any)).thenAnswer((_) async {
        calls += 1;
        if (calls == 1) {
          await notifier.refreshLatestActForMem(memId);
          return <ActEntity>[];
        }
        return [
          for (var i = 0; i < dailyTargetCount; i++) finishedAt(i + 1, i),
        ];
      });

      await notifier.refreshLatestActForMem(memId);

      final startOfToday = DateTimeExt.startOfToday(startOfDay);
      final reachedActs = [
        for (var i = 0; i < dailyTargetCount; i++)
          finishedAt(i + 1, i).toDomain(),
      ];
      final reached = shipped.dueAtFor(
        startOfToday,
        acts: reachedActs,
      );
      final missed = shipped.dueAtFor(startOfToday);
      final cached = container.read(memEntitiesProvider).single;
      expect(reached?.at, isNot(missed?.at));
      expect(cached.computedDueAt?.at, reached?.at);
    });
  });

  test('reading memEntitiesProvider does not ship', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    container.read(memEntitiesProvider);
    await Future<void>.delayed(Duration.zero);

    verifyNever(mockMemRepository.ship(
      id: anyNamed('id'),
      archived: anyNamed('archived'),
      done: anyNamed('done'),
      offset: anyNamed('offset'),
      limit: anyNamed('limit'),
      loadLatestAct: anyNamed('loadLatestAct'),
    ));
  });
}
