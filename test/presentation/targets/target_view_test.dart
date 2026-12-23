import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem, Rate;
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/rate_view_data.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/features/targets/target_states.dart';
import 'package:mem/features/targets/target_view.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/time_text_form_field.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/framework/view/integer_text_form_field.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';

class _FakeTargetState extends TargetState {
  final Future<RateEditing> Function() _load;

  _FakeTargetState(RateEditing editing) : _load = (() async => editing);

  _FakeTargetState.fromFuture(this._load);

  @override
  Future<RateEditing> build(int? memId) => _load();
}

void main() {
  // 回。週 3 回や、1 日 2 回
  const threeCounts = 3;
  const twoCounts = 2;
  // 日・時。2 日に 1 回、6 時間に 1 回
  const twoDays = 2;
  const sixHours = 6;
  // 回。全期間の 5 回と、重複した全期間入力の 2 件目（10 回）
  const lifetimeCount = 5;
  const secondLifetimeCount = 10;
  // 秒。1 日 30 分
  const thirtyMinutes = 30 * 60;
  // 秒。上限の 99 時間を 1 分超える値（ピッカーで選択でき、上限ガードで無視される）
  const overMaxTime = 99 * Duration.secondsPerHour + Duration.secondsPerMinute;

  group('TargetText', () {
    testWidgets('shows N, several rows, and a lifetime amount without N',
        (tester) async {
      await _pump(
        tester,
        RateEditing(
          rows: [
            RateViewData(
              Rate(
                type: TargetType.moreThan,
                periodUnitCount: 1,
                unit: TargetUnit.count,
                amount: twoCounts,
                periodUnit: PeriodUnit.day,
              ),
              id: 0,
            ),
            RateViewData(
              Rate(
                type: TargetType.equalTo,
                periodUnitCount: sixHours,
                unit: TargetUnit.count,
                amount: 1,
                periodUnit: PeriodUnit.hour,
              ),
              id: 1,
            ),
          ],
          lifetime: RateViewData(
            Rate(
              type: TargetType.equalTo,
              periodUnitCount: lifetimeCount,
              unit: TargetUnit.count,
              amount: null,
              periodUnit: PeriodUnit.all,
            ),
            id: 0,
          ),
          nextRowId: 2,
        ),
      );

      expect(find.byType(TargetText), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byKey(keyRateRow(0)), findsOneWidget);
      expect(find.byKey(keyRateRow(1)), findsOneWidget);
      expect(_text(tester, keyRateAmount(0)), '$twoCounts');
      expect(_text(tester, keyRatePeriodUnitCount(0)), '1');
      expect(_text(tester, keyRateAmount(1)), '1');
      expect(_text(tester, keyRatePeriodUnitCount(1)), '$sixHours');
      expect(
          _dropdown<PeriodUnit>(tester, keyRateRow(0)).value, PeriodUnit.day);
      expect(
        _dropdown<PeriodUnit>(tester, keyRateRow(1)).value,
        PeriodUnit.hour,
      );
      expect(_dropdown<TargetType>(tester, keyRateRow(0)).value,
          TargetType.moreThan);
      expect(find.byKey(keyDeleteRate(0)), findsOneWidget);
      expect(find.byKey(keyDeleteRate(1)), findsOneWidget);
      expect(find.byKey(keyAddRate), findsOneWidget);
      expect(find.byType(TimeTextFormField), findsNothing);

      expect(find.byKey(keyLifetimeRow), findsOneWidget);
      expect(_text(tester, keyLifetimeAmount), '$lifetimeCount');
      expect(
        find.descendant(
          of: find.byKey(keyLifetimeRow),
          matching: find.byType(DropdownButton<PeriodUnit>),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(keyLifetimeRow),
          matching: find.byType(IntegerTextFormField),
        ),
        findsOneWidget,
      );
    });

    testWidgets('starts with no remaining rate row and adds one', (tester) async {
      final container = await _pump(tester, RateEditing.initial());

      expect(find.byKey(keyRateRow(0)), findsNothing);
      expect(find.byKey(keyAddRate), findsOneWidget);
      expect(
        container.read(targetStateProvider(1)).requireValue.rows,
        isEmpty,
      );

      await tester.tap(find.byKey(keyAddRate));
      await tester.pumpAndSettle();

      expect(find.byKey(keyRateRow(0)), findsOneWidget);
      expect(
        container.read(targetStateProvider(1)).requireValue.rows,
        hasLength(1),
      );
    });

    testWidgets('adds and removes a rate row', (tester) async {
      final container = await _pump(tester, RateEditing.initial());

      await tester.tap(find.byKey(keyAddRate));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(keyAddRate));
      await tester.pumpAndSettle();

      expect(find.byKey(keyRateRow(0)), findsOneWidget);
      expect(find.byKey(keyRateRow(1)), findsOneWidget);
      expect(
        container.read(targetStateProvider(1)).requireValue.rows,
        hasLength(2),
      );

      await tester.tap(find.byKey(keyDeleteRate(0)));
      await tester.pumpAndSettle();

      expect(find.byKey(keyRateRow(0)), findsNothing);
      expect(find.byKey(keyRateRow(1)), findsOneWidget);
      expect(
        container.read(targetStateProvider(1)).requireValue.rows.single.id,
        1,
      );
    });

    testWidgets('stores N and the period unit from the row', (tester) async {
      final container = await _pump(tester, RateEditing.initial());

      await tester.tap(find.byKey(keyAddRate));
      await tester.pumpAndSettle();

      await tester.enterText(_field(keyRatePeriodUnitCount(0)), '$twoDays');
      await tester.pumpAndSettle();

      await tester.tap(_dropdownFinder<PeriodUnit>(keyRateRow(0)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(PeriodUnit.week.name).last);
      await tester.pumpAndSettle();

      final row =
          container.read(targetStateProvider(1)).requireValue.rows.single;
      expect(row.value.periodUnitCount, twoDays);
      expect(row.value.periodUnit, PeriodUnit.week);
    });

    testWidgets('stores the comparison chosen on the row', (tester) async {
      final container = await _pump(tester, RateEditing.initial());

      await tester.tap(find.byKey(keyAddRate));
      await tester.pumpAndSettle();

      await tester.tap(_dropdownFinder<TargetType>(keyRateRow(0)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(TargetType.lessThan.name).last);
      await tester.pumpAndSettle();

      expect(
        container
            .read(targetStateProvider(1))
            .requireValue
            .rows
            .single
            .value
            .type,
        TargetType.lessThan,
      );
    });

    testWidgets('omits an amount of 0 and keeps a lifetime amount',
        (tester) async {
      final container = await _pump(
        tester,
        RateEditing(
          rows: [
            RateViewData(
              Rate(
                type: TargetType.equalTo,
                periodUnitCount: 1,
                unit: TargetUnit.count,
                amount: threeCounts,
                periodUnit: PeriodUnit.week,
              ),
              id: 0,
            ),
          ],
          lifetime: RateViewData.blankLifetime(),
          nextRowId: 1,
        ),
      );

      await tester.enterText(_field(keyRateAmount(0)), '0');
      await tester.pumpAndSettle();
      expect(
        container.read(targetStateProvider(1)).requireValue.toRates(),
        isEmpty,
      );

      await tester.enterText(_field(keyLifetimeAmount), '$lifetimeCount');
      await tester.pumpAndSettle();

      final rates =
          container.read(targetStateProvider(1)).requireValue.toRates();
      expect(rates, hasLength(1));
      expect(rates.single.periodUnit, PeriodUnit.all);
      expect(rates.single.periodUnitCount, lifetimeCount);
      expect(rates.single.amount, isNull);
      expect(rates.single.unit, TargetUnit.count);
    });

    testWidgets('shows a time amount as a time field', (tester) async {
      final container = await _pump(
        tester,
        RateEditing(
          rows: [
            RateViewData(
              Rate(
                type: TargetType.lessThan,
                periodUnitCount: 1,
                unit: TargetUnit.time,
                amount: thirtyMinutes,
                periodUnit: PeriodUnit.day,
              ),
              id: 0,
            ),
          ],
          lifetime: RateViewData.blankLifetime(),
          nextRowId: 1,
        ),
      );

      expect(
        tester.widget(find.byKey(keyRateAmount(0))),
        isA<TimeTextFormField>(),
      );
      expect(find.text('0 h 30 m'), findsOneWidget);
      expect(_text(tester, keyRatePeriodUnitCount(0)), '1');

      await tester.tap(_dropdownFinder<TargetUnit>(keyLifetimeRow));
      await tester.pumpAndSettle();
      await tester.tap(find.text(TargetUnit.time.name).last);
      await tester.pumpAndSettle();

      expect(
        container.read(targetStateProvider(1)).requireValue.lifetime.value.unit,
        TargetUnit.time,
      );
      expect(
        tester.widget(find.byKey(keyLifetimeAmount)),
        isA<TimeTextFormField>(),
      );
    });

    testWidgets('shows loading indicator while loading and error text on error',
        (tester) async {
      final completer = Completer<RateEditing>();
      await _pumpState(
        tester,
        _FakeTargetState.fromFuture(() => completer.future),
        settle: false,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await _pumpState(
        tester,
        _FakeTargetState.fromFuture(() => Future.error(Exception('failed'))),
      );
      expect(find.text('Oops, something unexpected happened'), findsOneWidget);
    });

    testWidgets('stores unit on rate row and comparison on lifetime row',
        (tester) async {
      final container = await _pump(tester, RateEditing.initial());

      await tester.tap(find.byKey(keyAddRate));
      await tester.pumpAndSettle();

      await tester.tap(_dropdownFinder<TargetUnit>(keyRateRow(0)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(TargetUnit.time.name).last);
      await tester.pumpAndSettle();

      expect(
        container
            .read(targetStateProvider(1))
            .requireValue
            .rows
            .single
            .value
            .unit,
        TargetUnit.time,
      );
      expect(
        tester.widget(find.byKey(keyRateAmount(0))),
        isA<TimeTextFormField>(),
      );

      await tester.tap(_dropdownFinder<TargetType>(keyLifetimeRow));
      await tester.pumpAndSettle();
      await tester.tap(find.text(TargetType.moreThan.name).last);
      await tester.pumpAndSettle();

      expect(
        container.read(targetStateProvider(1)).requireValue.lifetime.value.type,
        TargetType.moreThan,
      );
    });

    testWidgets('ignores empty integer inputs on amount and period unit count',
        (tester) async {
      final container = await _pump(
        tester,
        RateEditing(
          rows: [
            RateViewData(
              Rate(
                type: TargetType.equalTo,
                periodUnitCount: twoDays,
                unit: TargetUnit.count,
                amount: twoCounts,
                periodUnit: PeriodUnit.day,
              ),
              id: 0,
            ),
          ],
          lifetime: RateViewData.blankLifetime(),
          nextRowId: 1,
        ),
      );

      await tester.enterText(_field(keyRateAmount(0)), '');
      await tester.pumpAndSettle();
      await tester.enterText(_field(keyRatePeriodUnitCount(0)), '');
      await tester.pumpAndSettle();

      final row =
          container.read(targetStateProvider(1)).requireValue.rows.single;
      expect(row.amount, twoCounts);
      expect(row.value.periodUnitCount, twoDays);
    });

    testWidgets('updates time amount from picker and ignores values over max',
        (tester) async {
      final container = await _pump(
        tester,
        RateEditing(
          rows: [
            RateViewData(
              Rate(
                type: TargetType.equalTo,
                periodUnitCount: 1,
                unit: TargetUnit.time,
                amount: thirtyMinutes,
                periodUnit: PeriodUnit.day,
              ),
              id: 0,
            ),
            RateViewData(
              Rate(
                type: TargetType.equalTo,
                periodUnitCount: 1,
                unit: TargetUnit.time,
                amount: overMaxTime,
                periodUnit: PeriodUnit.day,
              ),
              id: 1,
            ),
          ],
          lifetime: RateViewData.blankLifetime(),
          nextRowId: 2,
        ),
      );

      var updateCount = 0;
      container.listen(targetStateProvider(1), (_, __) => updateCount++);

      await tester.tap(
        find.descendant(
          of: find.byKey(keyRateAmount(0)),
          matching: find.byIcon(Icons.add),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(updateCount, 1);
      expect(
        container.read(targetStateProvider(1)).requireValue.rows[0].amount,
        thirtyMinutes,
      );

      await tester.tap(
        find.descendant(
          of: find.byKey(keyRateAmount(1)),
          matching: find.byIcon(Icons.add),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(updateCount, 1);
      expect(
        container.read(targetStateProvider(1)).requireValue.rows[1].amount,
        overMaxTime,
      );
    });
  });

  group('RateEditing', () {
    test('fromRates splits periodic rates and keeps the first lifetime rate',
        () {
      final dayRate = Rate(
        type: TargetType.moreThan,
        periodUnitCount: 1,
        unit: TargetUnit.count,
        amount: twoCounts,
        periodUnit: PeriodUnit.day,
      );
      final hourRate = Rate(
        type: TargetType.equalTo,
        periodUnitCount: sixHours,
        unit: TargetUnit.count,
        amount: 1,
        periodUnit: PeriodUnit.hour,
      );
      final firstLifetime = Rate(
        type: TargetType.equalTo,
        periodUnitCount: lifetimeCount,
        unit: TargetUnit.count,
        amount: null,
        periodUnit: PeriodUnit.all,
      );
      final secondLifetime = Rate(
        type: TargetType.lessThan,
        periodUnitCount: secondLifetimeCount,
        unit: TargetUnit.count,
        amount: null,
        periodUnit: PeriodUnit.all,
      );

      final editing = RateEditing.fromRates([
        dayRate,
        firstLifetime,
        hourRate,
        secondLifetime,
      ]);

      expect(editing.rows, hasLength(1));
      expect(editing.rows[0].id, 0);
      expect(editing.rows[0].value, hourRate);
      expect(editing.nextRowId, 1);
      expect(editing.dailyCountOn(DateTime.monday), twoCounts);
      expect(editing.dailyCountOn(DateTime.sunday), twoCounts);
      expect(editing.dailyCountType, TargetType.moreThan);
      expect(editing.lifetime.value, firstLifetime);
      expect(editing.lifetime.amount, lifetimeCount);
    });

    test('fromRates uses a blank lifetime when none is given', () {
      final empty = RateEditing.fromRates(const []);
      expect(empty.rows, isEmpty);
      expect(empty.nextRowId, 0);
      expect(empty.lifetime.amount, 0);
      expect(empty.lifetime.toRate(), isNull);
    });

    test('toRates keeps non-zero rows and lifetime and drops zero rows', () {
      final periodic = Rate(
        type: TargetType.equalTo,
        periodUnitCount: 1,
        unit: TargetUnit.count,
        amount: threeCounts,
        periodUnit: PeriodUnit.week,
      );
      final lifetime = Rate(
        type: TargetType.equalTo,
        periodUnitCount: lifetimeCount,
        unit: TargetUnit.count,
        amount: null,
        periodUnit: PeriodUnit.all,
      );
      final editing = RateEditing(
        rows: [
          RateViewData(periodic, id: 0),
          RateViewData.blank(1),
        ],
        lifetime: RateViewData(lifetime, id: 0),
        nextRowId: 2,
      );

      expect(editing.toRates(), [periodic, lifetime]);
    });
  });

  group('TargetState', () {
    setUp(() {
      Singleton.override<DriftDatabaseAccessor>(
        DriftDatabaseAccessor.withDatabase(AppDatabase.memory()),
      );
      Singleton.reset<MemRepository>();
      Singleton.reset<TargetRepository>();
      MemService.resetSingleton();
    });

    tearDown(() async {
      await DriftRepository.close();
      Singleton.reset<MemRepository>();
      Singleton.reset<TargetRepository>();
      MemService.resetSingleton();
    });

    test('build returns initial editing when memId is null', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final editing = await container.read(targetStateProvider(null).future);

      expect(editing.rows, isEmpty);
      expect(editing.lifetime.amount, 0);
      expect(editing.nextRowId, 0);
    });

    test('build loads saved rates for an existing memId', () async {
      final periodic = Rate(
        type: TargetType.moreThan,
        periodUnitCount: twoDays,
        unit: TargetUnit.count,
        amount: twoCounts,
        periodUnit: PeriodUnit.day,
      );
      final lifetime = Rate(
        type: TargetType.equalTo,
        periodUnitCount: lifetimeCount,
        unit: TargetUnit.count,
        amount: null,
        periodUnit: PeriodUnit.all,
      );
      final saved = (await MemService().save(
        (
          MemViewData(Mem(null, 'habit', null, null)),
          <MemItemEntityV1>[],
          null,
          null,
        ),
        rates: [periodic, lifetime],
      ))
          .$4;

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final editing =
          await container.read(targetStateProvider(saved.id).future);

      expect(editing.rows, hasLength(1));
      final loadedPeriodic = editing.rows.single.value;
      expect(loadedPeriodic.type, TargetType.moreThan);
      expect(loadedPeriodic.periodUnitCount, twoDays);
      expect(loadedPeriodic.unit, TargetUnit.count);
      expect(loadedPeriodic.amount, twoCounts);
      expect(loadedPeriodic.periodUnit, PeriodUnit.day);

      final loadedLifetime = editing.lifetime.value;
      expect(loadedLifetime.type, TargetType.equalTo);
      expect(loadedLifetime.periodUnitCount, lifetimeCount);
      expect(loadedLifetime.unit, TargetUnit.count);
      expect(loadedLifetime.amount, isNull);
      expect(loadedLifetime.periodUnit, PeriodUnit.all);
    });
  });
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  RateEditing editing,
) =>
    _pumpState(tester, _FakeTargetState(editing));

Future<ProviderContainer> _pumpState(
  WidgetTester tester,
  TargetState state, {
  bool settle = true,
}) async {
  final container = ProviderContainer(
    overrides: [
      targetStateProvider(1).overrideWith(() => state),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: TargetText(1),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return container;
}

Finder _field(Key key) => find.descendant(
      of: find.byKey(key),
      matching: find.byType(TextFormField),
    );

String _text(WidgetTester tester, Key key) {
  final field = tester.widget<TextFormField>(_field(key));
  return field.controller?.text ?? field.initialValue ?? '';
}

Finder _dropdownFinder<T>(Key scope) => find.descendant(
      of: find.byKey(scope),
      matching: find.byType(DropdownButton<T>),
    );

DropdownButton<T> _dropdown<T>(WidgetTester tester, Key scope) =>
    tester.widget<DropdownButton<T>>(_dropdownFinder<T>(scope));
