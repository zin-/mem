import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem, Reminder, Routine;
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/after_act_started_notification_view.dart';
import 'package:mem/features/mem_notifications/mem_notifications_page.dart';
import 'package:mem/features/mems/detail/actions.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/time_text_form_field.dart';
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

// 時と分。保存した経過とは別。Routine の一日の始まりとしてだけ使う
const _emptyHour = 0;
const _emptyMinute = 0;

// 分。開始から 15 分。45 分とは違うので、編集したと分かる
const _elapsedMinutes = 15;
const _elapsed = Duration(minutes: _elapsedMinutes);

// 分。15 分とは違う
const _replacedMinutes = 45;
const _replaced = Duration(minutes: _replacedMinutes);

// 開始後の既定とは別の文言。保存済みだと分かる
const _customMessage = "Still going?";

// 既定とも保存済みとも違う。編集した文が残る
const _replacedMessage = "Wrap up?";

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

  Future<int> saveAfterStarted() async {
    final saved = await MemService().save(
      (
        MemViewData(Mem(null, 'habit', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      reminders: [
        Reminder.of(
          kind: ReminderKind.afterActStarted,
          elapsed: _elapsed,
          message: _customMessage,
        )!,
      ],
    );
    return saved.$4.id;
  }

  Future<void> pumpPage(WidgetTester tester, int memId) async {
    tester.view.physicalSize = const Size(800, 800);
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

  testWidgets(
      'edits the elapsed and message as a reminder and saves them after leaving',
      (tester) async {
    final memId = await saveAfterStarted();
    await pumpPage(tester, memId);

    expect(
      tester
          .widget<TimeTextFormField>(find.byType(TimeTextFormField))
          .secondsOfTime,
      _elapsed.inSeconds,
    );
    expect(find.text(_customMessage), findsOneWidget);

    await tester.enterText(find.text(_customMessage), _replacedMessage);
    await tester.pump();

    await tester.tap(
      find.descendant(
        of: find.byKey(keyMemAfterActStartedNotification),
        matching: find.byIcon(Icons.add),
      ),
    );
    await tester.pumpAndSettle();
    tester
        .widget<CupertinoPicker>(find.byType(CupertinoPicker).at(1))
        .scrollController!
        .jumpToItem(_replacedMinutes);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TimeTextFormField>(find.byType(TimeTextFormField))
          .secondsOfTime,
      _replaced.inSeconds,
    );

    await leavePage(tester);
    await container.read(saveMem(memId));

    final reloaded = await repository.shipById(memId);
    expect(reloaded.reminders.single.kind, ReminderKind.afterActStarted);
    expect(reloaded.reminders.single.elapsed, _replaced);
    expect(reloaded.reminders.single.message, _replacedMessage);
  });

  testWidgets('clears the reminder and saves that absence after leaving',
      (tester) async {
    final memId = await saveAfterStarted();
    await pumpPage(tester, memId);

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump();

    await leavePage(tester);
    await container.read(saveMem(memId));

    final reloaded = await repository.shipById(memId);
    expect(reloaded.reminders, isEmpty);
    expect(await db.select(db.reminders).get(), isEmpty);
  });
}
