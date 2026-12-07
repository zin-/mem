import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/acts/mem_act_breakdown.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

void main() {
  const clothesId = 1;
  const bottomsId = 2;
  const jeansId = 3;
  const topsId = 4;

  const clothesName = '服';
  const bottomsName = 'ボトムス';
  const jeansName = 'デニム';
  const topsName = 'トップス';

  // 回。2の冪なので、どの部分集合の和も別の値になる
  const clothesCount = 1;
  const bottomsCount = 2;
  const jeansCount = 4;
  const topsCount = 8;

  // 時間。回数と同じ2の冪。和が別の内訳と重ならない
  const clothesDuration = Duration(hours: 1);
  const bottomsDuration = Duration(hours: 2);
  const jeansDuration = Duration(hours: 4);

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

  Future<void> pumpChart(
    WidgetTester tester,
    MemActBreakdown breakdown,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActPieChart(
            breakdown,
            const {
              clothesId: clothesName,
              bottomsId: bottomsName,
              jeansId: jeansName,
              topsId: topsName,
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectLabel(
    WidgetTester tester,
    int index,
    String name,
    String formatted,
  ) {
    final label = find.byType(ActPieSliceLabel).at(index);
    expect(
      find.descendant(of: label, matching: find.text(name)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: label, matching: find.text(formatted)),
      findsOneWidget,
    );
  }

  testWidgets(
    'slices are the direct children then own, sized by count',
    (tester) async {
      final breakdown = MemActBreakdown.of(
        memId: clothesId,
        childIdsByParentId: const {
          clothesId: [bottomsId, topsId],
          bottomsId: [jeansId],
        },
        counts: [
          count(clothesId, clothesCount),
          count(bottomsId, bottomsCount),
          count(jeansId, jeansCount),
          count(topsId, topsCount),
        ],
        durations: [
          duration(clothesId, clothesDuration),
          duration(bottomsId, bottomsDuration),
          duration(jeansId, jeansDuration),
          duration(topsId, Duration.zero),
        ],
      );

      expect(breakdown, isNotNull);
      await pumpChart(tester, breakdown!);

      final sections =
          tester.widget<PieChart>(find.byType(PieChart)).data.sections;
      final scheme =
          Theme.of(tester.element(find.byType(ActPieChart))).colorScheme;
      final shortest =
          MediaQuery.sizeOf(tester.element(find.byType(ActPieChart)))
              .shortestSide;

      expect(
        sections.map((section) => section.value),
        [
          bottomsCount + jeansCount,
          topsCount,
          clothesCount,
        ],
      );
      expect(sections.map((section) => section.color), [
        scheme.primary,
        scheme.secondary,
        scheme.tertiary,
      ]);
      final pieSize = tester.getSize(find.byType(PieChart));
      expect(pieSize.width, pieSize.height);
      expect(
        sections.every((section) => section.radius == pieSize.shortestSide / 2),
        isTrue,
      );
      // ラベルが同じ枠を使う。画面の短い辺を直径にするとラベルの分だけはみ出す
      expect(pieSize.shortestSide, lessThan(shortest));
      expect(sections.every((section) => !section.showTitle), isTrue);
      expect(find.byType(ActPieSliceLabel), findsNWidgets(sections.length));
      expectLabel(tester, 0, bottomsName, '${bottomsCount + jeansCount}');
      expectLabel(tester, 1, topsName, '$topsCount');
      expectLabel(tester, 2, clothesName, '$clothesCount');
      expect(find.text(jeansName), findsNothing);

      final pieTop = tester.getRect(find.byType(PieChart)).top;
      // 凡例と円は隙間なく隣り合う。最後の下端は円の上端と一致する
      expect(
        [
          for (var index = 0; index < sections.length; index++)
            tester.getRect(find.byType(ActPieSliceLabel).at(index)).bottom,
        ],
        everyElement(lessThanOrEqualTo(pieTop)),
      );

      final icons = tester.widgetList<Icon>(find.byIcon(Icons.circle));
      expect(
        icons.map((icon) => icon.color),
        sections.map((section) => section.color),
      );
    },
  );

  testWidgets(
    'labels stay and the pie is absent when the count total is zero',
    (tester) async {
      final breakdown = MemActBreakdown.of(
        memId: clothesId,
        childIdsByParentId: const {
          clothesId: [bottomsId],
        },
        counts: const [],
        durations: const [],
      );

      expect(breakdown, isNotNull);
      await pumpChart(tester, breakdown!);

      expect(find.byType(PieChart), findsNothing);
      expect(find.byType(ActPieSliceLabel), findsNWidgets(2));
      // 回。記録が無いときの整数表示
      const zeroCountLabel = '0';
      expectLabel(tester, 0, bottomsName, zeroCountLabel);
      expectLabel(tester, 1, clothesName, zeroCountLabel);
    },
  );
}
