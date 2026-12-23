import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/targets/rate_window.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/period.dart';

enum PeriodUnit { minute, hour, day, week, month, year, all }

// 自然数の下限。これ未満は Rate にも一生の M にもしない
const minimumNaturalAmount = 1;

class Rate {
  final TargetType type;
  final int periodUnitCount;
  final TargetUnit unit;
  final int? amount;
  final PeriodUnit periodUnit;
  final Set<int> weekdays;

  Rate({
    required this.type,
    required this.periodUnitCount,
    required this.unit,
    required this.amount,
    required this.periodUnit,
    Iterable<int> weekdays = const [],
  })  : weekdays = Set<int>.unmodifiable({...weekdays}),
        assert(
          periodUnitCount >= minimumNaturalAmount &&
              (periodUnit == PeriodUnit.all ||
                  (amount != null && amount >= minimumNaturalAmount)),
          'periodUnitCount and amount must be greater than 0',
        ),
        assert(
          periodUnit != PeriodUnit.all || amount == null,
          'amount must be null if periodUnit is all',
        );

  // 一生の M は periodUnitCount。それ以外の M は amount
  int get measure => periodUnit == PeriodUnit.all ? periodUnitCount : amount!;

  // ちょうどと上限は M 以上、より多いだけ M を超えたとき
  bool isAchieved(int actual) => switch (type) {
        TargetType.equalTo || TargetType.lessThan => actual >= measure,
        TargetType.moreThan => actual > measure,
      };

  RateWindow? window({
    required DateTime now,
    required TimeOfDay startOfDay,
    Act? latestAct,
    Act? scheduleAnchorAct,
  }) =>
      RateWindow.of(
        rate: this,
        now: now,
        startOfDay: startOfDay,
        latestAct: latestAct,
        scheduleAnchorAct: scheduleAnchorAct,
      );

  // 1 日 1 回の回数だけ、一覧は達成したら 0 に戻す
  bool get isOneDayCount =>
      unit == TargetUnit.count &&
      periodUnit == PeriodUnit.day &&
      periodUnitCount == minimumNaturalAmount;

  // 曜日が空なのは、1日の回数がすべての日だから。曜日は1日の回数だけ見る
  bool appliesOn(DateTime day) =>
      !isOneDayCount || weekdays.isEmpty || weekdays.contains(day.weekday);

  // 分。all は長さが無い。週・月・年は Period.fixedDays と同じ日数
  int? get lengthInMinutes => switch (periodUnit) {
        PeriodUnit.minute => periodUnitCount,
        PeriodUnit.hour => periodUnitCount * Duration.minutesPerHour,
        PeriodUnit.day => periodUnitCount * Duration.minutesPerDay,
        PeriodUnit.week =>
          periodUnitCount * Period.aWeek.fixedDays! * Duration.minutesPerDay,
        PeriodUnit.month =>
          periodUnitCount * Period.aMonth.fixedDays! * Duration.minutesPerDay,
        PeriodUnit.year =>
          periodUnitCount * Period.aYear.fixedDays! * Duration.minutesPerDay,
        PeriodUnit.all => null,
      };

  // 旧 Target の 1 件。3 か月は月を 3 つ、全期間は一生の M
  static Rate? ofTarget(Target target) {
    if (target.value < minimumNaturalAmount) return null;
    if (target.period == Period.all) {
      return Rate(
        type: target.targetType,
        periodUnitCount: target.value,
        unit: target.targetUnit,
        amount: null,
        periodUnit: PeriodUnit.all,
      );
    }
    return Rate(
      type: target.targetType,
      periodUnitCount: _unitCount(target.period),
      unit: target.targetUnit,
      amount: target.value,
      periodUnit: _unit(target.period),
    );
  }

  static int _unitCount(Period period) =>
      period == Period.threeMonth ? period.months! : minimumNaturalAmount;

  static PeriodUnit _unit(Period period) => switch (period) {
        Period.aDay => PeriodUnit.day,
        Period.aWeek => PeriodUnit.week,
        Period.aMonth || Period.threeMonth => PeriodUnit.month,
        Period.aYear => PeriodUnit.year,
        Period.all => PeriodUnit.all,
      };
}
