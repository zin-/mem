import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/rate_view_data.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_states.dart';
import 'package:mem/features/targets/target_view.dart';
import 'package:mem/framework/date_and_time/time_text_form_field.dart';
import 'package:mem/framework/view/integer_text_form_field.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';

class _FakeTargetState extends TargetState {
  final RateEditing _editing;

  _FakeTargetState(this._editing);

  @override
  Future<RateEditing> build(int? memId) async => _editing;
}

void main() {
  // 回。週 3 回や、1 日 2 回
  const threeCounts = 3;
  const twoCounts = 2;
  // 日・時。2 日に 1 回、6 時間に 1 回
  const twoDays = 2;
  const sixHours = 6;
  // 回。全期間の 5 回
  const lifetimeCount = 5;
  // 秒。1 日 30 分
  const thirtyMinutes = 30 * 60;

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

    testWidgets('adds and removes a rate row', (tester) async {
      final container = await _pump(tester, RateEditing.initial());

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
  });
}

Future<ProviderContainer> _pump(
    WidgetTester tester, RateEditing editing) async {
  final container = ProviderContainer(
    overrides: [
      targetStateProvider(1).overrideWith(() => _FakeTargetState(editing)),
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
  await tester.pumpAndSettle();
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
