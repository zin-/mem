import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem, Routine;
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notifications_page.dart';
import 'package:mem/features/mem_notifications/weekday_schedule_view.dart';
import 'package:mem/features/mems/detail/actions.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/target_repository.dart';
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

// 時と分。0:00 は保存した 9:30 と違うので、Routine を読んでいなければこの時刻になる
const _emptyHour = 0;
const _emptyMinute = 0;

// 時と分。9:30 は時も分も 0 ではないので、どちらかを落とすと失敗する
const _morningHour = 9;
const _morningMinute = 30;
const _morning = TimeOfDay(hour: _morningHour, minute: _morningMinute);

// 時と分。18:15 は 9:30 と違うので、編集したと分かる
const _eveningHour = 18;
const _eveningMinute = 15;
const _evening = TimeOfDay(hour: _eveningHour, minute: _eveningMinute);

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

  Future<int> saveMorningMonday() async {
    final saved = await MemService().save(
      (
        MemViewData(Mem(null, 'habit', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      routine: () => Routine.of(
        timeOfDay: _morning,
        weekdays: {DateTime.monday},
      ),
    );
    return saved.$4.id;
  }

  TimeOfDayTextFormField timeField(WidgetTester tester, int weekday) =>
      tester.widget<TimeOfDayTextFormField>(
        find.descendant(
          of: find.byKey(keyWeekdayTime(weekday)),
          matching: find.byType(TimeOfDayTextFormField),
        ),
      );

  testWidgets(
      'edits the time and weekdays as a routine and saves them after leaving',
      (tester) async {
    final memId = await saveMorningMonday();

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

    expect(timeField(tester, DateTime.monday).timeOfDay, _morning);
    expect(find.byKey(keyWeekdayScheduleRow(DateTime.friday)), findsNothing);

    timeField(tester, DateTime.monday).onChanged(null);
    await tester.pump();

    await tester.tap(find.byKey(keyAddWeekday));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(keyAddWeekdayChoice(DateTime.friday)));
    await tester.pumpAndSettle();
    timeField(tester, DateTime.friday).onChanged(_evening);
    await tester.pump();

    // 保存は詳細の FAB。通知画面を閉じたあとも編集が残る
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SizedBox.shrink(),
      ),
    );

    await container.read(saveMem(memId));

    final reloaded = await repository.shipById(memId);
    expect(reloaded.routine?.clockOn(DateTime.friday), _evening);
    expect(reloaded.routine?.clockOn(DateTime.monday), isNull);
    expect(reloaded.routine?.weekdays, {DateTime.friday});
  });
}
