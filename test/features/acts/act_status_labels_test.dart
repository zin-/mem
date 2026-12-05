import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/acts/act_status_labels.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/modules/live_elapsed_time_text.dart';

ActCount _count(int memId, int value) {
  final at = DateAndTime(2026, 1, 1, 0);
  return ActCount(
    memId: memId,
    acts: [
      for (var index = 0; index < value; index++) FinishedAct(memId, at, at),
    ],
  );
}

ActDuration _duration(int memId, Duration value) {
  if (value == Duration.zero) {
    return ActDuration(memId: memId, acts: const []);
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

void main() {
  const memId = 1;

  Rate goal({
    required TargetUnit unit,
    required int value,
  }) =>
      Rate(
        type: TargetType.equalTo,
        periodUnitCount: minimumNaturalAmount,
        unit: unit,
        amount: value,
        periodUnit: PeriodUnit.week,
      );

  Future<void> pump(
    WidgetTester tester, {
    Act? act,
    Rate? goal,
    ActCount? count,
    ActDuration? duration,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActStatusLabels(
            act,
            [
              if (goal != null) (rate: goal, count: count, duration: duration),
            ],
            shownIn: Period.aWeek,
          ),
        ),
      ),
    );
  }

  testWidgets('hides state time unless active or paused', (tester) async {
    await pump(
      tester,
      act: FinishedAct(
        memId,
        DateAndTime(2026, 10, 30, 10),
        DateAndTime(2026, 10, 30, 11),
      ),
    );

    expect(find.byType(LiveElapsedTimeText), findsNothing);
    expect(find.text(' / '), findsNothing);
  });

  testWidgets('shows state time for active and paused', (tester) async {
    await pump(
      tester,
      act: ActiveAct(memId, DateAndTime(2026, 10, 30, 10)),
    );
    expect(find.byType(LiveElapsedTimeText), findsOneWidget);

    await pump(
      tester,
      act: PausedAct(memId, DateTime(2026, 10, 30, 10)),
    );
    expect(find.byType(LiveElapsedTimeText), findsOneWidget);
  });

  testWidgets('shows the day count to the right of state time', (tester) async {
    await pump(
      tester,
      act: ActiveAct(memId, DateAndTime(2026, 10, 30, 10)),
      goal: goal(unit: TargetUnit.count, value: 4),
      count: _count(memId, 2),
    );

    expect(find.text('2'), findsOneWidget);
    expect(find.text(' / '), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.byType(LiveElapsedTimeText), findsOneWidget);
    final row = tester.getRect(
      find
          .ancestor(
            of: find.byType(LiveElapsedTimeText),
            matching: find.byType(Row),
          )
          .first,
    );
    expect(
      tester.getCenter(find.byType(LiveElapsedTimeText)).dx,
      closeTo(row.center.dx, 1),
    );
    expect(
      tester.getTopRight(find.text('4')).dx,
      closeTo(row.right, 1),
    );
    expect(
      tester.getTopLeft(find.byType(LiveElapsedTimeText)).dx,
      lessThan(tester.getTopLeft(find.text('2')).dx),
    );
  });

  testWidgets('hides progress when no rate is saved', (tester) async {
    await pump(
      tester,
      count: _count(memId, 2),
    );

    expect(find.text(' / '), findsNothing);
    expect(find.text('2'), findsNothing);
  });

  testWidgets('shows recorded time over the time target', (tester) async {
    await pump(
      tester,
      goal: goal(unit: TargetUnit.time, value: 2 * 60 * 60),
      duration: _duration(memId, const Duration(minutes: 30)),
    );

    expect(find.text('30 m 00 s'), findsOneWidget);
    expect(find.text(' / '), findsOneWidget);
    expect(find.text('02 h 00 m'), findsOneWidget);
    expect(find.byType(LiveElapsedTimeText), findsNothing);
  });

  testWidgets('adds running time and ignores paused time', (tester) async {
    final runningSince =
        DateTime.now().subtract(const Duration(minutes: 2, seconds: 30));
    await pump(
      tester,
      act: ActiveAct(
        memId,
        DateAndTime.from(runningSince, timeOfDay: runningSince),
      ),
      goal: goal(unit: TargetUnit.time, value: 60 * 60),
      duration: _duration(memId, Duration.zero),
    );

    // 進捗と実行中表示が同じ経過を出す。秒はテスト中に進む
    expect(find.textContaining(RegExp(r'^02 m 3\d s$')), findsNWidgets(2));
    expect(find.text('01 h 00 m'), findsOneWidget);
    expect(find.byType(LiveElapsedTimeText), findsOneWidget);

    await pump(
      tester,
      act: PausedAct(
        memId,
        DateTime.now().subtract(const Duration(minutes: 10)),
      ),
      goal: goal(unit: TargetUnit.time, value: 2 * 60 * 60),
      duration: _duration(memId, const Duration(hours: 1)),
    );

    expect(find.text('01 h 00 m'), findsOneWidget);
    expect(find.text('01 h 10 m'), findsNothing);
    expect(find.text('02 h 00 m'), findsOneWidget);
    expect(find.byType(LiveElapsedTimeText), findsOneWidget);
  });
}
