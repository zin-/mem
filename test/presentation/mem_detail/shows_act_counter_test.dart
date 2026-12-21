import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/databases/database.dart' hide Mem;
import 'package:mem/features/logger/log.dart';
import 'package:mem/features/logger/log_repository.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/detail/app_bar/archive_mem_action.dart';
import 'package:mem/features/mems/detail/page.dart';
import 'package:mem/features/mems/home_act_counter_mem_ids.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/enable_act_counter.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/settings/constants.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference.dart';
import 'package:mem/features/settings/preference/repository.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/acts/skip_act_by_states_test.mocks.dart';
import '../../helpers.mocks.dart';

final _l10n = lookupAppLocalizations(const Locale('ja'));

void main() {
  final mockedLoggerWrapper = MockLoggerWrapper();
  final mockedSentryWrapper = MockSentryWrapper();
  final mockedPreferenceRepository = MockPreferenceRepository();

  PreferenceRepository(mock: mockedPreferenceRepository);

  var storedHomeActCounterMemIds = defaultHomeActCounterMemIds;

  setUp(() {
    reset(mockedLoggerWrapper);
    reset(mockedSentryWrapper);
    reset(mockedPreferenceRepository);
    when(mockedLoggerWrapper.log(any, any, any, any)).thenReturn(null);
    when(mockedSentryWrapper.captureException(any, any))
        .thenAnswer((_) async => 'test');

    LogRepository(mockedLoggerWrapper, mockedSentryWrapper);
    LogService(level: Level.info);

    storedHomeActCounterMemIds = defaultHomeActCounterMemIds;
    when(mockedPreferenceRepository.shipByKey(startOfDayKey)).thenAnswer(
      (_) async => PreferenceEntity(startOfDayKey, defaultStartOfDay),
    );
    when(mockedPreferenceRepository.shipByKey(homeActCounterMemIdsKey))
        .thenAnswer(
      (_) async => PreferenceEntity(
        homeActCounterMemIdsKey,
        storedHomeActCounterMemIds,
      ),
    );
    when(mockedPreferenceRepository.receive(any))
        .thenAnswer((invocation) async {
      final entity = invocation.positionalArguments.single as PreferenceEntity;
      if (entity.key.value == homeActCounterMemIdsKey.value) {
        storedHomeActCounterMemIds = entity.value as String;
      }
      return true;
    });

    SharedPreferences.setMockInitialValues({});
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(AppDatabase.memory()),
    );
    MemClient.resetSingleton();
    final notifications = MockNotificationClient();
    when(notifications.cancelMemNotifications(any)).thenAnswer((_) async {});
    when(notifications.registerMemNotifications(any))
        .thenAnswer((_) async => null);
    when(notifications.discardShownReminders(any)).thenAnswer((_) async {});
    MemClient(notificationClient: notifications);
  });

  tearDown(() async {
    MemClient.resetSingleton();
    await DriftRepository.close();
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
  });

  Future<MemEntity> insertMem(String name) =>
      MemRepository().receive(Mem(null, name, null, null));

  Future<void> settle(WidgetTester tester) => tester.pumpAndSettle(
        const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 10),
      );

  Future<void> pumpDetail(WidgetTester tester, int? memId) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MemDetailPage(memId),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> openDetailMenu(WidgetTester tester) async {
    await tester.tap(find.byType(PopupMenuButton));
    await settle(tester);
  }

  Switch showsActCounterSwitch(WidgetTester tester) => tester.widget<Switch>(
        find.byKey(keyShowsActCounterSwitch),
      );

  testWidgets('new mem does not show the home counter switch', (tester) async {
    await pumpDetail(tester, null);

    expect(find.text(_l10n.showsActCounterLabel), findsNothing);
    expect(find.byKey(keyShowsActCounterSwitch), findsNothing);
    expect(find.byType(PopupMenuButton), findsNothing);
  });

  testWidgets('saved mem shows the home counter switch off by default',
      (tester) async {
    final mem = await insertMem('plain');

    await pumpDetail(tester, mem.id);

    expect(find.byKey(keyShowsActCounterSwitch), findsNothing);

    await openDetailMenu(tester);

    expect(find.text(_l10n.showsActCounterLabel), findsOneWidget);
    expect(showsActCounterSwitch(tester).value, isFalse);
    expect(showsActCounterSwitch(tester).onChanged, isNotNull);
    expect(
      tester.getTopLeft(find.byKey(keyShowsActCounterSwitch)).dy,
      lessThan(tester.getTopLeft(find.byKey(keyArchiveMem)).dy),
    );
  });

  testWidgets('saved mem shows the stored home counter switch', (tester) async {
    final mem = await insertMem('shown');
    storedHomeActCounterMemIds = '${mem.id}';

    await pumpDetail(tester, mem.id);
    await openDetailMenu(tester);

    expect(showsActCounterSwitch(tester).value, isTrue);
  });

  testWidgets('toggle writes the home counter preference without save',
      (tester) async {
    final mem = await insertMem('plain');

    await pumpDetail(tester, mem.id);
    await openDetailMenu(tester);
    expect(showsActCounterSwitch(tester).value, isFalse);

    await tester.tap(find.byKey(keyShowsActCounterSwitch));
    await settle(tester);
    expect(
      HomeActCounterMemIds.of(storedHomeActCounterMemIds).shows(mem.id),
      isTrue,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
    await pumpDetail(tester, mem.id);
    await openDetailMenu(tester);

    expect(showsActCounterSwitch(tester).value, isTrue);
  });

  testWidgets('toggle off removes the mem from the home counter preference',
      (tester) async {
    final shown = await insertMem('shown');
    final other = await insertMem('other');
    storedHomeActCounterMemIds = '${shown.id},${other.id}';

    await pumpDetail(tester, shown.id);
    await openDetailMenu(tester);
    expect(showsActCounterSwitch(tester).value, isTrue);

    await tester.tap(find.byKey(keyShowsActCounterSwitch));
    await settle(tester);

    expect(
      HomeActCounterMemIds.of(storedHomeActCounterMemIds).shows(shown.id),
      isFalse,
    );
    expect(
      HomeActCounterMemIds.of(storedHomeActCounterMemIds).shows(other.id),
      isTrue,
    );
  });

  testWidgets('archived mem cannot change the home counter switch',
      (tester) async {
    final mem = await insertMem('archived');
    await MemRepository().replace(
      mem.updatedWith(
        archivedAt: () => DateTime(2024, 1, 1),
        items: () => null,
      ),
    );

    await pumpDetail(tester, mem.id);
    await openDetailMenu(tester);

    expect(showsActCounterSwitch(tester).onChanged, isNull);
  });
}
