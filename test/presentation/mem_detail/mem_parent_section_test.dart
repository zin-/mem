import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/databases/database.dart' hide Mem, MemParent, Routine;
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_repository.dart';
import 'package:mem/features/acts/act_service.dart';
import 'package:mem/features/acts/client.dart';
import 'package:mem/features/logger/log.dart';
import 'package:mem/features/logger/log_repository.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_parents/child_mem_row.dart';
import 'package:mem/features/mem_parents/mem_parent.dart';
import 'package:mem/features/mems/detail/body.dart';
import 'package:mem/features/mems/detail/page.dart';
import 'package:mem/features/mems/list/item/view.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_done_checkbox.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_name.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/values/colors.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/acts/skip_act_by_states_test.mocks.dart';
import '../../helpers.mocks.dart';
import 'package:mem/l10n/l10n.dart';

final _l10n = lookupAppLocalizations(const Locale('ja'));

// 分。この時刻の Routine があるので、この子は習慣になる
const _habitNotifyAtMinutes = 5;

// メモリ DB は tap の中で完了する。mounted の return に入るには、その完了を画面を外すまで止める
class _PausedDatabase {
  Completer<void>? _release;
  Future<void>? _pending;

  Future<void> hold(WidgetTester tester) async {
    final release = Completer<void>();
    final entered = Completer<void>();
    _release = release;
    _pending = DriftDatabaseAccessor().driftDatabase.exclusively(() async {
      entered.complete();
      await release.future;
    });
    await tester.pump();
    await entered.future;
  }

  Future<void> release(WidgetTester tester) async {
    final release = _release;
    final pending = _pending;
    if (release == null || pending == null) return;
    _release = null;
    _pending = null;
    if (!release.isCompleted) release.complete();
    await pending;
    await tester.pump();
  }
}

void main() {
  final mockedLoggerWrapper = MockLoggerWrapper();
  final mockedSentryWrapper = MockSentryWrapper();

  setUp(() {
    reset(mockedLoggerWrapper);
    reset(mockedSentryWrapper);
    when(mockedLoggerWrapper.log(any, any, any, any)).thenReturn(null);
    when(mockedSentryWrapper.captureException(any, any))
        .thenAnswer((_) async => 'test');

    LogRepository(mockedLoggerWrapper, mockedSentryWrapper);
    LogService(level: Level.info);

    SharedPreferences.setMockInitialValues({});
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(AppDatabase.memory()),
    );
    // 通知プラグインはテストで初期化されない。done が待つキャンセルがそこで落ちる
    MemClient.resetSingleton();
    final notifications = MockNotificationClient();
    when(notifications.cancelMemNotifications(any)).thenAnswer((_) async {});
    when(notifications.registerMemNotifications(any))
        .thenAnswer((_) async => null);
    MemClient(notificationClient: notifications);
  });

  tearDown(() async {
    MemClient.resetSingleton();
    await DriftRepository.close();
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
  });

  Future<MemEntity> insertMem(String name, {DateTime? doneAt}) =>
      MemRepository().receive(Mem(null, name, doneAt, null));

  Future<void> notifyHabit(int memId) => MemRepository().replaceRoutine(
        memId,
        routine: Routine.of(
          timeOfDay: const TimeOfDay(hour: 0, minute: _habitNotifyAtMinutes),
        ),
      );

  Future<void> settle(WidgetTester tester) => tester.pumpAndSettle(
        const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 10),
      );

  Future<void> confirmSelection(WidgetTester tester) async {
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(_l10n.okAction),
      ),
    );
  }

  MemEntity entity(ProviderContainer container, int id) =>
      container.read(memEntitiesProvider).singleWhere((mem) => mem.id == id);

  Finder iconOn(String name, IconData icon) => find.descendant(
        of: find.widgetWithText(ListTile, name),
        matching: find.byIcon(icon),
      );

  void expectChildAffordancesOutsideListItem(Iterable<String> names) {
    expect(
      find.descendant(
        of: find.byType(MemListItemView),
        matching: find.byIcon(Icons.subdirectory_arrow_right),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(MemListItemView),
        matching: find.byTooltip(_l10n.disconnectParentAction),
      ),
      findsNothing,
    );
    for (final name in names) {
      final row = find.widgetWithText(ChildMemRow, name);
      expect(
        find.descendant(
          of: row,
          matching: find.byIcon(Icons.subdirectory_arrow_right),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: row,
          matching: find.byTooltip(_l10n.disconnectParentAction),
        ),
        findsOneWidget,
      );
    }
  }

  Future<ProviderContainer> pumpDetail(
    WidgetTester tester,
    int? memId, {
    Set<int>? parentIdsWithUndoneChildren,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        if (parentIdsWithUndoneChildren != null)
          parentMemIdsWithUndoneChildrenProvider.overrideWithValue(
            parentIdsWithUndoneChildren,
          ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Form(
              child: MemDetailBody(memId),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    return container;
  }

  testWidgets('hides the parent field on an unsaved mem', (tester) async {
    await pumpDetail(tester, null);

    expect(find.text(_l10n.parentNone), findsNothing);
    expect(find.byIcon(Icons.account_tree), findsNothing);
    expect(find.byIcon(Icons.subdirectory_arrow_right), findsNothing);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.text('親'), findsNothing);
    expect(find.text('子'), findsNothing);
  });

  testWidgets('shows the saved parent name above preposts', (tester) async {
    final child = await insertMem('Child');
    final parent = await insertMem('Parent');
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: parent.id),
    );

    await pumpDetail(tester, child.id);

    expect(find.byIcon(Icons.account_tree), findsOneWidget);
    expect(find.text('Parent'), findsOneWidget);
    expect(find.text(_l10n.parentNone), findsNothing);
    expect(find.text('親'), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Parent'),
        matching: find.byIcon(Icons.account_tree),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.text('Parent')).dy,
      lessThan(tester.getTopLeft(find.text(_l10n.relationsTitle)).dy),
    );
  });

  testWidgets('sets, replaces, and disconnects the parent', (tester) async {
    final child = await insertMem('Child');
    final parentA = await insertMem('Parent A');
    final parentB = await insertMem('Parent B');

    final container = await pumpDetail(tester, child.id);

    expect(container.read(parentMemIdsWithUndoneChildrenProvider), isEmpty);
    expect(find.byIcon(Icons.account_tree), findsOneWidget);
    expect(find.text(_l10n.parentNone), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);

    await tester.tap(find.text(_l10n.parentNone));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    final dialog = find.byType(AlertDialog);
    expect(find.text(_l10n.selectParentTitle), findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.text('Child')),
      findsNothing,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Parent A')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Parent B')),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Parent A')),
    );
    await confirmSelection(tester);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    expect(find.text('Parent A'), findsOneWidget);
    expect(find.text(_l10n.parentNone), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(
      (await MemRepository().shipParentByMemId(child.id))?.parentMemId,
      parentA.id,
    );
    expect(
        container.read(parentMemIdsWithUndoneChildrenProvider), {parentA.id});

    await tester.tap(find.text('Parent A'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(MemDetailPage), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    expect(find.text('Parent A'), findsNothing);
    expect(find.text(_l10n.parentNone), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(await MemRepository().shipParentByMemId(child.id), isNull);
    expect(container.read(parentMemIdsWithUndoneChildrenProvider), isEmpty);

    await tester.tap(find.text(_l10n.parentNone));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    await tester.tap(find.widgetWithText(ListTile, 'Parent B'));
    await confirmSelection(tester);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    expect(find.text('Parent A'), findsNothing);
    expect(find.text('Parent B'), findsOneWidget);
    expect(
      (await MemRepository().shipParentByMemId(child.id))?.parentMemId,
      parentB.id,
    );
    expect(
        container.read(parentMemIdsWithUndoneChildrenProvider), {parentB.id});

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    expect(find.text('Parent B'), findsNothing);
    expect(find.text(_l10n.parentNone), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(await MemRepository().shipParentByMemId(child.id), isNull);
    expect(container.read(parentMemIdsWithUndoneChildrenProvider), isEmpty);
  });

  testWidgets('shows direct child names in name order', (tester) async {
    final parent = await insertMem('Parent');
    final childB = await insertMem('Child B');
    final childA = await insertMem('Child A');
    final grandchild = await insertMem('Grandchild');
    await MemRepository().receiveParent(
      MemParent(memId: childB.id, parentMemId: parent.id),
    );
    await MemRepository().receiveParent(
      MemParent(memId: childA.id, parentMemId: parent.id),
    );
    await MemRepository().receiveParent(
      MemParent(memId: grandchild.id, parentMemId: childA.id),
    );

    await pumpDetail(tester, parent.id);

    expect(find.text('親'), findsNothing);
    expect(find.text('子'), findsNothing);
    expect(find.byType(MemListItemView), findsNWidgets(2));
    expect(find.byIcon(Icons.subdirectory_arrow_right), findsNWidgets(2));
    expect(find.text('Child A'), findsOneWidget);
    expect(find.text('Child B'), findsOneWidget);
    expect(find.text('Grandchild'), findsNothing);
    expectChildAffordancesOutsideListItem(['Child A', 'Child B']);
    expect(
      tester.getTopLeft(find.byIcon(Icons.account_tree)).dy,
      lessThan(tester.getTopLeft(find.text('Child A')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Child A')).dy,
      lessThan(tester.getTopLeft(find.text('Child B')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Child B')).dy,
      lessThan(tester.getTopLeft(find.text(_l10n.relationsTitle)).dy),
    );
  });

  testWidgets('removes only the disconnected child', (tester) async {
    final parent = await insertMem('Parent');
    final childA = await insertMem('Child A');
    final childB = await insertMem('Child B');
    await MemRepository().receiveParent(
      MemParent(memId: childA.id, parentMemId: parent.id),
    );
    await MemRepository().receiveParent(
      MemParent(memId: childB.id, parentMemId: parent.id),
    );

    await pumpDetail(tester, parent.id);

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ChildMemRow, 'Child A'),
        matching: find.byTooltip(_l10n.disconnectParentAction),
      ),
    );
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    expect(find.text('Child A'), findsNothing);
    expect(find.text('Child B'), findsOneWidget);
    expect(find.byType(MemDetailPage), findsNothing);
    expect(await MemRepository().shipParentByMemId(childA.id), isNull);
    expect(
      (await MemRepository().shipParentByMemId(childB.id))?.parentMemId,
      parent.id,
    );
  });

  testWidgets('opens the child mem detail on tap', (tester) async {
    final parent = await insertMem('Parent');
    final child = await insertMem('Child');
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: parent.id),
    );

    await pumpDetail(tester, parent.id);

    await tester.tap(find.text('Child'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    expect(find.byType(MemDetailPage), findsOneWidget);
  });

  testWidgets('hides the children field when a mem has no children',
      (tester) async {
    final mem = await insertMem('Alone');

    await pumpDetail(tester, mem.id);

    expect(find.byIcon(Icons.account_tree), findsOneWidget);
    expect(find.text(_l10n.parentNone), findsOneWidget);
    expect(find.byIcon(Icons.subdirectory_arrow_right), findsNothing);
    expect(find.text('親'), findsNothing);
    expect(find.text('子'), findsNothing);
  });

  testWidgets('hides self and descendants from the parent picker',
      (tester) async {
    final ancestor = await insertMem('Ancestor');
    final editing = await insertMem('Editing');
    final child = await insertMem('Child');
    final grandchild = await insertMem('Grandchild');
    await insertMem('Unrelated');
    await MemRepository().receiveParent(
      MemParent(memId: editing.id, parentMemId: ancestor.id),
    );
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: editing.id),
    );
    await MemRepository().receiveParent(
      MemParent(memId: grandchild.id, parentMemId: child.id),
    );

    await pumpDetail(tester, editing.id);

    expect(find.byIcon(Icons.close), findsNWidgets(2));
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Ancestor'),
        matching: find.byIcon(Icons.close),
      ),
    );
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    await tester.tap(find.text(_l10n.parentNone));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    final dialog = find.byType(AlertDialog);
    expect(find.text(_l10n.selectParentTitle), findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.text('Editing')),
      findsNothing,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Child')),
      findsNothing,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Grandchild')),
      findsNothing,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Ancestor')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Unrelated')),
      findsOneWidget,
    );
  });

  testWidgets('hides archived mems from the parent picker', (tester) async {
    final child = await insertMem('Child');
    await insertMem('Active');
    final archived = await insertMem('Archived');
    await MemRepository().replace(
      archived.updatedWith(
        archivedAt: () => DateTime(2024, 1, 1),
        items: () => null,
      ),
    );

    await pumpDetail(tester, child.id);

    await tester.tap(find.text(_l10n.parentNone));
    await settle(tester);

    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(of: dialog, matching: find.text('Active')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Archived')),
      findsNothing,
    );
  });

  testWidgets('keeps an archived child and greys its row', (tester) async {
    final parent = await insertMem('Parent');
    final child = await insertMem('Archived Child');
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: parent.id),
    );
    await MemRepository().replace(
      child.updatedWith(
        archivedAt: () => DateTime(2024, 1, 1),
        items: () => null,
      ),
    );

    await pumpDetail(tester, parent.id);

    expect(find.widgetWithText(ChildMemRow, 'Archived Child'), findsOneWidget);
    final listTile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Archived Child'),
    );
    expect(listTile.tileColor, secondaryGreyColor);
  });

  testWidgets('keeps an archived parent and greys its row', (tester) async {
    final child = await insertMem('Child');
    final parent = await insertMem('Archived Parent');
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: parent.id),
    );
    await MemRepository().replace(
      parent.updatedWith(
        archivedAt: () => DateTime(2024, 1, 1),
        items: () => null,
      ),
    );

    await pumpDetail(tester, child.id);

    expect(find.text('Archived Parent'), findsOneWidget);
    expect(find.text(_l10n.parentNone), findsNothing);
    final listTile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Archived Parent'),
    );
    expect(listTile.tileColor, secondaryGreyColor);
  });

  testWidgets('disconnects an archived parent and opens the picker',
      (tester) async {
    final child = await insertMem('Child');
    final archivedParent = await insertMem('Archived Parent');
    final nextParent = await insertMem('Next Parent');
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: archivedParent.id),
    );
    await MemRepository().replace(
      archivedParent.updatedWith(
        archivedAt: () => DateTime(2024, 1, 1),
        items: () => null,
      ),
    );

    await pumpDetail(tester, child.id);

    expect(find.text('Archived Parent'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);

    expect(find.text('Archived Parent'), findsNothing);
    expect(find.text(_l10n.parentNone), findsOneWidget);
    expect(await MemRepository().shipParentByMemId(child.id), isNull);

    await tester.tap(find.text(_l10n.parentNone));
    await settle(tester);

    final dialog = find.byType(AlertDialog);
    expect(find.text(_l10n.selectParentTitle), findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.text('Next Parent')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Archived Parent')),
      findsNothing,
    );

    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Next Parent')),
    );
    await confirmSelection(tester);
    await settle(tester);

    expect(find.text('Next Parent'), findsOneWidget);
    expect(
      (await MemRepository().shipParentByMemId(child.id))?.parentMemId,
      nextParent.id,
    );
  });

  testWidgets('leaves the parent unset when the picker is cancelled',
      (tester) async {
    final child = await insertMem('Child');
    await insertMem('Parent');

    await pumpDetail(tester, child.id);

    await tester.tap(find.text(_l10n.parentNone));
    await settle(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(_l10n.cancelAction),
      ),
    );
    await settle(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(_l10n.parentNone), findsOneWidget);
    expect(await MemRepository().shipParentByMemId(child.id), isNull);
  });

  testWidgets('leaves the parent unset when nothing is chosen', (tester) async {
    final child = await insertMem('Child');
    await insertMem('Parent');

    await pumpDetail(tester, child.id);

    await tester.tap(find.text(_l10n.parentNone));
    await settle(tester);

    await confirmSelection(tester);
    await settle(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(_l10n.parentNone), findsOneWidget);
    expect(await MemRepository().shipParentByMemId(child.id), isNull);
  });

  testWidgets('keeps no parent when the chosen mem became a descendant',
      (tester) async {
    final editing = await insertMem('Editing');
    final child = await insertMem('Child');
    await insertMem('Unrelated');

    await pumpDetail(tester, editing.id);

    await tester.tap(find.text(_l10n.parentNone));
    await settle(tester);

    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: editing.id),
    );

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Child'),
      ),
    );
    await confirmSelection(tester);
    await settle(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(_l10n.parentNone), findsOneWidget);
    expect(await MemRepository().shipParentByMemId(editing.id), isNull);
    expect(
      (await MemRepository().shipParentByMemId(child.id))?.parentMemId,
      editing.id,
    );
  });

  testWidgets('reloads the previous parent replaced from a stale detail',
      (tester) async {
    final child = await insertMem('Child');
    final previous = await insertMem('Previous');
    final next = await insertMem('Next');

    final container = await pumpDetail(tester, child.id);
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: previous.id),
    );
    await container.read(memEntitiesProvider.notifier).loadDetail(previous.id);
    await tester.pump();

    expect(find.text(_l10n.parentNone), findsOneWidget);
    expect(entity(container, previous.id).childMemIds, [child.id]);

    await tester.tap(find.text(_l10n.parentNone));
    await settle(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Next'),
      ),
    );
    await confirmSelection(tester);
    await settle(tester);

    expect(find.text('Next'), findsOneWidget);
    expect(
      (await MemRepository().shipParentByMemId(child.id))?.parentMemId,
      next.id,
    );
    expect(entity(container, previous.id).childMemIds, isEmpty);
  });

  testWidgets('does not open the parent picker after the detail is closed',
      (tester) async {
    final child = await insertMem('Child');
    await insertMem('Parent');
    await pumpDetail(tester, child.id);

    final paused = _PausedDatabase();
    try {
      await paused.hold(tester);
      await tester.tap(find.text(_l10n.parentNone));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      await paused.release(tester);
    }

    expect(find.byType(AlertDialog), findsNothing);
    expect(await MemRepository().shipParentByMemId(child.id), isNull);
  });

  testWidgets(
      'does not refresh parent details when the detail closes during save',
      (tester) async {
    final child = await insertMem('Child');
    final parent = await insertMem('Parent');
    final container = await pumpDetail(tester, child.id);

    await tester.tap(find.text(_l10n.parentNone));
    await settle(tester);

    final paused = _PausedDatabase();
    try {
      await paused.hold(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Parent'),
        ),
      );
      await confirmSelection(tester);
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      await paused.release(tester);
    }

    expect(
      (await MemRepository().shipParentByMemId(child.id))?.parentMemId,
      parent.id,
    );
    expect(entity(container, child.id).parentMemId, isNull);
  });

  testWidgets(
      'does not refresh parent details when the detail closes during disconnect',
      (tester) async {
    final child = await insertMem('Child');
    final parent = await insertMem('Parent');
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: parent.id),
    );
    final container = await pumpDetail(tester, child.id);

    final paused = _PausedDatabase();
    try {
      await paused.hold(tester);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      await paused.release(tester);
    }

    expect(await MemRepository().shipParentByMemId(child.id), isNull);
    expect(entity(container, child.id).parentMemId, parent.id);
  });

  testWidgets('disables the undone checkbox when the id is in the set',
      (tester) async {
    final parent = await insertMem('Parent');
    await pumpDetail(
      tester,
      parent.id,
      parentIdsWithUndoneChildren: {parent.id},
    );

    final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(checkbox.value, isFalse);
    expect(checkbox.onChanged, isNull);
  });

  testWidgets(
      'keeps undone available when the mem is done and the id is in the set',
      (tester) async {
    final parent = await insertMem('Parent', doneAt: DateTime.now());
    await pumpDetail(
      tester,
      parent.id,
      parentIdsWithUndoneChildren: {parent.id},
    );

    final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(checkbox.value, isTrue);
    expect(checkbox.onChanged, isNotNull);

    checkbox.onChanged!(false);
    await tester.pump();

    final undone = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(undone.value, isFalse);
    expect(undone.onChanged, isNull);
  });

  testWidgets('keeps the checkbox when the id is not in the set',
      (tester) async {
    final parent = await insertMem('Parent');
    await pumpDetail(
      tester,
      parent.id,
      parentIdsWithUndoneChildren: {parent.id + 1},
    );

    final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(checkbox.value, isFalse);
    expect(checkbox.onChanged, isNotNull);

    checkbox.onChanged!(true);
    await tester.pump();

    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
  });

  testWidgets(
      'shows child done checkboxes and a tree icon when a grandchild is undone',
      (tester) async {
    final parent = await insertMem('Parent');
    final open = await insertMem('Open');
    final done = await insertMem('Done', doneAt: DateTime.now());
    final blocked = await insertMem('Blocked');
    final grand = await insertMem('Grand');
    await MemRepository().receiveParent(
      MemParent(memId: open.id, parentMemId: parent.id),
    );
    await MemRepository().receiveParent(
      MemParent(memId: done.id, parentMemId: parent.id),
    );
    await MemRepository().receiveParent(
      MemParent(memId: blocked.id, parentMemId: parent.id),
    );
    await MemRepository().receiveParent(
      MemParent(memId: grand.id, parentMemId: blocked.id),
    );

    final container = await pumpDetail(tester, parent.id);
    await container
        .read(parentMemIdsWithUndoneChildrenProvider.notifier)
        .refresh();
    await tester.pump();

    Checkbox checkboxOn(String name) => tester.widget<Checkbox>(
          find.descendant(
            of: find.widgetWithText(ListTile, name),
            matching: find.byType(Checkbox),
          ),
        );

    Text nameText(String name) => tester.widget<Text>(
          find.descendant(
            of: find.widgetWithText(ListTile, name),
            matching: find.text(name),
          ),
        );

    final openCheckbox = checkboxOn('Open');
    expect(openCheckbox.value, isFalse);
    expect(openCheckbox.onChanged, isNotNull);
    expect(nameText('Open').style?.decoration, isNull);

    final doneCheckbox = checkboxOn('Done');
    expect(doneCheckbox.value, isTrue);
    expect(doneCheckbox.onChanged, isNotNull);
    expect(nameText('Done').style?.decoration, TextDecoration.lineThrough);

    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Blocked'),
        matching: find.byIcon(Icons.account_tree),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Blocked'),
        matching: find.byType(Checkbox),
      ),
      findsNothing,
    );
    expect(nameText('Blocked').style?.decoration, isNull);

    expect(find.text('Grand'), findsNothing);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, _l10n.parentNone),
        matching: find.byType(Checkbox),
      ),
      findsNothing,
    );

    expect(find.byType(MemListItemView), findsNWidgets(3));
    expectChildAffordancesOutsideListItem(['Open', 'Done', 'Blocked']);
    for (final name in ['Open', 'Done', 'Blocked']) {
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, name),
          matching: find.byType(MemNameText),
        ),
        findsOneWidget,
      );
    }
    for (final name in ['Open', 'Done']) {
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, name),
          matching: find.byType(MemDoneCheckbox),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('completes a child from its checkbox and marks it undone again',
      (tester) async {
    final parent = await insertMem('Parent');
    final child = await insertMem('Child');
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: parent.id),
    );

    final container = await pumpDetail(tester, parent.id);

    Checkbox childCheckbox() => tester.widget<Checkbox>(
          find.descendant(
            of: find.widgetWithText(ListTile, 'Child'),
            matching: find.byType(Checkbox),
          ),
        );

    Text childName() => tester.widget<Text>(
          find.descendant(
            of: find.widgetWithText(ListTile, 'Child'),
            matching: find.text('Child'),
          ),
        );

    expect(childCheckbox().value, isFalse);
    expect(childCheckbox().onChanged, isNotNull);
    expect(childName().style?.decoration, isNull);
    expect(entity(container, child.id).doneAt, isNull);

    childCheckbox().onChanged!(true);
    await settle(tester);

    expect(childCheckbox().value, isTrue);
    expect(childName().style?.decoration, TextDecoration.lineThrough);
    expect(entity(container, child.id).doneAt, isNotNull);

    childCheckbox().onChanged!(false);
    await settle(tester);

    expect(childCheckbox().value, isFalse);
    expect(childName().style?.decoration, isNull);
    expect(entity(container, child.id).doneAt, isNull);
  });

  testWidgets(
      'starts a child without a notification and starts and finishes a habit child',
      (tester) async {
    final parent = await insertMem('Parent');
    final habit = await insertMem('Habit');
    final plain = await insertMem('Plain');
    final doneHabit = await insertMem('Done habit', doneAt: DateTime.now());
    for (final memId in [habit.id, plain.id, doneHabit.id]) {
      await MemRepository().receiveParent(
        MemParent(memId: memId, parentMemId: parent.id),
      );
    }
    await notifyHabit(habit.id);
    await notifyHabit(doneHabit.id);

    final notifications = MockNotificationClient();
    when(notifications.startActNotifications(any)).thenAnswer((_) async {});
    when(notifications.cancelMemNotifications(any)).thenAnswer((_) async {});
    when(notifications.registerMemNotifications(any))
        .thenAnswer((_) async => null);
    when(notifications.setNotificationAfterInactivity())
        .thenAnswer((_) async {});
    final mockActCounterRepository = MockActCounterRepository();
    when(mockActCounterRepository.replace(any)).thenAnswer((_) async {});
    ActsClient(
      notificationClient: notifications,
      actCounterRepository: mockActCounterRepository,
    );
    addTearDown(() {
      ActsClient.resetSingleton();
      ActService.resetSingleton();
      Singleton.reset<ActRepository>();
    });

    final container = await pumpDetail(tester, parent.id);

    expect(find.byType(MemListItemView), findsNWidgets(3));
    expectChildAffordancesOutsideListItem(['Habit', 'Plain', 'Done habit']);
    expect(iconOn('Habit', Icons.play_arrow), findsOneWidget);
    expect(iconOn('Habit', Icons.stop), findsOneWidget);
    expect(iconOn('Habit', Icons.pause), findsNothing);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Habit'),
        matching: find.byType(Checkbox),
      ),
      findsNothing,
    );
    expect(iconOn('Plain', Icons.play_arrow), findsOneWidget);
    expect(iconOn('Plain', Icons.stop), findsNothing);
    expect(iconOn('Done habit', Icons.play_arrow), findsNothing);
    expect(iconOn('Done habit', Icons.stop), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Done habit'),
        matching: find.byType(Checkbox),
      ),
      findsNothing,
    );

    await tester.tap(iconOn('Habit', Icons.play_arrow));
    await settle(tester);

    expect(entity(container, habit.id).latestAct, isA<ActiveAct>());
    expect(iconOn('Habit', Icons.play_arrow), findsNothing);
    expect(iconOn('Habit', Icons.stop), findsOneWidget);
    expect(iconOn('Habit', Icons.pause), findsOneWidget);

    await tester.tap(iconOn('Habit', Icons.stop));
    await settle(tester);

    expect(entity(container, habit.id).latestAct, isA<FinishedAct>());
    expect(iconOn('Habit', Icons.play_arrow), findsOneWidget);
    expect(iconOn('Habit', Icons.stop), findsOneWidget);
  });

  testWidgets(
      'shows pause and finish while a habit child is active and unpause and start while paused',
      (tester) async {
    final parent = await insertMem('Parent');
    final active = await insertMem('Active');
    final paused = await insertMem('Paused');
    for (final memId in [active.id, paused.id]) {
      await MemRepository().receiveParent(
        MemParent(memId: memId, parentMemId: parent.id),
      );
      await notifyHabit(memId);
    }
    await ActRepository().receive(
      ActiveAct(active.id, DateAndTime.now()),
    );
    await ActRepository().receive(
      PausedAct(paused.id, DateTime.now()),
    );
    addTearDown(() => Singleton.reset<ActRepository>());

    await pumpDetail(tester, parent.id);

    expect(find.byType(MemListItemView), findsNWidgets(2));
    expectChildAffordancesOutsideListItem(['Active', 'Paused']);
    expect(iconOn('Active', Icons.pause), findsOneWidget);
    expect(iconOn('Active', Icons.stop), findsOneWidget);
    expect(iconOn('Active', Icons.play_arrow), findsNothing);
    expect(iconOn('Active', Icons.close), findsNothing);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Active'),
        matching: find.byType(Checkbox),
      ),
      findsNothing,
    );

    expect(iconOn('Paused', Icons.close), findsOneWidget);
    expect(iconOn('Paused', Icons.play_arrow), findsOneWidget);
    expect(iconOn('Paused', Icons.stop), findsNothing);
    expect(iconOn('Paused', Icons.pause), findsNothing);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Paused'),
        matching: find.byType(Checkbox),
      ),
      findsNothing,
    );
  });
}
