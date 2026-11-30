import 'package:drift/drift.dart';
import 'package:mem/databases/database.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/targets/rate.dart' show PeriodUnit;
import 'package:mem/features/targets/target.dart' show TargetType, TargetUnit;
import 'package:mem/framework/date_and_time/period.dart' show Period;

Future<void> migrate6To5(AppDatabase db, Migrator m) async {
  await m.createTable(db.targets);
  await _restoreTargetsAndRepeatByNDay(db);
  await m.drop(db.rates);
}

Future<void> _restoreTargetsAndRepeatByNDay(AppDatabase db) async {
  // 1 日・1 週・1 か月・1 年は n=1。time が 1 の N日ごとはこの目標と同じ形
  const onePeriod = 1;
  // 回数。間隔の Rate と、2 日以上の N日ごと
  const oneCount = 1;

  Period? periodOf(int? n, String? periodUnit) {
    if (n == null && periodUnit == null) return Period.all;
    if (n == onePeriod && periodUnit == PeriodUnit.day.name) {
      return Period.aDay;
    }
    if (n == onePeriod && periodUnit == PeriodUnit.week.name) {
      return Period.aWeek;
    }
    if (n == onePeriod && periodUnit == PeriodUnit.month.name) {
      return Period.aMonth;
    }
    if (n == Period.threeMonth.months && periodUnit == PeriodUnit.month.name) {
      return Period.threeMonth;
    }
    if (n == onePeriod && periodUnit == PeriodUnit.year.name) {
      return Period.aYear;
    }
    return null;
  }

  bool isInterval(Rate rate) =>
      rate.unit == TargetUnit.count.name &&
      rate.value == oneCount &&
      rate.n != null &&
      (rate.periodUnit == PeriodUnit.hour.name ||
          rate.periodUnit == PeriodUnit.minute.name);

  int secondsOf(Rate rate) {
    final secondsPerHour = Duration.secondsPerMinute * Duration.minutesPerHour;
    if (rate.periodUnit == PeriodUnit.hour.name) {
      return rate.n! * secondsPerHour;
    }
    return rate.n! * Duration.secondsPerMinute;
  }

  // n が 1 の日は目標に戻す。日送りの既定が 1 なので、通知行は足さない
  bool isRepeatByNDay(Rate rate) =>
      rate.type == TargetType.equalTo.name &&
      rate.unit == TargetUnit.count.name &&
      rate.value == oneCount &&
      rate.periodUnit == PeriodUnit.day.name &&
      rate.n != null &&
      rate.n! > onePeriod;

  final rates = await db.select(db.rates).get();
  final restored = <({
    int id,
    int memId,
    String type,
    DateTime createdAt,
    DateTime? updatedAt,
    DateTime? archivedAt,
  })>[];

  for (final rate in rates) {
    if (isInterval(rate)) continue;
    final period = periodOf(rate.n, rate.periodUnit);
    if (period == null) continue;
    final id = await db.into(db.targets).insert(
          TargetsCompanion.insert(
            memId: rate.memId,
            type: rate.type,
            unit: rate.unit,
            value: rate.value,
            period: period.name,
            createdAt: rate.createdAt,
            updatedAt: Value(rate.updatedAt),
            archivedAt: Value(rate.archivedAt),
          ),
        );
    restored.add((
      id: id,
      memId: rate.memId,
      type: rate.type,
      createdAt: rate.createdAt,
      updatedAt: rate.updatedAt,
      archivedAt: rate.archivedAt,
    ));
  }

  for (final rate in rates) {
    if (!isInterval(rate)) continue;
    final match = restored.singleWhere(
      (target) =>
          target.memId == rate.memId &&
          target.type == rate.type &&
          target.createdAt == rate.createdAt &&
          target.updatedAt == rate.updatedAt &&
          target.archivedAt == rate.archivedAt,
    );
    await (db.update(db.targets)..where((row) => row.id.equals(match.id)))
        .write(
      TargetsCompanion(
        secondsAfterLastAct: Value(secondsOf(rate)),
      ),
    );
  }

  for (final rate in rates) {
    if (!isRepeatByNDay(rate)) continue;
    final message = MemNotification.by(
      rate.memId,
      MemNotificationType.repeatByNDay,
      rate.n,
      null,
    ).message;
    await db.into(db.memRepeatedNotifications).insert(
          MemRepeatedNotificationsCompanion.insert(
            memId: rate.memId,
            type: MemNotificationType.repeatByNDay.name,
            timeOfDaySeconds: rate.n!,
            message: message,
            createdAt: rate.createdAt,
            updatedAt: Value(rate.updatedAt),
            archivedAt: Value(rate.archivedAt),
          ),
        );
  }
}
