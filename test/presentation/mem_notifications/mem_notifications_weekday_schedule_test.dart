import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem, Rate, Routine;
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/after_act_started_notification_view.dart';
import 'package:mem/features/mem_notifications/mem_notifications_page.dart';
import 'package:mem/features/mem_notifications/mem_notifications_view.dart';
import 'package:mem/features/mem_notifications/weekday_schedule_view.dart';
import 'package:mem/features/mems/detail/actions.dart';
import 'package:mem/features/mems/detail/body.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/features/targets/target_view.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/time_of_day_view.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mockito/mockito.dart';

class _FakePreference extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) =>
      const TimeOfDay(hour: _emptyHour, minute: _emptyMinute);
}

class _SilentNotifications extends Mock implements NotificationClient {
  @override
  Future<void> discardShownReminders(int memId) async {}

  @override
  Future<DateTime?> registerMemNotifications(Mem mem, {DateTime? now}) async =>
      null;
}

// 時と分。0:00 は保存した時刻と違うので、Routine を読んでいなければこの時刻になる
const _emptyHour = 0;
const _emptyMinute = 0;

// 時と分。9:00 は月曜の枠。10:00 とは違う
const _mondayHour = 9;
const _mondayClock = TimeOfDay(hour: _mondayHour, minute: _emptyMinute);

// 時と分。10:00 は火曜の枠。9:00 とは違う
const _tuesdayHour = 10;
const _tuesdayClock = TimeOfDay(hour: _tuesdayHour, minute: _emptyMinute);

// 時と分。11:00 は編集後の火曜。10:00 とは違う
const _editedTuesdayHour = 11;
const _editedTuesdayClock =
    TimeOfDay(hour: _editedTuesdayHour, minute: _emptyMinute);

// 回。月曜の1日1回
const _mondayCount = 1;
// 回。火曜の1日2回。月曜とは違う
const _tuesdayCount = 2;
// 回。編集後の火曜。2 とは違う
const _editedTuesdayCount = 3;
// 回。週3回。曜日行の1日回数とは別の Rate
const _weeklyCount = 3;
// 回。一生の5回
const _lifetimeCount = 5;
// 日。1日の回数 Rate の期間
const _oneDay = 1;

void main() {
  late AppDatabase db;
  late MemRepository repository;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase.memory();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(db),
    );
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
    MemService.resetSingleton();
    MemClient.resetSingleton();
    repository = MemRepository();

    MemClient(
      memService: MemService(),
      notificationClient: _SilentNotifications(),
    );

    container = ProviderContainer(
      overrides: [
        preferenceProvider(startOfDayKey).overrideWith(
          () => _FakePreference(),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await DriftRepository.close();
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
    MemService.resetSingleton();
    MemClient.resetSingleton();
  });

  Rate dailyCount(int amount, {Iterable<int> weekdays = const []}) => Rate(
        type: TargetType.equalTo,
        periodUnitCount: _oneDay,
        unit: TargetUnit.count,
        amount: amount,
        periodUnit: PeriodUnit.day,
        weekdays: weekdays,
      );

  Future<int> saveMondayTuesday() async {
    final saved = await MemService().save(
      (
        MemViewData(Mem(null, 'habit', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      routine: () => Routine.of(
        weekdays: {DateTime.monday, DateTime.tuesday},
        weekdayTimes: {
          DateTime.monday: _mondayClock,
          DateTime.tuesday: _tuesdayClock,
        },
      ),
      rates: [
        dailyCount(_mondayCount, weekdays: {DateTime.monday}),
        dailyCount(_tuesdayCount, weekdays: {DateTime.tuesday}),
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: _oneDay,
          unit: TargetUnit.count,
          amount: _weeklyCount,
          periodUnit: PeriodUnit.week,
        ),
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: _lifetimeCount,
          unit: TargetUnit.count,
          amount: null,
          periodUnit: PeriodUnit.all,
        ),
      ],
    );
    return saved.$4.id;
  }

  Future<void> pumpPage(WidgetTester tester, int memId) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: MemNotificationsPage(memId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> leavePage(WidgetTester tester) async {
    // 保存は詳細の FAB。通知画面を閉じたあとも編集が残る
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SizedBox.shrink(),
      ),
    );
  }

  TimeOfDay? timeOn(WidgetTester tester, int weekday) => tester
      .widget<TimeOfDayTextFormField>(
        find.descendant(
          of: find.byKey(keyWeekdayTime(weekday)),
          matching: find.byType(TimeOfDayTextFormField),
        ),
      )
      .timeOfDay;

  String countOn(WidgetTester tester, int weekday) {
    final field = tester.widget<TextFormField>(
      find.descendant(
        of: find.byKey(keyWeekdayCount(weekday)),
        matching: find.byType(TextFormField),
      ),
    );
    return field.controller?.text ?? field.initialValue ?? '';
  }

  testWidgets(
      'shows weekday rows in locale order with time and daily count, remaining rates, and the reminder',
      (tester) async {
    final memId = await saveMondayTuesday();
    await pumpPage(tester, memId);

    expect(
      tester
          .widgetList<WeekdayScheduleRow>(find.byType(WeekdayScheduleRow))
          .map((row) => row.weekday),
      [
        DateTime.monday,
        DateTime.tuesday,
      ],
    );
    expect(timeOn(tester, DateTime.monday), _mondayClock);
    expect(timeOn(tester, DateTime.tuesday), _tuesdayClock);
    expect(find.byKey(keyWeekdayScheduleRow(DateTime.wednesday)), findsNothing);
    expect(countOn(tester, DateTime.monday), '$_mondayCount');
    expect(countOn(tester, DateTime.tuesday), '$_tuesdayCount');

    expect(find.byType(TargetText), findsOneWidget);
    expect(find.byKey(keyRateRow(0)), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(keyRateRow(0)),
        matching: find.text(PeriodUnit.week.name),
      ),
      findsOneWidget,
    );
    expect(find.byKey(keyLifetimeRow), findsOneWidget);
    expect(find.byKey(keyMemAfterActStartedNotification), findsOneWidget);
    expect(find.byType(TimeOfDayTextFormField), findsNWidgets(2));
    expect(find.byKey(keyAddWeekday), findsOneWidget);
  });

  testWidgets('adds an unused weekday and can remove it', (tester) async {
    final memId = await saveMondayTuesday();
    await pumpPage(tester, memId);

    await tester.tap(find.byKey(keyAddWeekday));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(keyAddWeekdayChoice(DateTime.wednesday)));
    await tester.pumpAndSettle();

    expect(find.byKey(keyWeekdayScheduleRow(DateTime.wednesday)), findsOneWidget);
    expect(timeOn(tester, DateTime.wednesday), isNull);
    expect(countOn(tester, DateTime.wednesday), '0');

    await tester.tap(find.byKey(keyDeleteWeekday(DateTime.wednesday)));
    await tester.pumpAndSettle();

    expect(find.byKey(keyWeekdayScheduleRow(DateTime.wednesday)), findsNothing);
  });

  testWidgets(
      'shows the same time and daily count on every selected weekday of existing data',
      (tester) async {
    final saved = await MemService().save(
      (
        MemViewData(Mem(null, 'habit', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      routine: () => Routine.of(
        timeOfDay: _mondayClock,
        weekdays: {DateTime.monday, DateTime.tuesday},
      ),
      rates: [dailyCount(_mondayCount)],
    );
    await pumpPage(tester, saved.$4.id);

    expect(timeOn(tester, DateTime.monday), _mondayClock);
    expect(timeOn(tester, DateTime.tuesday), _mondayClock);
    expect(timeOn(tester, DateTime.wednesday), isNull);
    expect(countOn(tester, DateTime.monday), '$_mondayCount');
    expect(countOn(tester, DateTime.tuesday), '$_mondayCount');
    expect(countOn(tester, DateTime.wednesday), '$_mondayCount');
    expect(find.byType(WeekdayScheduleRow), findsNWidgets(7));
    expect(find.byKey(keyAddWeekday), findsNothing);
  });

  testWidgets(
      'edits weekday time and count and remaining rates, then saves after leaving',
      (tester) async {
    final memId = await saveMondayTuesday();
    await pumpPage(tester, memId);

    tester
        .widget<TimeOfDayTextFormField>(
          find.descendant(
            of: find.byKey(keyWeekdayTime(DateTime.tuesday)),
            matching: find.byType(TimeOfDayTextFormField),
          ),
        )
        .onChanged(_editedTuesdayClock);
    await tester.pump();

    await tester.enterText(
      find.descendant(
        of: find.byKey(keyWeekdayCount(DateTime.tuesday)),
        matching: find.byType(TextFormField),
      ),
      '$_editedTuesdayCount',
    );
    await tester.pump();

    await tester.enterText(
      find.descendant(
        of: find.byKey(keyRateAmount(0)),
        matching: find.byType(TextFormField),
      ),
      '${_weeklyCount + _mondayCount}',
    );
    await tester.pump();

    await leavePage(tester);
    await container.read(saveMem(memId));

    final reloaded = await repository.shipById(memId);
    expect(reloaded.routine?.timeOn(DateTime(2026, 12, 14)), _mondayClock);
    expect(
        reloaded.routine?.timeOn(DateTime(2026, 12, 15)), _editedTuesdayClock);
    expect(
      reloaded.rates
          .singleWhere(
            (rate) =>
                rate.isOneDayCount && rate.weekdays.contains(DateTime.monday),
          )
          .amount,
      _mondayCount,
    );
    expect(
      reloaded.rates
          .singleWhere(
            (rate) =>
                rate.isOneDayCount && rate.weekdays.contains(DateTime.tuesday),
          )
          .amount,
      _editedTuesdayCount,
    );
    expect(
      reloaded.rates
          .singleWhere((rate) => rate.periodUnit == PeriodUnit.week)
          .amount,
      _weeklyCount + _mondayCount,
    );
    expect(
      reloaded.rates
          .singleWhere((rate) => rate.periodUnit == PeriodUnit.all)
          .periodUnitCount,
      _lifetimeCount,
    );
  });

  testWidgets('detail body omits TargetText', (tester) async {
    final memId = await saveMondayTuesday();
    await container.read(memEntitiesProvider.notifier).loadByMemId(memId);

    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: MemDetailBody(memId),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TargetText), findsNothing);
    expect(find.byType(MemNotificationsView), findsOneWidget);
  });
}
