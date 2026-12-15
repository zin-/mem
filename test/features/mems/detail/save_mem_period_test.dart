import '../../../entity_factories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mem_items/mem_item.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification_repository.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';
import 'package:mem/features/mem_preposts/mem_prepost_state.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/features/mems/detail/actions.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/framework/view/list_value_state_notifier.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_states.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import 'save_mem_period_test.mocks.dart';

class _FakeMemEntities extends MemEntities {
  final Iterable<MemEntity> _initial;

  _FakeMemEntities(this._initial);

  @override
  Iterable<MemEntity> build() => _initial;
}

class _FakeTargetState extends TargetState {
  @override
  Future<RateEditing> build(int? memId) async => RateEditing.initial();
}

class _FakeMemPrePostEntitiesByMemId extends MemPrePostEntitiesByMemId {
  final Iterable<MemPrePostEntityV1> _entities;

  _FakeMemPrePostEntitiesByMemId(this._entities);

  @override
  Future<Iterable<MemPrePostEntityV1>> build(int? memId) async => _entities;
}

MemEntity _savedMemEntityWithPeriod(
  int id,
  String name,
  DateAndTimePeriod period,
) =>
    MemEntity(
      id,
      name,
      null,
      period,
      null,
      DateTime(2024, 6, 1),
      DateTime(2024, 6, 1),
      null,
      target: null,
    );

SavedMemItemEntityV1 _savedMemItem({
  required int id,
  required int memId,
  required String value,
}) {
  final now = DateTime(2024, 6, 1);
  return SavedMemItemEntityV1.fromEntityV2(
    MemItemEntity(
      memId,
      MemItemType.memo,
      value,
      id,
      now,
      now,
      null,
    ),
  );
}

SavedMemNotificationEntityV1 _savedNotification({
  required int id,
  required int memId,
  required MemNotificationType type,
  int? timeOfDaySeconds,
}) {
  final now = DateTime(2024, 6, 1);
  return savedMemNotification(
    id: id,
    memId: memId,
    type: type,
    timeOfDaySeconds: timeOfDaySeconds,
    message: type.name,
    createdAt: now,
    updatedAt: now,
  );
}

@GenerateMocks([
  MemClient,
  MemRepository,
  MemNotificationRepository,
  TargetRepository,
])
void main() {
  final mockMemClient = MockMemClient();
  final mockMemRepository = MockMemRepository();
  final mockMemNotificationRepository = MockMemNotificationRepository();
  final mockTargetRepository = MockTargetRepository();

  setUp(() {
    reset(mockMemClient);
    reset(mockMemRepository);
    reset(mockMemNotificationRepository);
    reset(mockTargetRepository);

    MemClient(mock: mockMemClient);
    MemRepository(mock: mockMemRepository);
    MemNotificationRepository(mock: mockMemNotificationRepository);

    when(mockMemNotificationRepository.ship(
      memId: anyNamed('memId'),
      memIdsIn: anyNamed('memIdsIn'),
    )).thenAnswer((_) async => []);
    when(mockMemRepository.replace(
      any,
      receivingItems: anyNamed('receivingItems'),
      receivingNotifications: anyNamed('receivingNotifications'),
    )).thenAnswer(
      (invocation) async => invocation.positionalArguments[0] as MemEntity,
    );
    when(mockMemRepository.shipParentMemIdsWithUndoneChildren())
        .thenAnswer((_) async => <int>{});
  });

  tearDown(() {
    MemClient.resetSingleton();
  });

  ProviderContainer containerForMem(
    int memId,
    MemEntity mem, {
    List<MemNotificationEntityV1>? notifications,
  }) {
    return ProviderContainer(
      overrides: [
        memEntitiesProvider.overrideWith(() => _FakeMemEntities([mem])),
        if (notifications != null)
          memNotificationsProvider.overrideWith(
            (ref) =>
                ListValueStateNotifier<MemNotificationEntityV1>(notifications),
          ),
        targetStateProvider(memId).overrideWith(() => _FakeTargetState()),
        memPrePostEntitiesByMemIdProvider(memId).overrideWith(
          () => _FakeMemPrePostEntitiesByMemId([]),
        ),
      ],
    );
  }

  test('refreshes parent ids with undone children after save', () async {
    const memId = 1;
    final mem = savedMem(id: memId, name: 'Test mem');
    when(mockMemRepository.shipParentMemIdsWithUndoneChildren())
        .thenAnswer((_) async => {memId});
    when(mockMemClient.save(
      any,
      any,
      any,
      any,
      any,
      rates: anyNamed('rates'),
    )).thenAnswer((_) async => (
          (
            <MemItemEntityV1>[],
            null,
            null,
            null,
            mem,
          ),
          null,
        ));

    final container = containerForMem(memId, mem);
    addTearDown(container.dispose);

    expect(container.read(parentMemIdsWithUndoneChildrenProvider), isEmpty);

    await container.read(saveMem(memId));

    expect(container.read(parentMemIdsWithUndoneChildrenProvider), {memId});
  });

  group('saveMem period', () {
    test('passes edited period with time to MemClient.save', () async {
      const memId = 1;
      final mem = savedMem(
        id: memId,
        name: 'Test mem',
        notifyOn: DateTime(2024, 6, 1),
        notifyAt: DateTime(2024, 6, 1, 10, 0),
        endOn: DateTime(2024, 6, 2),
      );
      final container = containerForMem(memId, mem);
      addTearDown(container.dispose);

      final editedPeriod = DateAndTimePeriod(
        start: DateAndTime(2024, 6, 1, 14, 30),
        end: DateAndTime(2024, 6, 2),
      );

      container.read(editingMemByMemIdProvider(memId).notifier).updatedBy(
            container.read(editingMemByMemIdProvider(memId)).updatedWith(
                  (m) => Mem(m.id, m.name, m.doneAt, editedPeriod),
                ),
          );

      when(mockMemClient.save(
        any,
        any,
        any,
        any,
        any,
        rates: anyNamed('rates'),
      )).thenAnswer((_) async {
        return (
          (
            <MemItemEntityV1>[],
            null,
            null,
            null,
            _savedMemEntityWithPeriod(memId, mem.name, editedPeriod),
          ),
          null,
        );
      });

      await container.read(saveMem(memId));

      final capturedMem = verify(mockMemClient.save(
        captureAny,
        any,
        any,
        any,
        any,
        rates: anyNamed('rates'),
      )).captured.single as MemViewData;

      expect(capturedMem.value.period?.start?.hour, 14);
      expect(capturedMem.value.period?.start?.minute, 30);
      expect(capturedMem.value.period?.start?.isAllDay, isFalse);
    });

    test('syncs editingMem from saved result after saving existing mem',
        () async {
      const memId = 1;
      final mem = savedMem(
        id: memId,
        name: 'Test mem',
        notifyOn: DateTime(2024, 6, 1),
        notifyAt: DateTime(2024, 6, 1, 10, 0),
        endOn: DateTime(2024, 6, 2),
      );
      final container = containerForMem(memId, mem);
      addTearDown(container.dispose);

      final savedPeriod = DateAndTimePeriod(
        start: DateAndTime(2024, 6, 1, 14, 30),
        end: DateAndTime(2024, 6, 2),
      );
      final savedEntity =
          _savedMemEntityWithPeriod(memId, mem.name, savedPeriod);

      when(mockMemClient.save(
        any,
        any,
        any,
        any,
        any,
        rates: anyNamed('rates'),
      )).thenAnswer((_) async => (
            (
              <MemItemEntityV1>[],
              null,
              null,
              null,
              savedEntity,
            ),
            null,
          ));

      await container.read(saveMem(memId));

      final editingMem = container.read(editingMemByMemIdProvider(memId));

      expect(editingMem.value.period?.start?.hour, 14);
      expect(editingMem.value.period?.start?.minute, 30);
      expect(editingMem.value.period?.start?.isAllDay, isFalse);
    });
  });

  group('saveMem items', () {
    test('replaces open item draft with saved result', () async {
      const memId = 1;
      final cached = _savedMemItem(id: 10, memId: memId, value: 'cached');
      final mem = savedMem(id: memId, name: 'Test mem').updatedWith(
        items: () => [cached.toEntityV2()],
      );
      final container = containerForMem(memId, mem);
      addTearDown(container.dispose);

      final sub = container.listen(memItemsByMemIdProvider(memId), (_, __) {});
      addTearDown(sub.close);

      container.read(memItemsByMemIdProvider(memId).notifier).updatedBy([
        MemItemEntityV1(MemItem(memId, MemItemType.memo, 'edited')),
      ]);

      final saved = _savedMemItem(id: 99, memId: memId, value: 'edited');
      when(mockMemClient.save(
        any,
        any,
        any,
        any,
        any,
        rates: anyNamed('rates'),
      )).thenAnswer((_) async => (
            (
              <MemItemEntityV1>[saved],
              null,
              null,
              null,
              mem.updatedWith(items: () => [saved.toEntityV2()]),
            ),
            null,
          ));

      await container.read(saveMem(memId));

      expect(
        container.read(memEntitiesProvider).single.items!.single.value,
        'edited',
      );
      final draft = container.read(memItemsByMemIdProvider(memId)).single;
      expect(draft, isA<SavedMemItemEntityV1>());
      expect((draft as SavedMemItemEntityV1).id, saved.id);
      expect(draft.value.value, 'edited');
    });
  });

  group('saveMem notifications', () {
    test('drops wasted repeatByNDay from memNotificationsProvider', () async {
      const memId = 1;
      const otherMemId = 2;
      final mem = savedMem(id: memId, name: 'Test mem');
      final repeat = _savedNotification(
        id: 10,
        memId: memId,
        type: MemNotificationType.repeat,
        timeOfDaySeconds: 9 * 60 * 60,
      );
      final nDay = _savedNotification(
        id: 11,
        memId: memId,
        type: MemNotificationType.repeatByNDay,
        timeOfDaySeconds: 3,
      );
      final otherNDay = _savedNotification(
        id: 20,
        memId: otherMemId,
        type: MemNotificationType.repeatByNDay,
        timeOfDaySeconds: 5,
      );
      final container = containerForMem(
        memId,
        mem,
        notifications: [repeat, nDay, otherNDay],
      );
      addTearDown(container.dispose);

      container.read(memNotificationsByMemIdProvider(memId).notifier).upsertAll(
        [
          nDay.updatedWith(
            (v) => MemNotification.by(v.memId, v.type, null, v.message),
          ),
        ],
        (current, updating) => current.value.type == updating.value.type,
      );

      when(mockMemClient.save(
        any,
        any,
        any,
        any,
        any,
        rates: anyNamed('rates'),
      )).thenAnswer((_) async => (
            (
              <MemItemEntityV1>[],
              [repeat.toEntity()],
              null,
              null,
              mem,
            ),
            null,
          ));

      await container.read(saveMem(memId));

      final savedNotifications = verify(mockMemClient.save(
        any,
        any,
        captureAny,
        any,
        any,
        rates: anyNamed('rates'),
      )).captured.single as List<MemNotificationEntityV1>;
      expect(
        savedNotifications
            .singleWhere((e) => e.value.isRepeatByNDay())
            .value
            .time,
        isNull,
      );

      final notifications = container.read(memNotificationsProvider);
      expect(
        notifications.where(
          (e) => e.value.memId == memId && e.value.isRepeatByNDay(),
        ),
        isEmpty,
      );
      expect(
        notifications.where(
          (e) => e.value.memId == memId && e.value.isRepeated(),
        ),
        hasLength(1),
      );
      expect(
        notifications.where((e) => e.value.memId == otherMemId),
        hasLength(1),
      );

      final nDayAfterSave = container
          .read(memNotificationsByMemIdProvider(memId))
          .singleWhere((e) => e.value.isRepeatByNDay());
      expect(nDayAfterSave.value.time, isNull);
      expect(nDayAfterSave, isNot(isA<SavedMemNotificationEntityV1>()));
    });

    test('keeps repeatByDayOfWeek after saving', () async {
      const memId = 1;
      final mem = savedMem(id: memId, name: 'Test mem');
      final repeat = _savedNotification(
        id: 10,
        memId: memId,
        type: MemNotificationType.repeat,
        timeOfDaySeconds: 9 * 60 * 60,
      );
      final monday = _savedNotification(
        id: 12,
        memId: memId,
        type: MemNotificationType.repeatByDayOfWeek,
        timeOfDaySeconds: DateTime.monday,
      );
      final nDay = _savedNotification(
        id: 11,
        memId: memId,
        type: MemNotificationType.repeatByNDay,
        timeOfDaySeconds: 3,
      );
      final container = containerForMem(
        memId,
        mem,
        notifications: [repeat, monday, nDay],
      );
      addTearDown(container.dispose);

      when(mockMemClient.save(
        any,
        any,
        any,
        any,
        any,
        rates: anyNamed('rates'),
      )).thenAnswer((_) async => (
            (
              <MemItemEntityV1>[],
              [
                repeat.toEntity(),
                monday.toEntity(),
                nDay.toEntity(),
              ],
              null,
              null,
              mem,
            ),
            null,
          ));

      await container.read(saveMem(memId));

      final notifications = container.read(memNotificationsProvider);
      expect(
        notifications
            .where(
              (e) => e.value.memId == memId && e.value.isRepeatByDayOfWeek(),
            )
            .single
            .value
            .time,
        DateTime.monday,
      );
      expect(
        notifications.where(
          (e) => e.value.memId == memId && e.value.isRepeatByNDay(),
        ),
        hasLength(1),
      );
    });
  });

  MemService memService() => MemService(
        memRepository: mockMemRepository,
        targetRepository: mockTargetRepository,
      );

  void stubSaveDependencies() {
    when(mockTargetRepository.waste(memId: anyNamed('memId')))
        .thenAnswer((_) async => []);
    when(mockMemRepository.wastePrePosts(
      sourceMemId: anyNamed('sourceMemId'),
    )).thenAnswer((_) async => []);
  }

  group('MemService.save period', () {
    test('passes timed period to MemRepository.replace', () async {
      const memId = 1;
      final editedPeriod = DateAndTimePeriod(
        start: DateAndTime(2024, 6, 1, 14, 30),
        end: DateAndTime(2024, 6, 2),
      );
      final memEntity = savedMem(
        id: memId,
        name: 'Test mem',
        notifyOn: DateTime(2024, 6, 1),
        notifyAt: DateTime(2024, 6, 1, 10, 0),
        endOn: DateTime(2024, 6, 2),
      ).updatedWith(
        update: (m) => Mem(m.id, m.name, m.doneAt, editedPeriod),
      );

      when(mockMemRepository.shipById(
        memId,
        loadLatestAct: true,
      )).thenAnswer((_) async => memEntity);

      stubSaveDependencies();

      await memService().save((
        MemViewData.fromEntity(memEntity),
        <MemItemEntityV1>[],
        <MemNotificationEntityV1>[],
        null,
        null,
      ));

      final replacedEntity = verify(mockMemRepository.replace(
        captureAny,
        receivingItems: anyNamed('receivingItems'),
        receivingNotifications: anyNamed('receivingNotifications'),
      )).captured.single as MemEntity;

      expect(replacedEntity.period?.start?.hour, 14);
      expect(replacedEntity.period?.start?.minute, 30);
      expect(replacedEntity.period?.start?.isAllDay, isFalse);
    });

    test('all-day period drops notifyAt on replace (12:00 AM path)', () async {
      const memId = 1;
      final memEntity = savedMem(
        id: memId,
        name: 'Test mem',
        notifyOn: DateTime(2024, 6, 1),
        endOn: DateTime(2024, 6, 2),
      );

      when(mockMemRepository.shipById(
        memId,
        loadLatestAct: true,
      )).thenAnswer((_) async => memEntity);

      stubSaveDependencies();

      await memService().save((
        MemViewData.fromEntity(memEntity),
        <MemItemEntityV1>[],
        <MemNotificationEntityV1>[],
        null,
        null,
      ));

      final replacedEntity = verify(mockMemRepository.replace(
        captureAny,
        receivingItems: anyNamed('receivingItems'),
        receivingNotifications: anyNamed('receivingNotifications'),
      )).captured.single as MemEntity;

      expect(replacedEntity.period?.start?.isAllDay, isTrue);
      expect(replacedEntity.period?.start?.hour, 0);
      expect(replacedEntity.period?.start?.minute, 0);
    });

    test('omits disabled repeatByNDay from replace', () async {
      const memId = 1;
      final memEntity = savedMem(id: memId, name: 'Test mem');
      final repeat = _savedNotification(
        id: 10,
        memId: memId,
        type: MemNotificationType.repeat,
        timeOfDaySeconds: 9 * 60 * 60,
      );
      final nDay = _savedNotification(
        id: 11,
        memId: memId,
        type: MemNotificationType.repeatByNDay,
        timeOfDaySeconds: 3,
      ).updatedWith(
        (v) => MemNotification.by(v.memId, v.type, null, v.message),
      );

      when(mockMemRepository.shipById(
        memId,
        loadLatestAct: true,
      )).thenAnswer((_) async => memEntity);

      stubSaveDependencies();

      await memService().save((
        MemViewData.fromEntity(memEntity),
        <MemItemEntityV1>[],
        [repeat, nDay],
        null,
        null,
      ));

      final verification = verify(mockMemRepository.replace(
        captureAny,
        receivingItems: anyNamed('receivingItems'),
        receivingNotifications: captureAnyNamed('receivingNotifications'),
      ));
      final replacedEntity = verification.captured.first as MemEntity;
      final receivingNotifications =
          verification.captured[1] as List<MemNotification>;

      expect(
        replacedEntity.repeatedNotifications!.map((n) => n.type),
        [MemNotificationType.repeat],
      );
      expect(replacedEntity.repeatedNotifications!.single.id, 10);
      expect(receivingNotifications, isEmpty);
    });
  });

  group('saveMem target', () {
    test('keeps the saved target on memEntities', () async {
      const memId = 1;
      final mem = savedMem(id: memId, name: 'Test mem');
      final container = containerForMem(memId, mem);
      addTearDown(container.dispose);

      final saved = mem.updatedWith(
        target: () => Target(
          memId: memId,
          targetType: TargetType.equalTo,
          targetUnit: TargetUnit.count,
          value: 4,
          period: Period.aDay,
        ),
      );
      when(mockMemClient.save(
        any,
        any,
        any,
        any,
        any,
        rates: anyNamed('rates'),
      )).thenAnswer(
        (_) async => (
          (
            <MemItemEntityV1>[],
            null,
            null,
            null,
            saved,
          ),
          null,
        ),
      );

      await container.read(saveMem(memId));

      final stored = container.read(memEntitiesProvider).single.target;
      expect(stored?.value, 4);
      expect(stored?.targetUnit, TargetUnit.count);
      expect(stored?.memId, memId);
    });

    test('clears memEntities target when the saved result has none', () async {
      const memId = 1;
      final mem = savedMem(
        id: memId,
        name: 'Test mem',
        target: Target(
          memId: memId,
          targetType: TargetType.equalTo,
          targetUnit: TargetUnit.count,
          value: 4,
          period: Period.aDay,
        ),
      );
      final container = containerForMem(memId, mem);
      addTearDown(container.dispose);

      when(mockMemClient.save(
        any,
        any,
        any,
        any,
        any,
        rates: anyNamed('rates'),
      )).thenAnswer(
        (_) async => (
          (
            <MemItemEntityV1>[],
            null,
            null,
            null,
            mem.updatedWith(target: () => null),
          ),
          null,
        ),
      );

      await container.read(saveMem(memId));

      expect(container.read(memEntitiesProvider).single.target, isNull);
    });
  });
}
