import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/acts/target_progress_label.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/values/dimens.dart';

const _memId = 1;

ActCount _count(int value) => ActCount(
      memId: _memId,
      acts: [
        for (var index = 0; index < value; index++)
          FinishedAct(
            _memId,
            DateAndTime(2026, 1, 1, 0),
            DateAndTime(2026, 1, 1, 0),
          ),
      ],
    );

ActDuration _duration(Duration value) {
  if (value == Duration.zero) {
    return ActDuration(memId: _memId, acts: const []);
  }
  final start = DateAndTime(2026, 1, 1, 0);
  final end = start.add(value);
  return ActDuration(
    memId: _memId,
    acts: [
      FinishedAct(
        _memId,
        start,
        DateAndTime.from(end, timeOfDay: end),
      ),
    ],
  );
}

void main() {
  const count = 0;
  const targetValue = 5;
  // 日。1 日の行では 2 日を 1 日に換算しないので、期間は 2d
  const twoDays = 2;
  // 時間。1 日の行では 6 時間を 1 日に換算しないので、期間は 6h
  const sixHours = 6;
  // 分。1 日の行では 30 分を 1 日に換算しないので、期間は 30min
  const thirtyMinutes = 30;

  Rate goal({
    required TargetUnit unit,
    required int value,
    required Period period,
    int? periodUnitCount,
    PeriodUnit? periodUnit,
    TargetType targetType = TargetType.equalTo,
  }) {
    if (period == Period.all) {
      return Rate(
        type: targetType,
        periodUnitCount: value,
        unit: unit,
        amount: null,
        periodUnit: PeriodUnit.all,
      );
    }
    // 3 か月は月の 3 つ。それ以外の暦は 1 単位
    final n = periodUnitCount ??
        (period == Period.threeMonth ? period.months! : minimumNaturalAmount);
    return Rate(
      type: targetType,
      periodUnitCount: n,
      unit: unit,
      amount: value,
      periodUnit: periodUnit ??
          switch (period) {
            Period.aDay => PeriodUnit.day,
            Period.aWeek => PeriodUnit.week,
            Period.aMonth || Period.threeMonth => PeriodUnit.month,
            Period.aYear => PeriodUnit.year,
            Period.all => PeriodUnit.all,
          },
    );
  }

  void expectCentered(WidgetTester tester) {
    expect(
      tester.widget<Wrap>(find.byType(Wrap)).crossAxisAlignment,
      WrapCrossAlignment.center,
    );
  }

  void expectBoundMark(
    WidgetTester tester, {
    required String targetText,
    required String periodLabel,
    required IconData icon,
  }) {
    expectCentered(tester);

    final children = tester.widget<Wrap>(find.byType(Wrap)).children;
    final markIndex = children.indexWhere((child) {
      if (child is! Padding || child.child is! Icon) {
        return false;
      }
      return (child.child! as Icon).icon == icon;
    });
    expect(markIndex, greaterThan(0));

    final gap = children[markIndex] as Padding;
    expect(gap.padding, const EdgeInsets.only(left: targetBoundIconGap));
    final mark = gap.child! as Icon;
    final target = children[markIndex - 1];
    expect(target, isA<Text>());
    expect((target as Text).data, targetText);

    final style = DefaultTextStyle.of(
      tester.element(find.byWidget(target)),
    ).style;
    expect(mark.size, style.fontSize);
    expect(mark.color, style.color);

    final periodIndex = children.indexWhere(
      (child) => child is Text && child.data == periodLabel,
    );
    expect(periodIndex, greaterThan(markIndex));
  }

  Future<void> pump(
    WidgetTester tester, {
    ActCount? count,
    ActDuration? duration,
    required Rate target,
    required Period shownIn,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TargetProgressLabel(
            target,
            count: count,
            duration: duration,
            shownIn: shownIn,
          ),
        ),
      ),
    );
  }

  testWidgets('scales a daily count onto a week row', (tester) async {
    const dailyCount = 3;

    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: dailyCount,
        period: Period.aDay,
      ),
      shownIn: Period.aWeek,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsOneWidget);
    expect(find.text('21'), findsOneWidget);
    expect(find.text('$dailyCount'), findsNothing);
    expect(find.text('d'), findsNothing);
  });

  testWidgets('keeps a weekly count and its period on a day row',
      (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: targetValue,
        period: Period.aWeek,
      ),
      shownIn: Period.aDay,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsNWidgets(2));
    expect(find.text('$targetValue'), findsOneWidget);
    expect(find.text('w'), findsOneWidget);
    expect(find.text('1~'), findsNothing);
  });

  testWidgets('omits the period mark when the row matches the target',
      (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: targetValue,
        period: Period.aWeek,
      ),
      shownIn: Period.aWeek,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsOneWidget);
    expect(find.text('$targetValue'), findsOneWidget);
    expect(find.text('w'), findsNothing);
  });

  testWidgets('shows recorded time over the time target', (tester) async {
    const recorded = Duration(minutes: 30);
    const targetLength = Duration(hours: 3);

    await pump(
      tester,
      duration: _duration(recorded),
      target: goal(
        unit: TargetUnit.time,
        value: targetLength.inSeconds,
        period: Period.aDay,
      ),
      shownIn: Period.aDay,
    );

    expect(find.text('30 m 00 s'), findsOneWidget);
    expect(find.text(' / '), findsOneWidget);
    expect(find.text('03 h 00 m'), findsOneWidget);
  });

  testWidgets('scales a daily time target onto a week row', (tester) async {
    await pump(
      tester,
      duration: _duration(Duration.zero),
      target: goal(
        unit: TargetUnit.time,
        value: Duration(hours: 1).inSeconds,
        period: Period.aDay,
      ),
      shownIn: Period.aWeek,
    );

    expect(find.text('00 m 00 s'), findsOneWidget);
    expect(find.text(' / '), findsOneWidget);
    expect(find.text('07 h 00 m'), findsOneWidget);
    expect(find.text('d'), findsNothing);
  });

  testWidgets('scales a three month count onto a year row', (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: 1,
        period: Period.threeMonth,
      ),
      shownIn: Period.aYear,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsOneWidget);
    expect(find.text('4~'), findsOneWidget);
    expect(find.text('3m'), findsNothing);
  });

  testWidgets('keeps the period mark when the target has no fixed length',
      (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: targetValue,
        period: Period.all,
      ),
      shownIn: Period.aWeek,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsNWidgets(2));
    expect(find.text('$targetValue'), findsOneWidget);
    expect(find.text('all'), findsOneWidget);
    expect(find.text('w'), findsNothing);
  });

  testWidgets('keeps the period mark when the row has no fixed length',
      (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: targetValue,
        period: Period.aDay,
      ),
      shownIn: Period.all,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsNWidgets(2));
    expect(find.text('$targetValue'), findsOneWidget);
    expect(find.text('d'), findsOneWidget);
    expect(find.text('all'), findsNothing);
  });

  testWidgets('shows a down arrow for a less-than count', (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: targetValue,
        period: Period.aWeek,
        targetType: TargetType.lessThan,
      ),
      shownIn: Period.aDay,
    );

    expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward), findsNothing);
    expectBoundMark(
      tester,
      targetText: '$targetValue',
      periodLabel: 'w',
      icon: Icons.arrow_downward,
    );
  });

  testWidgets('shows an up arrow for a more-than time', (tester) async {
    const targetLength = Duration(hours: 3);

    await pump(
      tester,
      duration: _duration(Duration.zero),
      target: goal(
        unit: TargetUnit.time,
        value: targetLength.inSeconds,
        period: Period.aWeek,
        targetType: TargetType.moreThan,
      ),
      shownIn: Period.aDay,
    );

    expect(find.text('00 m 00 s'), findsOneWidget);
    expect(find.textContaining('03 h 00 m'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward), findsNothing);
    expectBoundMark(
      tester,
      targetText: '03 h 00 m',
      periodLabel: 'w',
      icon: Icons.arrow_upward,
    );
  });

  testWidgets('shows no bound arrow for an equal target', (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: targetValue,
        period: Period.aWeek,
      ),
      shownIn: Period.aDay,
    );

    expect(find.byIcon(Icons.arrow_downward), findsNothing);
    expect(find.byIcon(Icons.arrow_upward), findsNothing);
    expectCentered(tester);
  });

  testWidgets('shows 2d when two days do not convert onto a day row',
      (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: 1,
        period: Period.aDay,
        periodUnitCount: twoDays,
      ),
      shownIn: Period.aDay,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsNWidgets(2));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2d'), findsOneWidget);
    expect(find.text('d'), findsNothing);
    expect(find.text('2~'), findsNothing);
  });

  testWidgets('shows 3m when three months do not convert onto a day row',
      (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: 1,
        period: Period.threeMonth,
      ),
      shownIn: Period.aDay,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsNWidgets(2));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('3m'), findsOneWidget);
    expect(find.text('m'), findsNothing);
  });

  testWidgets('shows 6h when six hours do not convert onto a day row',
      (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: 1,
        period: Period.aDay,
        periodUnitCount: sixHours,
        periodUnit: PeriodUnit.hour,
      ),
      shownIn: Period.aDay,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsNWidgets(2));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('6h'), findsOneWidget);
    expect(find.text('h'), findsNothing);
    expect(find.text('4'), findsNothing);
  });

  testWidgets('shows 30min when thirty minutes do not convert onto a day row',
      (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: 1,
        period: Period.aDay,
        periodUnitCount: thirtyMinutes,
        periodUnit: PeriodUnit.minute,
      ),
      shownIn: Period.aDay,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsNWidgets(2));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('30min'), findsOneWidget);
    expect(find.text('min'), findsNothing);
  });

  testWidgets('shows y when a yearly count does not convert onto a day row',
      (tester) async {
    await pump(
      tester,
      count: _count(count),
      target: goal(
        unit: TargetUnit.count,
        value: targetValue,
        period: Period.aYear,
      ),
      shownIn: Period.aDay,
    );

    expect(find.text('$count'), findsOneWidget);
    expect(find.text(' / '), findsNWidgets(2));
    expect(find.text('$targetValue'), findsOneWidget);
    expect(find.text('y'), findsOneWidget);
  });
}
