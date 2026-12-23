import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/home/habitual_mems.dart';
import 'package:mem/features/mems/home/mems_by_due_at.dart';
import 'package:mem/features/mems/home/upcoming_mems.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/framework/lazy.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/settings/constants.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/date_and_time/period.dart';

import '../../../entity_factories.dart';

class _FakeMemEntities extends MemEntities {
  final Iterable<MemEntity> _initial;

  _FakeMemEntities(this._initial);

  @override
  Iterable<MemEntity> build() => _initial;
}

class _FakeStartOfDay extends Preference<TimeOfDay> {
  final TimeOfDay _startOfDay;

  _FakeStartOfDay(this._startOfDay);

  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) => _startOfDay;
}

void main() {
  final startOfToday = DateTime(2024, 10, 12, 9);
  final startOfDay = TimeOfDay(
    hour: startOfToday.hour,
    minute: startOfToday.minute,
  );
  final now = DateTime(2024, 10, 12, 12);
  final createdAt = DateTime(2024, 6, 1);

  MemEntity held(MemEntity mem) => mem.withDueAt(startOfToday);

  MemEntity at(
    int id,
    DateTime when,
  ) =>
      held(
        savedMem(
          id: id,
          name: 'Mem $id',
          createdAt: createdAt,
          updatedAt: createdAt,
          notifyOn: when,
          notifyAt: when,
        ),
      );

  MemEntity plain(int id) => savedMem(
        id: id,
        name: 'Mem $id',
        createdAt: createdAt,
        updatedAt: createdAt,
      );

  // 回。1 日の Rate として有効な下限
  const dailyAmount = 1;

  Rate dailyRate(TargetType type) => Rate(
        type: type,
        periodUnitCount: dailyAmount,
        unit: TargetUnit.count,
        amount: dailyAmount,
        periodUnit: PeriodUnit.day,
      );

  MemEntity atRates(
    int id,
    DateTime when,
    Iterable<Rate> rates,
  ) =>
      held(
        savedMem(
          id: id,
          name: 'Mem $id',
          createdAt: createdAt,
          updatedAt: createdAt,
          notifyOn: when,
          notifyAt: when,
        ).updatedWith(rates: () => rates),
      );

  MemEntity atLegacyLessThan(int id, DateTime when) => held(
        savedMem(
          id: id,
          name: 'Mem $id',
          createdAt: createdAt,
          updatedAt: createdAt,
          notifyOn: when,
          notifyAt: when,
          target: Target(
            memId: id,
            targetType: TargetType.lessThan,
            targetUnit: TargetUnit.count,
            value: dailyAmount,
            period: Period.aDay,
          ),
        ),
      );

  List<MemEntity> dueOrdered(Iterable<MemEntity> mems) {
    final container = ProviderContainer(
      overrides: [
        loadMemListProvider.overrideWith((ref) async {}),
        memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
      ],
    );
    try {
      return container.read(memsByDueAtProvider);
    } finally {
      container.dispose();
    }
  }

  List<int> ids(
    Iterable<MemEntity> mems, [
    Set<int> excludeMemIds = const {},
  ]) =>
      upcomingMems(
        dueOrdered(mems),
        now: now,
        startOfDay: startOfDay,
        excludeMemIds: excludeMemIds,
      ).map((mem) => mem.id).toList();

  List<int> nextDayIds(Iterable<MemEntity> mems) => nextDayMems(
        dueOrdered(mems),
        now: now,
        startOfDay: startOfDay,
      ).map((mem) => mem.id).toList();

  group('upcomingMems', () {
    test('returns the three soonest dueAt in ascending order', () {
      expect(
        ids([
          at(1, DateTime(2024, 10, 12, 15)),
          held(
            plain(2).updatedWith(
              routine: () => Routine.of(
                timeOfDay: const TimeOfDay(hour: 13, minute: 0),
              ),
            ),
          ),
          at(4, DateTime(2024, 10, 12, 16)),
          at(3, DateTime(2024, 10, 12, 14)),
        ]),
        [2, 3, 1],
      );
    });

    test('drops dueAt before now and keeps dueAt equal to now', () {
      expect(
        ids([
          at(1, DateTime(2024, 10, 12, 11)),
          at(2, now),
          at(3, DateTime(2024, 10, 12, 13)),
        ]),
        [2, 3],
      );
    });

    test('uses the held due time', () {
      // 時。期間は now より前。載っている期限は now 以降なので、これからに残る
      const heldHour = 15;
      const periodHour = 8;
      final mem = at(1, DateTime(2024, 10, 12, periodHour)).updatedWith(
        dueAt: () => Lazy.of(
          MemDueAt.from(DateTime(2024, 10, 12, heldHour)),
        ),
      );

      expect(ids([mem]), [1]);
    });

    test('orders the same dueAt by ascending id', () {
      final when = DateTime(2024, 10, 12, 15);

      expect(ids([at(5, when), at(2, when)]), [2, 5]);
    });

    test('returns fewer than three when fewer qualify', () {
      expect(
        ids([
          at(2, DateTime(2024, 10, 13, 10)),
          at(1, DateTime(2024, 10, 12, 18)),
        ]),
        [1],
      );
      expect(ids(const <MemEntity>[]), isEmpty);
    });

    test(
      'orders by dueAt that uses target and periodCount like the mem list',
      () {
        // 時間。終了 10:00 の2時間後が 12:00
        const twoHours = 2;
        const dailyTarget = 4;
        final fourADay = Rate(
          type: TargetType.equalTo,
          periodUnitCount: 1,
          unit: TargetUnit.count,
          amount: dailyTarget,
          periodUnit: PeriodUnit.day,
        );
        final everyTwoHours = Rate(
          type: TargetType.equalTo,
          periodUnitCount: twoHours,
          unit: TargetUnit.count,
          amount: 1,
          periodUnit: PeriodUnit.hour,
        );
        final latestAct = Act.by(
          1,
          startWhen: DateAndTime(2024, 10, 12, 9),
          endWhen: DateAndTime(2024, 10, 12, 10),
        );
        final reachedActs = [
          for (var i = 0; i < dailyTarget; i++)
            Act.by(
              1,
              startWhen: DateAndTime(2024, 10, 12, 9, i),
              endWhen: DateAndTime(2024, 10, 12, 10),
            ),
        ];
        final dailyCountMem = savedMem(
          id: 1,
          name: 'Mem 1',
          createdAt: createdAt,
          updatedAt: createdAt,
          latestAct: latestAct,
        ).updatedWith(
          rates: () => [fourADay, everyTwoHours],
          routine: () => Routine.of(
            timeOfDay: const TimeOfDay(hour: 9, minute: 0),
          ),
        );
        final laterToday = at(2, DateTime(2024, 10, 12, 15));

        expect(
          ids([
            dailyCountMem.withDueAt(
              startOfToday,
              acts: [latestAct],
            ),
            laterToday,
          ]),
          // below target → same-day interval (12:00) before laterToday (15:00)
          [1, 2],
        );
        expect(
          ids([
            dailyCountMem.withDueAt(
              startOfToday,
              acts: reachedActs,
            ),
            laterToday,
          ]),
          // 回数を達成すると翌日 9 時。一日の開始ちょうどなので今日の section ではない
          [2],
        );
      },
    );

    test('drops act search ids then keeps the next three', () {
      final startedAt = DateAndTime(2024, 10, 12, 8);
      final acts = [
        ActiveAct(1, startedAt),
        FinishedAct(
          3,
          startedAt,
          DateAndTime(2024, 10, 12, 9),
        ),
      ];
      final excludeMemIds = {
        for (final act in acts)
          if (act.isActiveOrPaused) act.memId,
      };

      expect(
        ids(
          [
            at(1, DateTime(2024, 10, 12, 13)),
            at(2, DateTime(2024, 10, 12, 14)),
            at(3, DateTime(2024, 10, 12, 15)),
            at(4, DateTime(2024, 10, 12, 16)),
            at(5, DateTime(2024, 10, 12, 17)),
          ],
          excludeMemIds,
        ),
        [2, 3, 4],
      );
    });

    test('drops lessThan and keeps equalTo moreThan and no target', () {
      expect(
        ids([
          atRates(
              1, DateTime(2024, 10, 12, 13), [dailyRate(TargetType.lessThan)]),
          atRates(
              2, DateTime(2024, 10, 12, 14), [dailyRate(TargetType.equalTo)]),
          atRates(
              3, DateTime(2024, 10, 12, 15), [dailyRate(TargetType.moreThan)]),
          at(4, DateTime(2024, 10, 12, 16)),
        ]),
        [2, 3, 4],
      );
    });

    test('drops a mem that mixes lessThan with equalTo', () {
      expect(
        ids([
          atRates(
            1,
            DateTime(2024, 10, 12, 13),
            [
              dailyRate(TargetType.lessThan),
              dailyRate(TargetType.equalTo),
            ],
          ),
          at(2, DateTime(2024, 10, 12, 14)),
        ]),
        [2],
      );
    });

    test('drops a legacy lessThan target', () {
      expect(
        ids([
          atLegacyLessThan(1, DateTime(2024, 10, 12, 13)),
          at(2, DateTime(2024, 10, 12, 14)),
        ]),
        [2],
      );
    });

    test('fills the three soonest after dropping lessThan', () {
      expect(
        ids([
          atRates(
              1, DateTime(2024, 10, 12, 13), [dailyRate(TargetType.lessThan)]),
          at(2, DateTime(2024, 10, 12, 14)),
          at(3, DateTime(2024, 10, 12, 15)),
          at(4, DateTime(2024, 10, 12, 16)),
          at(5, DateTime(2024, 10, 12, 17)),
        ]),
        [2, 3, 4],
      );
    });

    test('drops mems without a computed dueAt', () {
      expect(
        upcomingMems(
          [
            plain(1),
            // 時。now より後なので、これからに残る
            at(2, DateTime(2024, 10, 12, 14)),
          ],
          now: now,
          startOfDay: startOfDay,
        ).map((mem) => mem.id).toList(),
        [2],
      );
    });

    test('keeps the next calendar morning before start of day in today', () {
      // 時。一日の開始より前なので、翌日の暦日でも今日の section に残る
      const beforeStartHour = 8;
      final nextMorning = held(
        plain(1).updatedWith(
          routine: () => Routine.of(
            timeOfDay: const TimeOfDay(hour: beforeStartHour, minute: 0),
          ),
        ),
      ).updatedWith(
        dueAt: () => Lazy.of(
          MemDueAt.from(DateTime(2024, 10, 13, beforeStartHour)),
        ),
      );

      expect(
        ids([
          nextMorning,
          at(2, DateTime(2024, 10, 13, 10)),
        ]),
        [1],
      );
    });
  });

  group('nextDayMems', () {
    test('is empty while today still has a mem', () {
      expect(
        nextDayIds([
          at(1, DateTime(2024, 10, 12, 18)),
          at(2, DateTime(2024, 10, 13, 10)),
          at(3, DateTime(2024, 10, 14, 9)),
        ]),
        isEmpty,
      );
    });

    test('returns the three soonest after today when today is empty', () {
      final mems = [
        at(1, DateTime(2024, 10, 12, 10)),
        at(6, DateTime(2024, 10, 13, 9)),
        at(2, DateTime(2024, 10, 13, 11)),
        at(4, DateTime(2024, 10, 13, 18)),
        at(3, DateTime(2024, 10, 14, 9)),
      ];

      expect(ids(mems), isEmpty);
      expect(nextDayIds(mems), [6, 2, 4]);
    });

    test(
        'returns after today when today is only lessThan and drops later lessThan',
        () {
      final mems = [
        atRates(
            1, DateTime(2024, 10, 12, 18), [dailyRate(TargetType.lessThan)]),
        atRates(2, DateTime(2024, 10, 13, 9), [dailyRate(TargetType.lessThan)]),
        at(3, DateTime(2024, 10, 13, 10)),
        at(4, DateTime(2024, 10, 13, 11)),
        at(5, DateTime(2024, 10, 13, 12)),
        at(6, DateTime(2024, 10, 13, 13)),
      ];

      expect(ids(mems), isEmpty);
      expect(nextDayIds(mems), [3, 4, 5]);
    });
  });

  group('providers', () {
    final providerNow = DateTime.now();
    // 暦日の 0 時。繰り返しのない期限の section は暦日なので、実行時刻が一日の開始前でも今日に載る
    final providerStartOfDay = defaultStartOfDay;
    final providerStartOfToday =
        DateTimeExt.startOfToday(providerStartOfDay, providerNow);
    // 日。一日の開始から次の開始まで
    const logicalDay = Duration(days: 1);
    final endOfToday = DateTime(
      providerStartOfToday.year,
      providerStartOfToday.month,
      providerStartOfToday.day,
      providerStartOfToday.hour,
      providerStartOfToday.minute,
    ).add(logicalDay);
    // 時間。一日の終わりのあとなので、今日の section ではない
    const afterEndHours = 1;
    // 件。習慣に出す上限。翌日の先頭だけを習慣が取る
    const habitualShownCount = 1;

    DateTime laterToday() {
      // 時間。now より後で、一日の終わりより前に収める
      const laterHours = 1;
      final candidate = providerNow.add(const Duration(hours: laterHours));
      if (candidate.isBefore(endOfToday)) return candidate;
      // now と一日の終わりのあいだ。終わりまで laterHours 未満のときに使う
      const half = 2;
      return providerNow.add(endOfToday.difference(providerNow) ~/ half);
    }

    DateTime laterDay() => endOfToday.add(const Duration(hours: afterEndHours));

    MemEntity providerAt(
      int id,
      DateTime when, {
      Act? latestAct,
    }) =>
        savedMem(
          id: id,
          name: 'Mem $id',
          createdAt: createdAt,
          updatedAt: createdAt,
          notifyOn: when,
          notifyAt: when,
          latestAct: latestAct,
        ).withDueAt(providerStartOfToday);

    ProviderContainer containerFor(
      Iterable<MemEntity> mems, {
      List<HabitualMem> habitual = const [],
    }) {
      final container = ProviderContainer(
        overrides: [
          loadMemListProvider.overrideWith((ref) async {}),
          memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
          preferenceProvider(startOfDayKey).overrideWith(
            () => _FakeStartOfDay(providerStartOfDay),
          ),
          preferenceProvider(habitualMemsCountKey)
              .overrideWithValue(habitualShownCount),
          habitualMemsProvider.overrideWith((ref) async => habitual),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    List<int> providerIds(ProviderContainer container) =>
        container.read(upcomingMemsProvider).map((mem) => mem.id).toList();

    test('returns today mems from the provider', () {
      final container = containerFor([
        providerAt(1, laterToday()),
        providerAt(2, laterDay()),
      ]);

      expect(providerIds(container), [1]);
    });

    test('drops active mems from the provider', () {
      final startedAt = DateAndTime.from(providerNow, timeOfDay: providerNow);
      final container = containerFor([
        providerAt(
          1,
          laterToday(),
          latestAct: ActiveAct(1, startedAt),
        ),
        providerAt(2, laterToday()),
      ]);

      expect(providerIds(container), [2]);
    });

    test('drops shown habitual mems from nextDayMemsProvider', () async {
      final habitualMem = providerAt(1, laterDay());
      final remaining = providerAt(
        2,
        laterDay().add(const Duration(hours: afterEndHours)),
      );
      final container = containerFor(
        [habitualMem, remaining],
        habitual: [
          HabitualMem.of(
            habitualMem,
            // 順位はこのテストでは使わない。HabitualMem を作る下限
            HabitualRank.of(
              sameWeekdayTime: const Duration(minutes: 1),
              sameWeekdayCount: 1,
              totalTime: const Duration(minutes: 1),
              totalCount: 1,
            ),
          ),
        ],
      );

      await container.read(habitualMemsProvider.future);

      expect(providerIds(container), isEmpty);
      expect(
        container.read(nextDayMemsProvider).map((mem) => mem.id).toList(),
        [2],
      );
    });
  });
}
