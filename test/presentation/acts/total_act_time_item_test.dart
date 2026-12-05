import 'package:drift/drift.dart' hide isNull;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Act, Mem, Target, Rate;
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/acts/viewed_act_totals.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/acts/list/act_list_group.dart';
import 'package:mem/features/acts/list/item/total_act_time_item.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_view.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';
import 'package:mem/features/mem_preposts/mem_prepost_state.dart';
import 'package:mem/features/mems/detail/page.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_name.dart';
import 'package:mem/modules/live_elapsed_time_text.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_states.dart';
import 'package:mem/framework/view/list_value_state_notifier.dart';
import 'package:mem/generated/l10n/app_localizations.dart';

import '../../entity_factories.dart';
import 'package:mem/l10n/l10n.dart';

const _memId = 2;
const _memName = 'mem-a';

ActCount _count(int memId, int value) {
  final at = DateAndTime(2026, 1, 1, 0);
  return ActCount(
    memId: memId,
    acts: [
      for (var index = 0; index < value; index++) FinishedAct(memId, at, at),
    ],
  );
}

ActDuration _duration(int memId, Duration value) {
  if (value == Duration.zero) {
    return ActDuration(memId: memId, acts: const []);
  }
  final start = DateAndTime(2026, 1, 1, 0);
  final end = start.add(value);
  return ActDuration(
    memId: memId,
    acts: [
      FinishedAct(memId, start, DateAndTime.from(end, timeOfDay: end)),
    ],
  );
}

class _FakeMemEntities extends MemEntities {
  final Iterable<MemEntity> _initial;

  _FakeMemEntities(this._initial);

  @override
  Iterable<MemEntity> build() => _initial;

  @override
  Future<void> loadDetail(int memId) async {
    MemEntity? current;
    for (final entity in state) {
      if (entity.id == memId) {
        current = entity;
        break;
      }
    }
    if (current == null || current.parentsLoaded) return;
    await Future<void>.value();
    upsert([
      current.updatedWith(parentsLoaded: () => true),
    ]);
  }
}

class _FakeTargetState extends TargetState {
  @override
  Future<RateEditing> build(int? memId) async => RateEditing.initial();
}

class _FakeMemPrePostEntitiesByMemId extends MemPrePostEntitiesByMemId {
  @override
  Future<Iterable<MemPrePostEntityV1>> build(int? memId) async => [];
}

class _FakePreference extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) =>
      const TimeOfDay(hour: 0, minute: 0);
}

class _FakeActEntities extends ActEntities {
  int _startActbyCallCount = 0;
  int _resumeActByCallCount = 0;
  int _finishActbyCallCount = 0;
  int _pauseByMemIdCallCount = 0;
  int _unpauseByMemIdCallCount = 0;
  int? _lastMemId;

  @override
  Iterable<SavedActEntityV1> build() => [];

  @override
  Future<void> startActby(int memId) async {
    _startActbyCallCount++;
    _lastMemId = memId;
  }

  @override
  Future<void> resumeActBy(int memId) async {
    _resumeActByCallCount++;
    _lastMemId = memId;
  }

  @override
  Future<void> finishActby(int memId) async {
    _finishActbyCallCount++;
    _lastMemId = memId;
  }

  @override
  Future<void> pauseByMemId(int memId) async {
    _pauseByMemIdCallCount++;
    _lastMemId = memId;
  }

  @override
  Future<void> unpauseByMemId(int memId) async {
    _unpauseByMemIdCallCount++;
    _lastMemId = memId;
  }
}

IconData _buttonIcon(Widget? button) =>
    ((button as IconButton).icon as Icon).icon!;

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

DateTime _anotherDayThisMonth() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day == 1 ? 2 : 1);
}

void main() {
  final mem = Mem(_memId, _memName, null, null);

  List<Override> overrides({
    Act? latestAct,
    _FakeActEntities? actEntities,
  }) =>
      [
        memEntitiesProvider.overrideWith(
          () => _FakeMemEntities([
            savedMem(id: _memId, name: _memName, latestAct: latestAct),
          ]),
        ),
        memNotificationsByMemIdProvider(_memId).overrideWith(
          (ref) => ListValueStateNotifier<MemNotificationEntityV1>([]),
        ),
        memItemsByMemIdProvider(_memId).overrideWith(
          (ref) => ListValueStateNotifier<MemItemEntityV1>([]),
        ),
        targetStateProvider(_memId).overrideWith(() => _FakeTargetState()),
        memPrePostEntitiesByMemIdProvider(_memId).overrideWith(
          () => _FakeMemPrePostEntitiesByMemId(),
        ),
        preferenceProvider(startOfDayKey).overrideWith(() => _FakePreference()),
        if (actEntities != null)
          actEntitiesProvider.overrideWith(() => actEntities),
      ];

  Future<void> pumpItem(
    WidgetTester tester,
    Mem? mem, {
    DateTime? groupDate,
    Period group = Period.aDay,
    Act? latestAct,
    _FakeActEntities? actEntities,
    List<SavedActEntityV1>? acts,
    Target? target,
    ({ActCount count, ActDuration duration})? dayAmount,
  }) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final resolvedGroupDate = groupDate ?? DateTime(2024, 6, 1);
    final actListGroup = ActListGroup.of(
      unit: group,
      at: resolvedGroupDate,
      startOfDay: const TimeOfDay(hour: 0, minute: 0),
    )!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...overrides(latestAct: latestAct, actEntities: actEntities),
          if (dayAmount != null)
            viewedDayActAmountProvider(
              _memId,
              DateTime(
                resolvedGroupDate.year,
                resolvedGroupDate.month,
                resolvedGroupDate.day,
              ),
            ).overrideWith((ref) async => dayAmount),
        ],
        child: MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TotalActTimeListItem(
              acts ??
                  [
                    savedAct(
                      id: 1,
                      memId: _memId,
                      start: DateTime(2024, 6, 1, 10),
                      end: DateTime(2024, 6, 1, 11),
                      createdAt: DateTime(2024, 6, 1),
                    ),
                  ],
              mem,
              [
                if (target != null)
                  if (Rate.ofTarget(target) case final rate?) rate,
              ],
              actListGroup,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('TotalActTimeListItem', () {
    testWidgets('opens mem detail on tap and has no arrow', (tester) async {
      await pumpItem(tester, mem);

      expect(find.byIcon(Icons.arrow_forward), findsNothing);
      expect(find.text(_memName), findsOneWidget);

      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();

      expect(find.byType(MemDetailPage), findsOneWidget);
      expect(find.byKey(keyMemName), findsOneWidget);
      expect(find.text(_memName), findsOneWidget);
    });

    testWidgets('opens mem detail from act mem id when mem is omitted',
        (tester) async {
      await pumpItem(tester, null);

      expect(find.byIcon(Icons.arrow_forward), findsNothing);
      expect(find.text(_memName), findsNothing);

      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();

      expect(find.byType(MemDetailPage), findsOneWidget);
      expect(find.text(_memName), findsOneWidget);
    });

    testWidgets('shows start and finish when latest act is absent',
        (tester) async {
      final acts = _FakeActEntities();
      await pumpItem(
        tester,
        mem,
        groupDate: _today(),
        actEntities: acts,
      );

      final tile = tester.widget<ListTile>(find.byType(ListTile));
      expect(_buttonIcon(tile.leading), Icons.stop);
      expect(_buttonIcon(tile.trailing), Icons.play_arrow);
      expect(find.byIcon(Icons.pause), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);

      await tester.tap(find.byIcon(Icons.stop));
      await tester.pump();
      expect(acts._finishActbyCallCount, 1);
      expect(acts._lastMemId, _memId);

      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      expect(acts._startActbyCallCount, 1);
      expect(acts._lastMemId, _memId);
      expect(find.byType(MemDetailPage), findsNothing);
    });

    testWidgets('shows start and finish when latest act is finished',
        (tester) async {
      await pumpItem(
        tester,
        mem,
        groupDate: _today(),
        latestAct: FinishedAct(
          _memId,
          DateAndTime(2024, 6, 1, 10),
          DateAndTime(2024, 6, 1, 11),
        ),
      );

      final tile = tester.widget<ListTile>(find.byType(ListTile));
      expect(_buttonIcon(tile.leading), Icons.stop);
      expect(_buttonIcon(tile.trailing), Icons.play_arrow);
    });

    testWidgets(
        'shows pause and finish while running even if started yesterday',
        (tester) async {
      final acts = _FakeActEntities();
      await pumpItem(
        tester,
        null,
        groupDate: _today(),
        latestAct: ActiveAct(_memId, DateAndTime(2026, 10, 20, 9)),
        actEntities: acts,
      );

      final tile = tester.widget<ListTile>(find.byType(ListTile));
      expect(_buttonIcon(tile.leading), Icons.pause);
      expect(_buttonIcon(tile.trailing), Icons.stop);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);

      await tester.tap(find.byIcon(Icons.pause));
      await tester.pump();
      expect(acts._pauseByMemIdCallCount, 1);
      expect(acts._lastMemId, _memId);

      await tester.tap(find.byIcon(Icons.stop));
      await tester.pump();
      expect(acts._finishActbyCallCount, 1);
      expect(acts._lastMemId, _memId);
    });

    testWidgets('shows resume and unpause while paused', (tester) async {
      final acts = _FakeActEntities();
      await pumpItem(
        tester,
        mem,
        groupDate: _today(),
        latestAct: PausedAct(_memId, DateTime(2026, 10, 20, 9)),
        actEntities: acts,
      );

      final tile = tester.widget<ListTile>(find.byType(ListTile));
      expect(_buttonIcon(tile.leading), Icons.close);
      expect(_buttonIcon(tile.trailing), Icons.play_arrow);
      expect(find.byIcon(Icons.stop), findsNothing);
      expect(find.byIcon(Icons.pause), findsNothing);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(acts._unpauseByMemIdCallCount, 1);
      expect(acts._lastMemId, _memId);

      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      expect(acts._resumeActByCallCount, 1);
      expect(acts._lastMemId, _memId);
    });

    testWidgets('ignores an in-period active act when latest act is finished',
        (tester) async {
      await pumpItem(
        tester,
        mem,
        groupDate: _today(),
        latestAct: FinishedAct(
          _memId,
          DateAndTime(2024, 6, 1, 10),
          DateAndTime(2024, 6, 1, 11),
        ),
        acts: [
          savedAct(
            id: 1,
            memId: _memId,
            start: DateTime.now().subtract(const Duration(minutes: 5)),
            createdAt: DateTime.now(),
          ),
        ],
      );

      final tile = tester.widget<ListTile>(find.byType(ListTile));
      expect(_buttonIcon(tile.leading), Icons.stop);
      expect(_buttonIcon(tile.trailing), Icons.play_arrow);
      expect(find.byIcon(Icons.pause), findsNothing);
    });

    testWidgets('hides actions on a past day and another day this month',
        (tester) async {
      final running = ActiveAct(_memId, DateAndTime(2026, 10, 20, 9));

      await pumpItem(
        tester,
        mem,
        groupDate: DateTime(2024, 6, 1),
        latestAct: running,
      );

      var tile = tester.widget<ListTile>(find.byType(ListTile));
      expect(tile.leading, isNull);
      expect(tile.trailing, isNull);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(find.byIcon(Icons.pause), findsNothing);
      expect(find.byIcon(Icons.stop), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);

      await pumpItem(
        tester,
        mem,
        groupDate: _anotherDayThisMonth(),
        latestAct: running,
      );

      tile = tester.widget<ListTile>(find.byType(ListTile));
      expect(tile.leading, isNull);
      expect(tile.trailing, isNull);
    });

    testWidgets('shows actions for the current month outside date view',
        (tester) async {
      final now = DateTime.now();
      await pumpItem(
        tester,
        mem,
        groupDate: DateTime(now.year, now.month, 1),
        group: Period.aMonth,
        latestAct: ActiveAct(_memId, DateAndTime(2026, 10, 20, 9)),
      );

      final tile = tester.widget<ListTile>(find.byType(ListTile));
      expect(_buttonIcon(tile.leading), Icons.pause);
      expect(_buttonIcon(tile.trailing), Icons.stop);
    });

    testWidgets('hides actions for a past month outside date view',
        (tester) async {
      await pumpItem(
        tester,
        mem,
        groupDate: DateTime(2024, 6, 1),
        group: Period.aMonth,
        latestAct: ActiveAct(_memId, DateAndTime(2026, 10, 20, 9)),
      );

      final tile = tester.widget<ListTile>(find.byType(ListTile));
      expect(tile.leading, isNull);
      expect(tile.trailing, isNull);
    });

    testWidgets('shows earliest start and latest end', (tester) async {
      final early = DateTime(2024, 6, 1, 9);
      final middle = DateTime(2024, 6, 1, 12);
      final late = DateTime(2024, 6, 1, 18, 30);
      await pumpItem(
        tester,
        mem,
        acts: [
          savedAct(
            id: 1,
            memId: _memId,
            start: middle,
            end: DateTime(2024, 6, 1, 13),
            createdAt: DateTime(2024, 6, 1),
          ),
          savedAct(
            id: 2,
            memId: _memId,
            start: early,
            end: DateTime(2024, 6, 1, 10),
            createdAt: DateTime(2024, 6, 1),
          ),
          savedAct(
            id: 3,
            memId: _memId,
            start: DateTime(2024, 6, 1, 15),
            end: late,
            actKind: ActKind.skipped,
            createdAt: DateTime(2024, 6, 1),
          ),
        ],
      );

      expect(find.text(_timeText(tester, early)), findsOneWidget);
      expect(find.text(_timeText(tester, late)), findsOneWidget);
      expect(find.text(_timeText(tester, middle)), findsNothing);
      expect(find.text(_dateText(tester, early)), findsNothing);
      expect(find.byType(DateAndTimeText), findsNWidgets(2));
    });

    testWidgets('shows start without end while one act is running',
        (tester) async {
      final start = DateTime(2024, 6, 1, 10);
      await pumpItem(
        tester,
        mem,
        acts: [
          savedAct(
            id: 1,
            memId: _memId,
            start: start,
            createdAt: DateTime(2024, 6, 1),
          ),
        ],
      );

      expect(find.text(_timeText(tester, start)), findsOneWidget);
      expect(find.text('~'), findsOneWidget);
      expect(find.byType(DateAndTimeText), findsOneWidget);
    });

    testWidgets('shows the running start after a finished act', (tester) async {
      final finishedStart = DateTime(2024, 6, 1, 9);
      final finishedEnd = DateTime(2024, 6, 1, 10);
      final runningStart = DateTime(2024, 6, 1, 16);
      await pumpItem(
        tester,
        mem,
        acts: [
          savedAct(
            id: 1,
            memId: _memId,
            start: finishedStart,
            end: finishedEnd,
            createdAt: DateTime(2024, 6, 1),
          ),
          savedAct(
            id: 2,
            memId: _memId,
            start: runningStart,
            createdAt: DateTime(2024, 6, 1),
          ),
        ],
      );

      expect(find.text(_timeText(tester, finishedStart)), findsOneWidget);
      expect(find.text(_timeText(tester, runningStart)), findsOneWidget);
      expect(find.text(_timeText(tester, finishedEnd)), findsNothing);
      expect(find.byType(DateAndTimeText), findsNWidgets(2));
    });

    testWidgets('shows dates outside date view', (tester) async {
      final start = DateTime(2024, 6, 2, 9);
      final end = DateTime(2024, 6, 20, 18, 30);
      await pumpItem(
        tester,
        mem,
        group: Period.aMonth,
        groupDate: DateTime(2024, 6, 1),
        acts: [
          savedAct(
            id: 1,
            memId: _memId,
            start: start,
            end: end,
            createdAt: DateTime(2024, 6, 2),
          ),
        ],
      );

      expect(find.text(_timeText(tester, start)), findsOneWidget);
      expect(find.text(_timeText(tester, end)), findsOneWidget);
      expect(find.text(_dateText(tester, start)), findsOneWidget);
      expect(find.text(_dateText(tester, end)), findsOneWidget);
    });

    testWidgets('shows state time only on today in date view', (tester) async {
      final running = ActiveAct(_memId, DateAndTime(2026, 10, 20, 9));

      await pumpItem(
        tester,
        mem,
        groupDate: _today(),
        latestAct: running,
      );
      expect(find.byType(LiveElapsedTimeText), findsOneWidget);

      await pumpItem(
        tester,
        mem,
        groupDate: DateTime(2024, 6, 1),
        latestAct: running,
        acts: [
          savedAct(
            id: 1,
            memId: _memId,
            start: DateTime.now().subtract(const Duration(minutes: 30)),
            createdAt: DateTime.now(),
          ),
        ],
      );
      expect(find.byType(LiveElapsedTimeText), findsNothing);
      expect(find.text('30 m 00 s'), findsNothing);
      expect(find.text('00 m 00 s'), findsOneWidget);

      await pumpItem(
        tester,
        mem,
        groupDate: DateTime(DateTime.now().year, DateTime.now().month, 1),
        group: Period.aMonth,
        latestAct: running,
      );
      expect(find.byType(LiveElapsedTimeText), findsNothing);
    });

    testWidgets('shows paused state time on today', (tester) async {
      await pumpItem(
        tester,
        mem,
        groupDate: _today(),
        latestAct: PausedAct(_memId, DateTime(2026, 10, 20, 9)),
      );

      expect(find.byType(LiveElapsedTimeText), findsOneWidget);
    });

    testWidgets(
        'shows that day count and the monthly target to the right of the total',
        (tester) async {
      const monthCount = 2;
      const dayCount = 1;
      final onTheDay = DateTime(2024, 6, 1, 10);
      // 6/1 で終わる直近1ヶ月の外で、暦月の中
      final laterInCalendarMonth = DateTime(2024, 6, 20, 10);
      final db = await _openMemoryDatabase();
      await _insertAct(db, memId: _memId, start: onTheDay);
      await _insertAct(db, memId: _memId, start: laterInCalendarMonth);
      await _insertAct(
        db,
        memId: _memId,
        start: DateTime(2024, 6, 15, 10),
        actKind: ActKind.skipped.name,
      );
      await _insertAct(db, memId: _memId, start: DateTime(2024, 7, 1, 10));
      await _insertAct(db,
          memId: _otherMemId, start: DateTime(2024, 6, 10, 10));

      await pumpItem(
        tester,
        mem,
        groupDate: DateTime(2024, 6, 1),
        target: _target(TargetUnit.count, 5),
        acts: [_finishedAct(onTheDay)],
      );

      expect(find.text('$dayCount'), findsOneWidget);
      expect(find.text('$monthCount'), findsNothing);
      expect(find.text(' / '), findsNWidgets(2));
      expect(find.text('5'), findsOneWidget);
      expect(find.text('m'), findsOneWidget);
      expect(find.text('0~'), findsNothing);
      expect(find.text('01 h 00 m'), findsOneWidget);
      expect(find.byType(LiveElapsedTimeText), findsNothing);
      final row = tester.getRect(
        find
            .ancestor(
              of: find.text('01 h 00 m'),
              matching: find.byType(Row),
            )
            .first,
      );
      expect(
          tester.getTopLeft(find.text('01 h 00 m')).dx, closeTo(row.left, 1));
      expect(
        tester.getTopRight(find.text('m')).dx,
        closeTo(row.right, 1),
      );
    });

    testWidgets('shows that day count and the weekly target on a day row',
        (tester) async {
      const weekCount = 2;
      const dayCount = 1;
      const targetValue = 3;
      final onTheDay = DateTime(2024, 6, 1, 10);
      // 月曜始まりの同じ週。6/1 で終わる直近7日の外
      final laterInCalendarWeek = DateTime(2024, 6, 2, 10);
      final db = await _openMemoryDatabase();
      await _insertAct(db, memId: _memId, start: onTheDay);
      await _insertAct(db, memId: _memId, start: laterInCalendarWeek);
      await _insertAct(
        db,
        memId: _memId,
        start: DateTime(2024, 5, 29, 10),
        actKind: ActKind.skipped.name,
      );
      await _insertAct(db, memId: _memId, start: DateTime(2024, 6, 3, 10));
      await _insertAct(db,
          memId: _otherMemId, start: DateTime(2024, 5, 28, 10));

      await pumpItem(
        tester,
        mem,
        groupDate: DateTime(2024, 6, 1),
        target: _target(
          TargetUnit.count,
          targetValue,
          period: Period.aWeek,
        ),
        acts: [_finishedAct(onTheDay)],
      );

      expect(find.text('$dayCount'), findsOneWidget);
      expect(find.text('$weekCount'), findsNothing);
      expect(find.text(' / '), findsNWidgets(2));
      expect(find.text('$targetValue'), findsOneWidget);
      expect(find.text('w'), findsOneWidget);
      expect(find.text('0~'), findsNothing);
    });

    testWidgets('shows that day recorded time over the time target',
        (tester) async {
      await pumpItem(
        tester,
        mem,
        groupDate: DateTime(2024, 6, 1),
        target: _target(
          TargetUnit.time,
          3 * 60 * 60,
          period: Period.aDay,
        ),
        dayAmount: (
          count: _count(_memId, 1),
          duration: _duration(_memId, const Duration(minutes: 30)),
        ),
      );

      expect(find.text('30 m 00 s'), findsOneWidget);
      expect(find.text('03 h 00 m'), findsOneWidget);
      expect(find.text('01 h 00 m'), findsOneWidget);
    });

    testWidgets('keeps month totals without state time', (tester) async {
      await pumpItem(
        tester,
        mem,
        groupDate: DateTime(2024, 6, 1),
        group: Period.aMonth,
        target: _target(TargetUnit.time, 3 * 60 * 60),
        latestAct: ActiveAct(_memId, DateAndTime(2026, 10, 20, 9)),
      );

      expect(find.byType(LiveElapsedTimeText), findsNothing);
      expect(find.text('01 h 00 m'), findsOneWidget);
      expect(find.text('03 h 00 m'), findsOneWidget);
      expect(find.text('30 m 00 s'), findsNothing);
    });

    testWidgets(
        'shows the group amount when the target period is longer than the group',
        (tester) async {
      await pumpItem(
        tester,
        mem,
        groupDate: DateTime(2024, 6, 1),
        group: Period.aMonth,
        target: _target(
          TargetUnit.time,
          3 * 60 * 60,
          period: Period.aYear,
        ),
      );

      expect(find.text('01 h 00 m'), findsOneWidget);
      expect(find.text('13 m 51 s~'), findsOneWidget);
      expect(find.text('03 h 00 m'), findsNothing);
      expect(find.text('y'), findsNothing);
    });
  });
}

const _otherMemId = 3;

Target _target(
  TargetUnit unit,
  int value, {
  Period period = Period.aMonth,
}) =>
    Target(
      memId: _memId,
      targetType: TargetType.equalTo,
      targetUnit: unit,
      value: value,
      period: period,
    );

SavedActEntityV1 _finishedAct(DateTime start) => savedAct(
      id: 1,
      memId: _memId,
      start: start,
      end: start.add(const Duration(hours: 1)),
      createdAt: start,
    );

Future<AppDatabase> _openMemoryDatabase() async {
  final db = AppDatabase.memory();
  await Migrator(db).createAll();
  DriftDatabaseAccessor.reset();
  Singleton.override<DriftDatabaseAccessor>(
    DriftDatabaseAccessor.withDatabase(db),
  );
  addTearDown(() async {
    await db.close();
    DriftDatabaseAccessor.reset();
  });
  final createdAt = DateTime(2024, 6, 1);
  Future<void> insertMem(int id, String name) => db.into(db.mems).insert(
        MemsCompanion.insert(
          id: Value(id),
          name: name,
          createdAt: createdAt,
        ),
      );
  await insertMem(_memId, _memName);
  await insertMem(_otherMemId, 'mem-b');
  return db;
}

Future<void> _insertAct(
  AppDatabase db, {
  required int memId,
  required DateTime start,
  String? actKind,
}) =>
    db.into(db.acts).insert(
          ActsCompanion.insert(
            memId: memId,
            createdAt: start,
            start: Value(start),
            end: Value(start.add(const Duration(hours: 1))),
            actKind: Value(actKind),
          ),
        );

String _timeText(WidgetTester tester, DateTime dateTime) =>
    TimeOfDay.fromDateTime(dateTime).format(
      tester.element(find.byType(TotalActTimeListItem)),
    );

String _dateText(WidgetTester tester, DateTime dateTime) =>
    MaterialLocalizations.of(
      tester.element(find.byType(TotalActTimeListItem)),
    ).formatCompactDate(dateTime);
