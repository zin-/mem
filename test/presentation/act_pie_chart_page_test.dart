import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/acts/acts_summary.dart';
import 'package:mem/features/acts/mem_act_breakdown.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart_provider.dart';
import 'package:mem/features/acts/pie_chart/pie_chart_page.dart';
import 'package:mem/features/settings/constants.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/duration_ext.dart';
import 'package:mem/framework/date_and_time/period.dart';

void main() {
  const clothesId = 1;
  const bottomsId = 2;
  const topsId = 3;

  const clothesName = '服';
  const bottomsName = 'ボトムス';
  const topsName = 'トップス';

  // 回。2の冪なので、どの部分集合の和も別の値になる
  const clothesCount = 1;
  const bottomsCount = 2;
  const topsCount = 4;

  // 時間。回数と同じ2の冪。和が別の内訳と重ならない
  const clothesDuration = Duration(hours: 1);
  const bottomsDuration = Duration(hours: 2);

  ActCount count(int memId, int value) {
    final at = DateAndTime(2026, 1, 1, 0);
    return ActCount(
      memId: memId,
      acts: [
        for (var index = 0; index < value; index++) FinishedAct(memId, at, at),
      ],
    );
  }

  ActDuration duration(int memId, Duration value) {
    if (value == Duration.zero) {
      return ActDuration(memId: memId, acts: const <Act>[]);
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

  MemActBreakdown breakdownOf({
    required Map<int, List<int>> childIdsByParentId,
    required List<ActCount> counts,
    required List<ActDuration> durations,
  }) {
    final breakdown = MemActBreakdown.of(
      memId: clothesId,
      childIdsByParentId: childIdsByParentId,
      counts: counts,
      durations: durations,
    );
    expect(breakdown, isNotNull);
    return breakdown!;
  }

  Future<void> pumpPage(WidgetTester tester, MemActBreakdown breakdown) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferenceProvider(startOfDayKey).overrideWith(
            () => _FakeStartOfDay(),
          ),
          actPieChartProvider.overrideWith(
            (ref, _) => ActPieChartLoad.of(
              breakdown: breakdown,
              nameByMemId: const {
                clothesId: clothesName,
                bottomsId: bottomsName,
                topsId: topsName,
              },
            ),
          ),
        ],
        child: const MaterialApp(
          home: PieChartPage(memId: clothesId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectLabel(
    WidgetTester tester,
    int index,
    String name,
    String amount,
  ) {
    final label = find.byType(ActPieSliceLabel).at(index);
    expect(
      find.descendant(of: label, matching: find.text(name)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: label, matching: find.text(amount)),
      findsOneWidget,
    );
  }

  List<PieChartSectionData> sections(WidgetTester tester) =>
      tester.widget<PieChart>(find.byType(PieChart)).data.sections;

  Future<void> select(WidgetTester tester, AggregationType type) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text(type.name));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'selecting time sizes slices by seconds and count restores integers',
    (tester) async {
      final breakdown = breakdownOf(
        childIdsByParentId: const {
          clothesId: [bottomsId, topsId],
        },
        counts: [
          count(clothesId, clothesCount),
          count(bottomsId, bottomsCount),
          count(topsId, topsCount),
        ],
        durations: [
          duration(clothesId, clothesDuration),
          duration(bottomsId, bottomsDuration),
          duration(topsId, Duration.zero),
        ],
      );

      await pumpPage(tester, breakdown);

      expect(
        find.text('$clothesName : ${AggregationType.count.name}'),
        findsOneWidget,
      );
      expect(
        sections(tester).map((section) => section.value),
        [
          bottomsCount.toDouble(),
          topsCount.toDouble(),
          clothesCount.toDouble(),
        ],
      );
      expectLabel(tester, 0, bottomsName, '$bottomsCount');
      expectLabel(tester, 1, topsName, '$topsCount');
      expectLabel(tester, 2, clothesName, '$clothesCount');
      expect(find.text(bottomsDuration.format()), findsNothing);
      expect(find.text(Duration.zero.format()), findsNothing);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<PopupMenuItem<Period>>(
              find.widgetWithText(
                PopupMenuItem<Period>,
                AggregationType.count.name,
              ),
            )
            .enabled,
        isFalse,
      );
      await tester.tap(find.text(AggregationType.time.name));
      await tester.pumpAndSettle();

      expect(
        find.text('$clothesName : ${AggregationType.time.name}'),
        findsOneWidget,
      );
      final timeSections = sections(tester);
      final scheme =
          Theme.of(tester.element(find.byType(ActPieChart))).colorScheme;
      expect(
        timeSections.map((section) => section.value),
        [
          bottomsDuration.inSeconds.toDouble(),
          clothesDuration.inSeconds.toDouble(),
        ],
      );
      expect(
        timeSections.map((section) => section.color),
        [scheme.primary, scheme.tertiary],
      );
      expect(find.byType(ActPieSliceLabel), findsNWidgets(3));
      expectLabel(tester, 0, bottomsName, bottomsDuration.format());
      expectLabel(tester, 1, topsName, Duration.zero.format());
      expectLabel(tester, 2, clothesName, clothesDuration.format());
      expect(find.text('$bottomsCount'), findsNothing);
      expect(find.text('$topsCount'), findsNothing);
      expect(find.text('$clothesCount'), findsNothing);
      expect(
        tester.widgetList<Icon>(find.byIcon(Icons.circle)).map(
              (icon) => icon.color,
            ),
        [scheme.primary, scheme.secondary, scheme.tertiary],
      );

      await select(tester, AggregationType.count);

      expect(
        find.text('$clothesName : ${AggregationType.count.name}'),
        findsOneWidget,
      );
      expect(
        sections(tester).map((section) => section.value),
        [
          bottomsCount.toDouble(),
          topsCount.toDouble(),
          clothesCount.toDouble(),
        ],
      );
      expectLabel(tester, 0, bottomsName, '$bottomsCount');
      expectLabel(tester, 1, topsName, '$topsCount');
      expectLabel(tester, 2, clothesName, '$clothesCount');
    },
  );

  testWidgets(
    'hides the pie and keeps labels when the selected total is zero',
    (tester) async {
      final breakdown = breakdownOf(
        childIdsByParentId: const {
          clothesId: [bottomsId],
        },
        counts: [
          count(clothesId, clothesCount),
          count(bottomsId, bottomsCount),
        ],
        durations: [
          duration(clothesId, Duration.zero),
          duration(bottomsId, Duration.zero),
        ],
      );

      await pumpPage(tester, breakdown);

      expect(find.byType(PieChart), findsOneWidget);
      expectLabel(tester, 0, bottomsName, '$bottomsCount');
      expectLabel(tester, 1, clothesName, '$clothesCount');

      await select(tester, AggregationType.time);

      expect(find.byType(PieChart), findsNothing);
      expect(find.byType(ActPieSliceLabel), findsNWidgets(2));
      expectLabel(tester, 0, bottomsName, Duration.zero.format());
      expectLabel(tester, 1, clothesName, Duration.zero.format());
    },
  );
}

class _FakeStartOfDay extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) => defaultStartOfDay;
}
