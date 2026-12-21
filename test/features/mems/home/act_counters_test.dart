import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/databases/database.dart' hide Act, Mem;
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/act_repository.dart';
import 'package:mem/features/acts/act_service.dart';
import 'package:mem/features/acts/client.dart';
import 'package:mem/features/mems/home/act_counter_tile.dart';
import 'package:mem/features/mems/home/act_counters.dart';
import 'package:mem/features/mems/home/habitual_mems.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/home_screen.dart';
import 'package:mem/values/dimens.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../entity_factories.dart';
import '../../acts/skip_act_by_states_test.mocks.dart';

class _FakeMemEntities extends MemEntities {
  final Iterable<MemEntity> _state;

  _FakeMemEntities(this._state);

  @override
  Iterable<MemEntity> build() => _state;

  @override
  Future<void> loadMemList({bool? archived, bool? done}) async {}
}

class _FakeStartOfDay extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) =>
      const TimeOfDay(hour: 9, minute: 0);
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  late AppDatabase db;
  final createdAt = DateTime(2024, 6, 1);
  const startOfDay = TimeOfDay(hour: 9, minute: 0);

  setUp(() async {
    setOnTest(true);
    db = AppDatabase.memory();
    await Migrator(db).createAll();
    DriftDatabaseAccessor.reset();
    Singleton.reset<ActQueryService>();
    Singleton.reset<ActRepository>();
    Singleton.reset<MemRepository>();
    ActService.resetSingleton();
    ActsClient.resetSingleton();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(db),
    );
    final mockNotification = MockNotificationClient();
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
  });

  tearDown(() async {
    await db.close();
    DriftDatabaseAccessor.reset();
    Singleton.reset<ActQueryService>();
    Singleton.reset<ActRepository>();
    Singleton.reset<MemRepository>();
    ActService.resetSingleton();
    ActsClient.resetSingleton();
    setOnTest(false);
  });

  Future<int> insertMem(String name) async =>
      (await db.into(db.mems).insertReturning(
                MemsCompanion.insert(name: name, createdAt: createdAt),
              ))
          .id;

  Future<void> insertAct(int memId, DateTime start, DateTime end) =>
      db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: createdAt,
              start: Value(start),
              end: Value(end),
              actKind: const Value('finished'),
            ),
          );

  DateTime todayAt(int hour, [int minute = 0]) {
    final startOfToday = DateTimeExt.startOfToday(startOfDay);
    return DateTime(
      startOfToday.year,
      startOfToday.month,
      startOfToday.day,
      hour,
      minute,
    );
  }

  MemEntity mem(
    int id,
    String name, {
    Act? latestAct,
    DateTime? archivedAt,
    DateTime? notifyOn,
  }) =>
      savedMem(
        id: id,
        name: name,
        createdAt: createdAt,
        updatedAt: createdAt,
        latestAct: latestAct,
        archivedAt: archivedAt,
        notifyOn: notifyOn,
        notifyAt: notifyOn,
      );

  Future<void> pumpHome(
    WidgetTester tester,
    List<MemEntity> mems, {
    required String shownMemIds,
    List<HabitualMem> habitualMems = const [],
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferenceProvider(startOfDayKey).overrideWith(
            () => _FakeStartOfDay(),
          ),
          preferenceProvider(homeActCounterMemIdsKey).overrideWithValue(
            shownMemIds,
          ),
          memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
          habitualMemsProvider.overrideWith((ref) async => habitualMems),
        ],
        child: MaterialApp(
          home: HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder tileOf(String name) => find.ancestor(
        of: find.text(name),
        matching: find.byType(ActCounterTile),
      );

  test('provider selects a flagged mem', () {
    final container = ProviderContainer(
      overrides: [
        preferenceProvider(homeActCounterMemIdsKey).overrideWithValue('1'),
        memEntitiesProvider.overrideWith(
          () => _FakeMemEntities([mem(1, 'Water')]),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(
      [
        for (final item in container.read(homeActCounterMemsProvider)) item.id,
      ],
      [1],
    );
  });

  testWidgets(
    'shows today count, last act time, and name for a flagged mem',
    (tester) async {
      const name = 'Water';
      // 件。目標が無くても当日の Act を数える
      const todayActCount = 2;
      // 時。一日の開始より後なので、この暦日の Act になる
      const afterStartHour = 10;
      final firstStart = todayAt(afterStartHour);
      final lastEnd = firstStart.add(const Duration(hours: 2, minutes: 15));
      final memId = await insertMem(name);
      await insertAct(
        memId,
        firstStart,
        firstStart.add(const Duration(minutes: 20)),
      );
      await insertAct(
        memId,
        lastEnd.subtract(const Duration(minutes: 15)),
        lastEnd,
      );

      await pumpHome(
        tester,
        [
          mem(
            memId,
            name,
            latestAct: FinishedAct(
              memId,
              DateAndTime.from(
                lastEnd.subtract(const Duration(minutes: 15)),
                timeOfDay: lastEnd.subtract(const Duration(minutes: 15)),
              ),
              DateAndTime.from(lastEnd, timeOfDay: lastEnd),
            ),
          ),
        ],
        shownMemIds: '$memId',
      );

      final tile = tileOf(name);
      expect(tile, findsOneWidget);
      expect(
        find.descendant(of: tile, matching: find.text('$todayActCount')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tile,
          matching: find.text(
            TimeOfDay.fromDateTime(lastEnd).format(
              tester.element(tile),
            ),
          ),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.descendant(of: tile, matching: find.text(name)))
            .maxLines,
        1,
      );
    },
  );

  testWidgets(
    'shows --:-- when the flagged mem has no last act',
    (tester) async {
      const name = 'Water';
      final memId = await insertMem(name);

      await pumpHome(
        tester,
        [mem(memId, name)],
        shownMemIds: '$memId',
      );

      final tile = tileOf(name);
      expect(tile, findsOneWidget);
      expect(
        find.descendant(of: tile, matching: find.text('0')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text(missingLastActTime)),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'hides tiles when no mem is flagged',
    (tester) async {
      const name = 'Water';
      final memId = await insertMem(name);

      await pumpHome(
        tester,
        [mem(memId, name)],
        shownMemIds: '',
      );

      expect(find.text(name), findsNothing);
      expect(find.byType(Card), findsNothing);
    },
  );

  testWidgets(
    'hides a flagged mem that is archived or missing from the list',
    (tester) async {
      const archivedName = 'Archived';
      const shownName = 'Shown';
      final archivedId = await insertMem(archivedName);
      final shownId = await insertMem(shownName);
      // 一覧に無い id。消した Mem のフラグが残っても出さない
      const missingMemId = 99;

      await pumpHome(
        tester,
        [
          mem(
            archivedId,
            archivedName,
            archivedAt: createdAt,
          ),
          mem(shownId, shownName),
        ],
        shownMemIds: '$archivedId,$shownId,$missingMemId',
      );

      expect(find.text(archivedName), findsNothing);
      expect(tileOf(shownName), findsOneWidget);
      expect(find.byType(Card), findsOneWidget);
    },
  );

  testWidgets(
    'orders tiles by mem id',
    (tester) async {
      final firstId = await insertMem('First');
      final secondId = await insertMem('Second');

      await pumpHome(
        tester,
        [
          mem(secondId, 'Second'),
          mem(firstId, 'First'),
        ],
        shownMemIds: '$secondId,$firstId',
      );

      expect(
        tester.getTopLeft(tileOf('First')).dx,
        lessThan(tester.getTopLeft(tileOf('Second')).dx),
      );
    },
  );

  testWidgets(
    'keeps the smaller mem id on the left when due dates or act states differ',
    (tester) async {
      const smallerName = 'Smaller';
      const largerName = 'Larger';
      // 時。一日の開始より後なので、期限の暦日がずれない
      const dueHour = 10;
      // 期限。一覧順なら期限が早い方が先に来る
      final earlierDue = DateTime(2020, 1, 1, dueHour);
      // 期限。id が小さくても、一覧順では後ろになる
      final laterDue = DateTime(2030, 1, 1, dueHour);
      final startOfToday = DateTimeExt.startOfToday(startOfDay);
      final smallerId = await insertMem(smallerName);
      final largerId = await insertMem(largerName);
      final startedAt = todayAt(dueHour);

      await pumpHome(
        tester,
        [
          mem(
            largerId,
            largerName,
            latestAct: ActiveAct(
              largerId,
              DateAndTime.from(startedAt, timeOfDay: startedAt),
            ),
            notifyOn: earlierDue,
          ).withDueAt(startOfToday),
          mem(
            smallerId,
            smallerName,
            notifyOn: laterDue,
          ).withDueAt(startOfToday),
        ],
        shownMemIds: '$largerId,$smallerId',
      );

      expect(
        tester.getTopLeft(tileOf(smallerName)).dx,
        lessThan(tester.getTopLeft(tileOf(largerName)).dx),
      );
    },
  );

  testWidgets(
    'keeps tile order after a tap increments the today count',
    (tester) async {
      const smallerName = 'Smaller';
      const largerName = 'Larger';
      // 時。一日の開始より後なので、期限の暦日がずれない
      const dueHour = 10;
      // 期限。一覧順なら期限が早い方が先に来る
      final earlierDue = DateTime(2020, 1, 1, dueHour);
      // 期限。id が小さくても、一覧順では後ろになる
      final laterDue = DateTime(2030, 1, 1, dueHour);
      // 件。タップ前は当日の Act が無い
      const countBeforeTap = 0;
      // 件。タップで Finish が1件足す
      const countAfterTap = 1;
      final startOfToday = DateTimeExt.startOfToday(startOfDay);
      final smallerId = await insertMem(smallerName);
      final largerId = await insertMem(largerName);

      await pumpHome(
        tester,
        [
          mem(
            largerId,
            largerName,
            notifyOn: earlierDue,
          ).withDueAt(startOfToday),
          mem(
            smallerId,
            smallerName,
            notifyOn: laterDue,
          ).withDueAt(startOfToday),
        ],
        shownMemIds: '$largerId,$smallerId',
      );

      expect(
        tester.getTopLeft(tileOf(smallerName)).dx,
        lessThan(tester.getTopLeft(tileOf(largerName)).dx),
      );
      expect(
        find.descendant(
          of: tileOf(largerName),
          matching: find.text('$countBeforeTap'),
        ),
        findsOneWidget,
      );

      await tester.tap(tileOf(largerName));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: tileOf(largerName),
          matching: find.text('$countAfterTap'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(tileOf(smallerName)).dx,
        lessThan(tester.getTopLeft(tileOf(largerName)).dx),
      );
    },
  );

  testWidgets(
    'sizes a single tile to about a quarter of the home width',
    (tester) async {
      const name = 'Water';
      // px。段の横余白とタイル間の分だけ、ホーム幅の 1/4 からずれる
      const quarterWidthTolerance = 32.0;
      final memId = await insertMem(name);

      await pumpHome(
        tester,
        [mem(memId, name)],
        shownMemIds: '$memId',
      );

      final homeWidth = tester.getSize(find.byType(ListView)).width;
      expect(
        tester.getSize(tileOf(name)).width,
        closeTo(
          homeWidth / homeActCounterTileColumnCount,
          quarterWidthTolerance,
        ),
      );
    },
  );

  testWidgets(
    'places act counters below overdue mems and above habitual mems',
    (tester) async {
      const counterName = 'Water';
      const overdueName = 'Overdue';
      const habitualName = 'Habit';
      final counterId = await insertMem(counterName);
      // id。フラグした Mem と重ならない
      const overdueMemId = 20;
      // id。フラグした Mem と期限切れの Mem と重ならない
      const habitualMemId = 30;
      final overdueMem = mem(
        overdueMemId,
        overdueName,
        notifyOn: DateTime(2020, 1, 1, 10),
      ).withDueAt(DateTimeExt.startOfToday(startOfDay));
      final habitualMem = mem(habitualMemId, habitualName);

      await pumpHome(
        tester,
        [
          mem(counterId, counterName),
          overdueMem,
          habitualMem,
        ],
        shownMemIds: '$counterId',
        habitualMems: [
          HabitualMem.of(
            habitualMem,
            HabitualRank.of(
              sameWeekdayTime: const Duration(minutes: 1),
              sameWeekdayCount: 1,
              totalTime: const Duration(minutes: 1),
              totalCount: 1,
            ),
          ),
        ],
      );

      expect(find.text(overdueName), findsOneWidget);
      expect(tileOf(counterName), findsOneWidget);
      expect(find.text(habitualName), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(overdueName)).dy,
        lessThan(tester.getTopLeft(tileOf(counterName)).dy),
      );
      expect(
        tester.getTopLeft(tileOf(counterName)).dy,
        lessThan(tester.getTopLeft(find.text(habitualName)).dy),
      );
    },
  );

  testWidgets(
    'wraps the tile after a full row onto the next row',
    (tester) async {
      final names = [
        for (var index = 0; index < homeActCounterTileColumnCount + 1; index++)
          'Tile$index',
      ];
      final ids = [
        for (final name in names) await insertMem(name),
      ];

      await pumpHome(
        tester,
        [
          for (var index = 0; index < names.length; index++)
            mem(ids[index], names[index]),
        ],
        shownMemIds: ids.join(','),
      );

      expect(
        tester.getTopLeft(tileOf(names.last)).dy,
        greaterThan(tester.getTopLeft(tileOf(names.first)).dy),
      );
    },
  );

  testWidgets(
    'increments today count and updates last act time when a tile is tapped',
    (tester) async {
      const name = 'Water';
      // 件。タップ前は当日の Act が無い
      const countBeforeTap = 0;
      // 件。タップで Finish が1件足す
      const countAfterTap = 1;
      final memId = await insertMem(name);

      await pumpHome(
        tester,
        [mem(memId, name)],
        shownMemIds: '$memId',
      );

      final tile = tileOf(name);
      expect(
        find.descendant(of: tile, matching: find.text('$countBeforeTap')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text(missingLastActTime)),
        findsOneWidget,
      );

      await tester.tap(tile);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
            of: tileOf(name), matching: find.text('$countAfterTap')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tileOf(name),
          matching: find.text(missingLastActTime),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'pull to refresh reloads the tile today count',
    (tester) async {
      // px。中身が短くても overscroll して RefreshIndicator が走る
      const reloadFlingDistance = 300.0;
      // px/秒。引き下げとして扱われる速度
      const reloadFlingSpeed = 1000.0;
      // RefreshIndicator が閉じるまで。pumpAndSettle はインジケータが残ると終わらない
      const refreshIndicatorSettle = Duration(seconds: 1);
      const name = 'Water';
      // 件。引き下げ前は当日の Act が無い
      const countBeforeReload = 0;
      // 件。画面の外で1件足したあと、引き下げで読み直す
      const countAfterReload = 1;
      // 時。一日の開始より後なので、この暦日の Act になる
      const afterStartHour = 10;
      final memId = await insertMem(name);

      await pumpHome(
        tester,
        [mem(memId, name)],
        shownMemIds: '$memId',
      );

      expect(
        find.descendant(
          of: tileOf(name),
          matching: find.text('$countBeforeReload'),
        ),
        findsOneWidget,
      );

      final start = todayAt(afterStartHour);
      await insertAct(
        memId,
        start,
        start.add(const Duration(minutes: 15)),
      );
      await tester.pump();

      expect(
        find.descendant(
          of: tileOf(name),
          matching: find.text('$countBeforeReload'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tileOf(name),
          matching: find.text('$countAfterReload'),
        ),
        findsNothing,
      );

      await tester.fling(
        find.byType(ListView),
        const Offset(0, reloadFlingDistance),
        reloadFlingSpeed,
      );
      await tester.pump();
      await tester.pump(refreshIndicatorSettle);
      await tester.pump(refreshIndicatorSettle);

      expect(
        find.descendant(
          of: tileOf(name),
          matching: find.text('$countAfterReload'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tileOf(name),
          matching: find.text('$countBeforeReload'),
        ),
        findsNothing,
      );
    },
  );
}
