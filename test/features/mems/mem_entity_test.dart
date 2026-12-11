import 'package:flutter_test/flutter_test.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/lazy.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mem_items/mem_item.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/targets/target.dart';

import '../../entity_factories.dart';

void main() {
  group('MemEntity', () {
    test('MemViewData toMap for saved mem', () {
      final period = DateAndTimePeriod(
        start: DateAndTime(2024, 1, 5, 10, 0),
        end: DateAndTime(2024, 1, 6, 11, 0),
      );
      final viewData = MemViewData(
        Mem(1, 'm', DateTime(2024, 1, 4), period),
      );

      expect(viewData.toMap, containsPair('name', 'm'));
      expect(viewData.toMap['notifyOn'], isNotNull);
      expect(viewData.toMap['endOn'], isNotNull);
      expect(viewData.isSaved, isTrue);
    });

    test('MemEntity keeps latestAct through updatedWith', () {
      final latestAct = savedAct(
        id: 5,
        memId: 10,
        start: DateTime(2024, 2, 1, 10),
        startIsAllDay: false,
        end: DateTime(2024, 2, 1, 11),
        endIsAllDay: false,
      ).value;
      final entity = MemEntity(
        10,
        'before',
        null,
        null,
        null,
        DateTime(2024, 2, 1),
        DateTime(2024, 2, 2),
        null,
        target: null,
        latestAct: latestAct,
      );

      expect(entity.latestAct, latestAct);
      expect(entity.id, 10);

      final updated = entity.updatedWith(
        update: (mem) => Mem(mem.id, 'after', mem.doneAt, mem.period),
      );

      expect(updated.name, 'after');
      expect(updated.latestAct, latestAct);
      expect(updated.id, 10);
    });

    test('updatedWith keeps target and toDomain leaves it off Mem', () {
      final target = Target(
        memId: 10,
        targetType: TargetType.equalTo,
        targetUnit: TargetUnit.count,
        value: 3,
        period: Period.aDay,
      );
      final entity = MemEntity(
        10,
        'before',
        null,
        null,
        null,
        DateTime(2024, 2, 1),
        DateTime(2024, 2, 2),
        null,
        target: target,
      );

      final updated = entity.updatedWith(
        update: (mem) => Mem(mem.id, 'after', mem.doneAt, mem.period),
      );

      expect(updated.target, same(target));
      final domain = updated.toDomain();
      expect(domain.id, 10);
      expect(domain.name, 'after');
      expect(domain.doneAt, isNull);
      expect(domain.period, isNull);
      expect(domain.latestAct, isNull);
      expect(domain.scheduleAnchorAct, isNull);
    });

    test('progressRates is empty when a legacy target is not a rate', () {
      final entity = MemEntity(
        10,
        'm',
        null,
        null,
        null,
        DateTime(2024, 2, 1),
        null,
        null,
        target: Target(
          memId: 10,
          targetType: TargetType.equalTo,
          targetUnit: TargetUnit.count,
          // 回。1 未満は Rate にならない
          value: 0,
          period: Period.aDay,
        ),
      );

      expect(entity.progressRates, isEmpty);
    });

    test('parent links default to unloaded and updatedWith keeps them', () {
      final unloaded = MemEntity(
        10,
        'before',
        null,
        null,
        null,
        DateTime(2024, 2, 1),
        DateTime(2024, 2, 2),
        null,
        target: null,
      );
      expect(unloaded.parentsLoaded, isFalse);
      expect(unloaded.parentMemId, isNull);
      expect(unloaded.childMemIds, isEmpty);

      final entity = MemEntity(
        10,
        'before',
        null,
        null,
        null,
        DateTime(2024, 2, 1),
        DateTime(2024, 2, 2),
        null,
        target: null,
        parentsLoaded: true,
        parentMemId: 3,
        childMemIds: const [4, 5],
      );
      final updated = entity.updatedWith(
        update: (mem) => Mem(mem.id, 'after', mem.doneAt, mem.period),
      );

      expect(updated.name, 'after');
      expect(updated.parentsLoaded, isTrue);
      expect(updated.parentMemId, 3);
      expect(updated.childMemIds, [4, 5]);
    });

    test('dueAt defaults to uncomputed and updatedWith keeps a computed dueAt',
        () {
      final unloaded = MemEntity(
        10,
        'before',
        null,
        null,
        null,
        DateTime(2024, 2, 1),
        DateTime(2024, 2, 2),
        null,
        target: null,
      );
      expect(unloaded.dueAt, Lazy<MemDueAt?>.uncomputed());

      final fromTuple = MemEntity.fromTuple(
        _FakeMemRow(
          id: 4,
          name: 'tuple',
          doneAt: null,
          notifyOn: null,
          notifyAt: null,
          endOn: null,
          endAt: null,
          createdAt: DateTime(2024, 4, 1),
          updatedAt: null,
          archivedAt: null,
        ),
      );
      expect(fromTuple.dueAt, Lazy<MemDueAt?>.uncomputed());

      // 時刻。この 9:00 を計算済みの期限として、名前だけの更新のあとも残す
      final dueAt = MemDueAt.from(DateTime(2024, 10, 12, 9))!;
      final held = Lazy<MemDueAt?>.of(dueAt);
      final loaded = unloaded.updatedWith(dueAt: () => held);
      final renamed = loaded.updatedWith(
        update: (mem) => Mem(mem.id, 'after', mem.doneAt, mem.period),
      );

      expect(renamed.name, 'after');
      expect(renamed.dueAt, held);

      final noDue = loaded.updatedWith(
        dueAt: () => Lazy<MemDueAt?>.of(null),
      );

      expect(noDue.dueAt, Lazy<MemDueAt?>.of(null));
    });

    test(
        'computes dueAt when notifications, start of today, and period count are present',
        () {
      // 一日の開始。期間の始まりより後なので、期限は終わりになる
      final startOfToday = DateTime(2024, 10, 12, 9);
      // 件。期間の回数目標は無いので、0 でも期限は期間の終わり
      const periodCount = 0;
      final period = DateAndTimePeriod(
        start: DateAndTime(2024, 10, 10),
        end: DateAndTime(2024, 10, 15, 14, 30),
      );
      final createdAt = DateTime(2024, 10, 1);

      MemEntity entity({
        List<MemNotificationEntity>? repeatedNotifications,
        Lazy<MemDueAt?> dueAt = const Lazy<MemDueAt?>.uncomputed(),
      }) =>
          MemEntity(
            1,
            'm',
            null,
            period,
            null,
            createdAt,
            null,
            null,
            target: null,
            repeatedNotifications: repeatedNotifications,
            dueAt: dueAt,
          );

      DateTime? atOf(MemEntity mem) {
        final dueAt = mem.dueAt;
        if (dueAt is! Computed<MemDueAt?>) return null;
        return dueAt.value?.at;
      }

      final loaded = entity(repeatedNotifications: const []);
      expect(loaded.dueAt, Lazy<MemDueAt?>.uncomputed());

      expect(
        entity().withDueAt(startOfToday, periodCount: periodCount).dueAt,
        Lazy<MemDueAt?>.uncomputed(),
      );

      final computed = loaded.withDueAt(startOfToday, periodCount: periodCount);
      expect(atOf(computed), DateTime(2024, 10, 15, 14, 30));

      // 時刻。あとから計算しても、渡した計算済みの期限を残す
      final held = Lazy<MemDueAt?>.of(MemDueAt.from(DateTime(2024, 10, 12, 9)));
      expect(
        entity(
          repeatedNotifications: const [],
          dueAt: held,
        ).withDueAt(startOfToday, periodCount: periodCount).dueAt,
        held,
      );
    });

    test('MemViewData updatedWith updates period', () {
      final viewData = MemViewData.fromEntity(
        savedMem(
          id: 11,
          name: 'period-mem',
          notifyOn: DateTime(2024, 4, 1),
          notifyAt: DateTime(2024, 4, 1, 10),
          endOn: DateTime(2024, 4, 2),
          endAt: DateTime(2024, 4, 2, 18),
        ),
      );

      final newStart = DateAndTime(2024, 5, 1, 9, 0);
      final newEnd = DateAndTime(2024, 5, 3, 17, 0);
      final newPeriod = DateAndTimePeriod(start: newStart, end: newEnd);

      final updated = viewData.updatedWith(
        (mem) => Mem(mem.id, mem.name, mem.doneAt, newPeriod),
      );

      expect(updated.value.period?.start, newStart);
      expect(updated.value.period?.end, newEnd);
    });

    test('fromTuple with children and updatedWith fields', () {
      final mem = MemEntity.fromTuple(
        _FakeMemRow(
          id: 2,
          name: 'tuple',
          doneAt: DateTime(2024, 3, 1),
          notifyOn: DateTime(2024, 3, 2),
          notifyAt: DateTime(2024, 3, 2, 9),
          endOn: DateTime(2024, 3, 3),
          endAt: DateTime(2024, 3, 3, 18),
          createdAt: DateTime(2024, 3, 1),
          updatedAt: DateTime(2024, 3, 4),
          archivedAt: null,
        ),
        children: {
          'mem_items': [
            MemItemEntity(2, MemItemType.memo, 'item', 1, DateTime(2024, 3, 1),
                null, null),
          ],
          'mem_repeated_notifications': [
            MemNotificationEntity(
              2,
              MemNotificationType.repeat,
              600,
              'n',
              2,
              DateTime(2024, 3, 1),
              null,
              null,
            ),
          ],
          'mem_preposts': [
            MemPrePostEntity(
              2,
              3,
              10,
              3,
              DateTime(2024, 3, 1),
              null,
              null,
            ),
          ],
          'latest_act': [
            savedAct(
              id: 7,
              memId: 2,
              start: DateTime(2024, 3, 1, 8),
              startIsAllDay: false,
              end: DateTime(2024, 3, 1, 9),
              endIsAllDay: false,
            ).toEntityV2(),
          ],
        },
      );

      expect(mem.name, 'tuple');
      expect(mem.items, hasLength(1));
      expect(mem.repeatedNotifications, hasLength(1));
      expect(mem.memPrePosts, hasLength(1));
      expect(mem.latestAct, isNotNull);
      expect(mem.period, isNotNull);
      expect(mem.toDomain().latestAct, isNotNull);

      final changed = mem.updatedWith(
        update: (m) => Mem(m.id, 'changed', m.doneAt, m.period),
        items: () => [],
        repeatedNotifications: () => [],
        memPrePosts: () => [],
        latestAct: () => null,
        updatedAt: () => DateTime(2024, 3, 10),
        archivedAt: () => DateTime(2024, 3, 11),
      );
      expect(changed.name, 'changed');
      expect(changed.items, isEmpty);
      expect(changed.repeatedNotifications, isEmpty);
      expect(changed.memPrePosts, isEmpty);
      expect(changed.latestAct, isNull);
      expect(changed.updatedAt, DateTime(2024, 3, 10));
      expect(changed.archivedAt, DateTime(2024, 3, 11));
    });

    test('fromTuple without period fields creates null period', () {
      final mem = MemEntity.fromTuple(
        _FakeMemRow(
          id: 3,
          name: 'nop',
          doneAt: null,
          notifyOn: null,
          notifyAt: null,
          endOn: null,
          endAt: null,
          createdAt: DateTime(2024, 4, 1),
          updatedAt: null,
          archivedAt: null,
        ),
      );
      expect(mem.period, isNull);
    });
  });
}

class _FakeMemRow {
  final int id;
  final String name;
  final DateTime? doneAt;
  final DateTime? notifyOn;
  final DateTime? notifyAt;
  final DateTime? endOn;
  final DateTime? endAt;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? archivedAt;

  _FakeMemRow({
    required this.id,
    required this.name,
    required this.doneAt,
    required this.notifyOn,
    required this.notifyAt,
    required this.endOn,
    required this.endAt,
    required this.createdAt,
    required this.updatedAt,
    required this.archivedAt,
  });
}
