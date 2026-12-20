import 'dart:async';

import '../../../entity_factories.dart';
import 'helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/singleton.dart';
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
])
void main() {
  final mockMemRepository = MockMemRepository();
  final mockActQueryService = MockActQueryService();

  setUp(() {
    reset(mockMemRepository);
    reset(mockActQueryService);

    MemRepository(mock: mockMemRepository);
    Singleton.override<ActQueryService>(mockActQueryService);

    when(mockMemRepository.shipParentMemIdsWithUndoneChildren())
        .thenAnswer((_) async => <int>{});
    when(mockActQueryService.fetchByMemIds(any, any))
        .thenAnswer((_) async => <ActEntity>[]);
  });

  tearDown(() {
    Singleton.reset<ActQueryService>();
  });

  group('loadMemList', () {
    test('ships archived false and done false by default', () async {
      when(mockMemRepository.ship(
        archived: false,
        done: false,
        loadLatestAct: true,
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

    test('loadMemList writes dueAt without notification rows', () async {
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

      when(mockMemRepository.ship(
        id: anyNamed('id'),
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((_) async => [mem]);
      when(query.fetchByMemIds(any, any))
          .thenAnswer((_) async => <ActEntity>[]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      await notifier.loadMemList();

      final cached = container.read(memEntitiesProvider).single;
      expect(cached.computedDueAt?.at, dueAt);
    });

    test('refreshLatestActForMem does not bring back a removed mem', () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      final shipped = savedMem(
        id: memId,
        name: 'm',
        createdAt: fixedDate,
        updatedAt: fixedDate,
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

    test('refreshLatestActForMem does not rewrite dueAt after the mem is gone',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      final shipped = savedMem(
        id: memId,
        name: 'm',
        createdAt: fixedDate,
        updatedAt: fixedDate,
      );
      when(mockMemRepository.ship(
        id: memId,
        loadLatestAct: true,
      )).thenAnswer((_) async => [shipped]);
      when(query.fetchByMemIds(any, any))
          .thenAnswer((_) async => <ActEntity>[]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);
      container.listen(memEntitiesProvider, (_, next) {
        if (next.any((mem) => mem.id == memId)) {
          notifier.remove([memId]);
        }
      });

      await notifier.refreshLatestActForMem(memId);

      expect(container.read(memEntitiesProvider), isEmpty);
      verifyNever(query.fetchByMemIds(any, any));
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
      when(query.fetchByMemIds(any, any))
          .thenAnswer((_) async => <ActEntity>[]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      await notifier.refreshLatestActForMem(memId);

      final cached = container.read(memEntitiesProvider).single;
      expect(cached.computedDueAt?.at, dueAt);
    });

    test(
        'refreshLatestActForMem keeps the newer dueAt when an older rewrite finishes later',
        () async {
      const memId = 1;
      // 時。一日の開始
      const startHour = 0;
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

    test('refreshLatestActForMem drops a ship that finished after a newer refresh',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      // 時。終了より前なので、先の refresh が返す act は進行中のまま
      const startedHour = 8;
      // 時。開始の1時間後なので、後の refresh が返す act は終了済み
      const endedHour = 9;
      final stale = savedMem(
        id: memId,
        name: 'stale',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: ActiveAct(
          memId,
          DateAndTime(2024, 10, 1, startedHour),
        ),
      );
      final newer = savedMem(
        id: memId,
        name: 'newer',
        createdAt: fixedDate,
        updatedAt: fixedDate,
        latestAct: FinishedAct(
          memId,
          DateAndTime(2024, 10, 1, startedHour),
          DateAndTime(2024, 10, 1, endedHour),
          actKind: ActKind.finished,
        ),
      );
      final firstShip = Completer<List<MemEntity>>();
      var shipCalls = 0;
      when(mockMemRepository.ship(
        id: memId,
        loadLatestAct: true,
      )).thenAnswer((_) {
        shipCalls += 1;
        if (shipCalls == 1) return firstShip.future;
        return Future.value([newer]);
      });
      when(query.fetchByMemIds(any, any))
          .thenAnswer((_) async => <ActEntity>[]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      final first = notifier.refreshLatestActForMem(memId);
      await notifier.refreshLatestActForMem(memId);
      firstShip.complete([stale]);
      await first;

      final cached = container.read(memEntitiesProvider).single;
      expect(cached.name, 'newer');
      expect(cached.latestAct, isA<FinishedAct>());
    });

    test('loadByMemId keeps the shipped act when refresh left no cached mem',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      final shipped = savedMem(
        id: memId,
        name: 'shipped',
        createdAt: fixedDate,
        updatedAt: fixedDate,
      );
      final byIdResponse = Completer<List<MemEntity>>();
      var shipCalls = 0;
      when(mockMemRepository.ship(
        id: memId,
        loadLatestAct: true,
      )).thenAnswer((_) {
        shipCalls += 1;
        if (shipCalls == 1) return byIdResponse.future;
        return Future.value([shipped]);
      });
      when(query.fetchByMemIds(any, any))
          .thenAnswer((_) async => <ActEntity>[]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);

      final load = notifier.loadByMemId(memId);
      await notifier.refreshLatestActForMem(memId);
      notifier.remove([memId]);
      byIdResponse.complete([shipped]);
      await load;

      expect(container.read(memEntitiesProvider).single.name, 'shipped');
    });

    test('loadMemList does not write dueAt after the pending mem is gone',
        () async {
      const memId = 1;
      final fixedDate = DateTime(2024, 10, 1);
      final shipped = savedMem(
        id: memId,
        name: 'm',
        createdAt: fixedDate,
        updatedAt: fixedDate,
      );
      when(mockMemRepository.ship(
        archived: false,
        done: false,
        loadLatestAct: true,
      )).thenAnswer((_) async => [shipped]);

      final container = loadMemListTestContainer();
      addTearDown(container.dispose);
      final notifier = container.read(memEntitiesProvider.notifier);
      when(query.fetchByMemIds(any, any)).thenAnswer((_) async {
        notifier.remove([memId]);
        return <ActEntity>[];
      });

      await notifier.loadMemList(archived: false, done: false);

      expect(container.read(memEntitiesProvider), isEmpty);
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
