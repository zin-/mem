import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_entity.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';
import 'package:mem/features/mems/detail/page.dart';
import 'package:mem/features/mems/mem_name.dart';
import 'package:mem/features/mems/detail/fab.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_items/mem_items_view.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/features/mems/detail/app_bar/remove_mem_action.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/values/colors.dart';
import 'package:mem/values/durations.dart';

import 'mem_detail_page_test.mocks.dart';

class _TestConstants {
  static const int testMemId = 1;
  // 一覧の既定読み込み（未アーカイブ・未完了）には乗らない
  static const int archivedMemId = 2;
  static const int doneMemId = 3;
}

// アーカイブ済みと分かる日時。候補対象に含めることの確認用
final _archivedAt = DateTime(2024, 1, 1);
// 完了済みと分かる日時。候補対象に含めることの確認用
final _doneAt = DateTime(2024, 1, 2);

Widget _createTestWidget({
  int? memId,
  ProviderContainer? container,
}) {
  final app = MaterialApp(
    home: MemDetailPage(memId),
  );
  if (container == null) {
    return ProviderScope(child: app);
  }
  return UncontrolledProviderScope(
    container: container,
    child: app,
  );
}

Future<void> _pumpAndSettle(
  WidgetTester tester, {
  int? memId,
  ProviderContainer? container,
}) async {
  await tester.pumpWidget(
    _createTestWidget(memId: memId, container: container),
  );

  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));

  try {
    await tester.pumpAndSettle(const Duration(seconds: 1));
  } catch (e) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

// FIXME 手間が多すぎる
//   そもそもRepositoryは集約するべきなのに、テーブルごとに実装したのが誤り
@GenerateMocks([
  MemClient,
  MemRepository,
  TargetRepository,
])
void main() {
  final mockMemClient = MockMemClient();
  final mockMemRepository = MockMemRepository();
  final mockTargetRepository = MockTargetRepository();

  MemClient(mock: mockMemClient);
  MemRepository(mock: mockMemRepository);
  TargetRepository(mock: mockTargetRepository);

  setUp(() {
    when(mockMemRepository.ship(
      id: anyNamed('id'),
      archived: anyNamed('archived'),
      done: anyNamed('done'),
      offset: anyNamed('offset'),
      limit: anyNamed('limit'),
      loadLatestAct: anyNamed('loadLatestAct'),
    )).thenAnswer((_) async => []);
    when(mockMemRepository.shipPrePostsBySourceMemId(any))
        .thenAnswer((_) async => []);
    when(mockMemRepository.shipParentByMemId(any))
        .thenAnswer((_) async => null);
    when(mockMemRepository.shipChildrenByParentMemId(any))
        .thenAnswer((_) async => []);
    when(mockMemRepository.shipParentMemIdsWithUndoneChildren())
        .thenAnswer((_) async => <int>{});
    when(mockMemRepository.shipById(
      any,
      loadLatestAct: anyNamed('loadLatestAct'),
    )).thenAnswer((invocation) async {
      final id = invocation.positionalArguments.single as int;
      return MemEntity(
        id,
        '',
        null,
        null,
        null,
        DateTime.now(),
        null,
        null,
        target: null,
      );
    });
  });

  tearDown(() {
    reset(mockMemClient);
    reset(mockMemRepository);
    reset(mockTargetRepository);
  });

  group('MemDetailPage test', () {
    group('should display', () {
      testWidgets('basic structure for new mem.', (tester) async {
        await _pumpAndSettle(tester, memId: null);

        expect(find.byType(Scaffold), findsOneWidget);
        expect(find.byType(AppBar), findsOneWidget);
        expect(find.byType(FloatingActionButton), findsOneWidget);

        final appBarFinder = find.byType(AppBar);
        expect(appBarFinder, findsOneWidget);

        final appBar = tester.widget<AppBar>(appBarFinder);
        expect(appBar.actions, isNull);
        expect(appBar.backgroundColor, isNull);
      });

      testWidgets('no app bar actions for new mem.', (tester) async {
        await _pumpAndSettle(tester, memId: null);

        final appBarFinder = find.byType(AppBar);
        expect(appBarFinder, findsOneWidget);

        final appBar = tester.widget<AppBar>(appBarFinder);
        expect(appBar.actions, isNull);
      });
    });

    group('should load', () {
      testWidgets('no mem list when a new mem detail opens.', (tester) async {
        await _pumpAndSettle(tester, memId: null);

        verifyNever(mockMemRepository.ship(
          loadLatestAct: true,
        ));
      });

      testWidgets(
          'the opened mem, and no mem list, when an existing mem detail opens.',
          (tester) async {
        await _pumpAndSettle(tester, memId: _TestConstants.testMemId);

        verify(mockMemRepository.ship(
          id: _TestConstants.testMemId,
          loadLatestAct: true,
        )).called(greaterThan(0));
        verifyNever(mockMemRepository.ship(
          loadLatestAct: true,
        ));
      });
    });

    group('should show name candidates', () {
      const walkingMemId = 4;
      const unmatchedMemId = 5;
      const walkingName = 'Walking';
      const unmatchedName = 'Run';
      const archivedName = 'Walk archive';
      const partialQuery = 'Walk';

      MemEntity listedMem({
        required int id,
        required String name,
        DateTime? doneAt,
        DateTime? archivedAt,
      }) =>
          MemEntity(
            id,
            name,
            doneAt,
            null,
            null,
            DateTime.now(),
            null,
            archivedAt,
            target: null,
          );

      Future<void> openNewMemWith(
        WidgetTester tester,
        List<MemEntity> mems,
      ) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(memEntitiesProvider.notifier).upsert(mems);

        await _pumpAndSettle(
          tester,
          memId: null,
          container: container,
        );
      }

      testWidgets('exact names from cache while typing a new mem name.',
          (tester) async {
        await openNewMemWith(tester, [
          listedMem(id: walkingMemId, name: walkingName),
          listedMem(id: unmatchedMemId, name: unmatchedName),
        ]);

        await tester.enterText(find.byKey(keyMemName), walkingName);
        await tester.pump();

        expect(find.widgetWithText(ListTile, walkingName), findsOneWidget);
        expect(find.widgetWithText(ListTile, unmatchedName), findsNothing);
        verifyNever(mockMemRepository.ship(
          loadLatestAct: true,
        ));
      });

      testWidgets('no partial names while typing a new mem name.',
          (tester) async {
        await openNewMemWith(tester, [
          listedMem(id: walkingMemId, name: walkingName),
        ]);

        await tester.enterText(find.byKey(keyMemName), partialQuery);
        await tester.pump();

        expect(find.widgetWithText(ListTile, walkingName), findsNothing);
      });

      testWidgets('archived and done exact names after typing settles.',
          (tester) async {
        const matchName = 'Walk';
        final archived = listedMem(
          id: _TestConstants.archivedMemId,
          name: matchName,
          archivedAt: _archivedAt,
        );
        final done = listedMem(
          id: _TestConstants.doneMemId,
          name: matchName,
          doneAt: _doneAt,
        );
        when(mockMemRepository.ship(
          loadLatestAct: true,
        )).thenAnswer((_) async => [archived, done]);

        await openNewMemWith(tester, []);

        await tester.enterText(find.byKey(keyMemName), matchName);
        await tester.pump();

        expect(find.widgetWithText(ListTile, matchName), findsNothing);
        verifyNever(mockMemRepository.ship(
          loadLatestAct: true,
        ));

        await tester.pump(memNameSearchSettleDuration);
        await tester.pump();

        verify(mockMemRepository.ship(
          loadLatestAct: true,
        )).called(1);
        expect(find.widgetWithText(ListTile, matchName), findsNWidgets(2));
        expect(
          tester
              .widgetList<ListTile>(find.widgetWithText(ListTile, matchName))
              .map((tile) => tile.tileColor),
          contains(secondaryGreyColor),
        );
        expect(
          tester
              .widgetList<ListTile>(find.widgetWithText(ListTile, matchName))
              .map((tile) => (tile.title as Text).style?.decoration),
          contains(TextDecoration.lineThrough),
        );
      });

      testWidgets('archived mems that match the typed name.', (tester) async {
        await openNewMemWith(tester, [
          listedMem(
            id: _TestConstants.archivedMemId,
            name: archivedName,
            archivedAt: _archivedAt,
          ),
        ]);

        await tester.enterText(find.byKey(keyMemName), archivedName);
        await tester.pump();

        expect(find.widgetWithText(ListTile, archivedName), findsOneWidget);
        expect(
          tester
              .widget<ListTile>(find.widgetWithText(ListTile, archivedName))
              .tileColor,
          secondaryGreyColor,
        );
      });

      testWidgets('opens the matching mem detail when a candidate is tapped.',
          (tester) async {
        await openNewMemWith(tester, [
          listedMem(id: walkingMemId, name: walkingName),
        ]);

        await tester.enterText(find.byKey(keyMemName), walkingName);
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ListTile, walkingName));
        await tester.pumpAndSettle();

        expect(find.widgetWithText(TextFormField, walkingName), findsOneWidget);
        expect(
          tester.widget<AppBar>(find.byType(AppBar)).actions,
          isNotNull,
        );
      });

      testWidgets('saves a new mem even when the typed name already exists.',
          (tester) async {
        await openNewMemWith(tester, [
          listedMem(id: walkingMemId, name: walkingName),
        ]);

        when(mockMemClient.save(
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
                listedMem(id: _TestConstants.testMemId, name: walkingName),
              ),
              null,
            ));

        await tester.enterText(find.byKey(keyMemName), walkingName);
        await tester.pumpAndSettle();

        expect(find.widgetWithText(ListTile, walkingName), findsOneWidget);

        await tester.tap(find.byKey(keySaveMemFab));
        await tester.pumpAndSettle();

        verify(mockMemClient.save(
          any,
          any,
          any,
          any,
          rates: anyNamed('rates'),
        )).called(1);
        expect(find.byType(SnackBar), findsOneWidget);
      });
    });

    group('should show', skip: true, () {
      setUp(() {
        when(mockMemRepository.shipById(_TestConstants.testMemId)).thenAnswer(
          (_) async => MemEntity(
            _TestConstants.testMemId,
            'Test Mem',
            null,
            null,
            null,
            DateTime.now(),
            null,
            null,
            target: null,
          ),
        );
        when(mockTargetRepository.shipByMemId(_TestConstants.testMemId))
            .thenAnswer((_) async => [
                  TargetEntity(
                    _TestConstants.testMemId,
                    TargetType.equalTo,
                    TargetUnit.count,
                    10,
                    Period.aDay,
                    1,
                    DateTime.now(),
                    null,
                    null,
                  ),
                ]);

        when(mockMemRepository
                .shipPrePostsBySourceMemId(_TestConstants.testMemId))
            .thenAnswer((_) async => [
                  MemPrePostEntity(
                    _TestConstants.testMemId,
                    _TestConstants.testMemId,
                    10,
                    _TestConstants.testMemId,
                    DateTime.now(),
                    null,
                    null,
                  ),
                ]);
      });

      testWidgets('basic structure for saved mem.', (tester) async {
        await _pumpAndSettle(tester, memId: _TestConstants.testMemId);

        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(Scaffold), findsOneWidget);
        expect(find.byType(AppBar), findsOneWidget);
        expect(find.byType(FloatingActionButton), findsOneWidget);

        final appBarFinder = find.byType(AppBar);
        expect(appBarFinder, findsOneWidget);

        final appBar = tester.widget<AppBar>(appBarFinder);
        expect(appBar.actions, isNotNull);
        expect(appBar.backgroundColor, isNull);
      });

      testWidgets('app bar actions for saved mem.', (tester) async {
        await _pumpAndSettle(tester, memId: _TestConstants.testMemId);

        await tester.pump(const Duration(milliseconds: 200));

        final appBarFinder = find.byType(AppBar);
        expect(appBarFinder, findsOneWidget);

        final appBar = tester.widget<AppBar>(appBarFinder);
        expect(appBar.actions, isNotNull);
        expect(appBar.actions!.length, greaterThan(0));
      });
    });

    group('should save', () {
      const testMemName = 'Test Mem';

      Future<SnackBar> showSaveSnackBar(
        WidgetTester tester,
        DateTime? nextNotifyAt,
      ) async {
        if (nextNotifyAt != null) {
          // 次回通知ありの文言は日付プレースホルダを intl で組む
          await initializeDateFormatting('en');
        }

        when(mockMemClient.save(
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
                MemEntity(
                  1,
                  "",
                  null,
                  null,
                  null,
                  DateTime.now(),
                  null,
                  null,
                  target: null,
                ),
              ),
              nextNotifyAt,
            ));

        await tester.pumpWidget(_createTestWidget());
        await tester.pumpAndSettle();

        final nameField = find.byKey(keyMemName);
        expect(nameField, findsOneWidget);

        await tester.enterText(nameField, testMemName);
        await tester.pumpAndSettle();

        final saveFab = find.byKey(keySaveMemFab);
        expect(saveFab, findsOneWidget);

        await tester.tap(saveFab);
        await tester.pumpAndSettle();

        verify(mockMemClient.save(
          any,
          any,
          any,
          any,
          rates: anyNamed('rates'),
        )).called(1);
        expect(find.byType(SnackBar), findsOneWidget);

        return tester.widget<SnackBar>(find.byType(SnackBar));
      }

      void expectSaveSnackBar(SnackBar snackBar, String message) {
        expect(snackBar.content, isA<Text>());
        expect((snackBar.content as Text).data, equals(message));
        expect(snackBar.duration, defaultDismissDuration);
      }

      testWidgets('mem when save FAB is tapped with valid input.',
          (tester) async {
        final snackBar = await showSaveSnackBar(tester, null);
        expectSaveSnackBar(
          snackBar,
          buildL10n().saveMemSuccessMessage(testMemName),
        );
      });

      testWidgets(
          'snack bar with default duration when next notify at is returned.',
          (tester) async {
        final nextNotifyAt = DateTime(2026, 1, 2, 3, 4, 5);
        final snackBar = await showSaveSnackBar(tester, nextNotifyAt);
        expectSaveSnackBar(
          snackBar,
          buildL10n().saveMemSuccessMessage2(
            testMemName,
            nextNotifyAt,
            nextNotifyAt,
          ),
        );
      });
    });

    group('should keep name field after save', () {
      testWidgets('name field keeps entered text after first save on new mem',
          (tester) async {
        const testMemName = 'Test Mem';

        when(mockMemClient.save(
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
                MemEntity(
                  1,
                  testMemName,
                  null,
                  null,
                  null,
                  DateTime.now(),
                  null,
                  null,
                  target: null,
                ),
              ),
              null,
            ));

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: const MemDetailPage(null),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final nameField = find.byKey(keyMemName);
        expect(nameField, findsOneWidget);

        await tester.enterText(nameField, testMemName);
        await tester.pumpAndSettle();

        final saveFab = find.byKey(keySaveMemFab);
        expect(saveFab, findsOneWidget);

        await tester.tap(saveFab);
        await tester.pumpAndSettle();

        expect(find.text(testMemName), findsOneWidget);
      });
    });

    group('should not keep memo after save and reopen new mem', () {
      testWidgets('memo field is empty when opening another new mem',
          (tester) async {
        const testMemName = 'Test Mem';
        const testMemo = 'previous memo';

        when(mockMemClient.save(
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
                MemEntity(
                  1,
                  testMemName,
                  null,
                  null,
                  null,
                  DateTime.now(),
                  null,
                  null,
                  target: null,
                ),
              ),
              null,
            ));

        final container = ProviderContainer();
        addTearDown(container.dispose);

        Widget app(Widget home) => UncontrolledProviderScope(
              container: container,
              child: MaterialApp(home: home),
            );

        await tester.pumpWidget(app(const MemDetailPage(null)));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(keyMemName), testMemName);
        await tester.enterText(find.byKey(keyMemMemo), testMemo);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(keySaveMemFab));
        await tester.pumpAndSettle();

        await tester.pumpWidget(app(const Scaffold(body: SizedBox.shrink())));
        await tester.pumpAndSettle();

        await tester.pumpWidget(app(const MemDetailPage(null)));
        await tester.pumpAndSettle();

        expect(find.text(testMemo), findsNothing);
        expect(
          tester.widget<TextFormField>(find.byKey(keyMemMemo)).initialValue,
          '',
        );
      });
    });

    group('should delete', () {
      const testMemName = 'Test Mem';

      setUp(() {
        final saved = MemEntity(
          _TestConstants.testMemId,
          testMemName,
          null,
          null,
          null,
          DateTime.now(),
          null,
          null,
          target: null,
        );
        when(mockMemRepository.ship(
          id: _TestConstants.testMemId,
          archived: anyNamed('archived'),
          done: anyNamed('done'),
          offset: anyNamed('offset'),
          limit: anyNamed('limit'),
          loadLatestAct: anyNamed('loadLatestAct'),
        )).thenAnswer((_) async => [saved]);
        when(mockMemRepository.shipById(
          _TestConstants.testMemId,
          loadLatestAct: anyNamed('loadLatestAct'),
        )).thenAnswer((_) async => saved);
        when(mockTargetRepository.shipByMemId(_TestConstants.testMemId))
            .thenAnswer((_) async => [
                  TargetEntity(
                    _TestConstants.testMemId,
                    TargetType.equalTo,
                    TargetUnit.count,
                    10,
                    Period.aDay,
                    1,
                    DateTime.now(),
                    null,
                    null,
                  ),
                ]);

        when(mockMemRepository
                .shipPrePostsBySourceMemId(_TestConstants.testMemId))
            .thenAnswer((_) async => [
                  MemPrePostEntity(
                    _TestConstants.testMemId,
                    _TestConstants.testMemId,
                    10,
                    _TestConstants.testMemId,
                    DateTime.now(),
                    null,
                    null,
                  ),
                ]);
      });

      testWidgets('mem when delete action is tapped.', (tester) async {
        when(mockMemClient.remove(_TestConstants.testMemId))
            .thenAnswer((_) async => true);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await _pumpAndSettle(
          tester,
          memId: _TestConstants.testMemId,
          container: container,
        );
        await tester.pump(const Duration(milliseconds: 200));

        final appBarFinder = find.byType(AppBar);
        expect(appBarFinder, findsOneWidget);

        final appBar = tester.widget<AppBar>(appBarFinder);
        expect(appBar.actions, isNotNull);
        expect(appBar.actions!.length, greaterThan(0));

        final removeAction = find.byKey(keyRemoveMem);
        if (removeAction.evaluate().isEmpty) {
          final menuButton = find.byType(PopupMenuButton);
          if (menuButton.evaluate().isNotEmpty) {
            await tester.tap(menuButton);
            await tester.pump(const Duration(milliseconds: 200));
          }
        }

        expect(removeAction, findsOneWidget);

        final listTile = tester.widget<ListTile>(removeAction);
        if (listTile.onTap != null) {
          listTile.onTap!();
          await tester.pump(const Duration(milliseconds: 200));
        } else {
          await tester.tap(removeAction, warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 200));
        }

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Can I remove this?'), findsOneWidget);

        await tester.pump();

        final okButton = find.byKey(keyOk);
        expect(okButton, findsOneWidget);
        await tester.tap(okButton);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(tester.takeException(), isNull);
        verify(mockMemClient.remove(_TestConstants.testMemId)).called(1);
        expect(
          container
              .read(removedMemProvider(_TestConstants.testMemId))
              ?.value
              .name,
          testMemName,
        );
      });
    });
  });
}
