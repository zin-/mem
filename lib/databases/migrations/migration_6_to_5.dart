import 'package:drift/drift.dart';
import 'package:mem/databases/database.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/targets/rate.dart' show PeriodUnit;
import 'package:mem/features/targets/target.dart' show TargetType, TargetUnit;
import 'package:mem/framework/date_and_time/period.dart' show Period;

Future<void> migrate6To5(AppDatabase db, Migrator m) async {
  await _renameLegacyRateColumns(db);
  await m.createTable(db.targets);
  await _restoreTargetsAndRepeatByNDay(db);
  await m.drop(db.rates);
}

Future<void> _renameLegacyRateColumns(AppDatabase db) async {
  final info = await db.customSelect('PRAGMA table_info(rates)').get();
  final names = info.map((row) => row.read<String>('name')).toSet();
  // すでに 6 へ上げた表は n と value のままなので、戻す前に今の列名へ揃える
  if (!names.contains('n')) return;
  await db.customStatement(
    'ALTER TABLE rates RENAME COLUMN n TO period_unit_count',
  );
  await db.customStatement(
    'ALTER TABLE rates RENAME COLUMN value TO amount',
  );
}

Future<void> _restoreTargetsAndRepeatByNDay(AppDatabase db) async {
  // 1 日・1 週・1 か月・1 年は periodUnitCount が 1。time が 1 の N日ごとはこの目標と同じ形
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
      rate.amount == oneCount &&
      rate.periodUnitCount != null &&
      (rate.periodUnit == PeriodUnit.hour.name ||
          rate.periodUnit == PeriodUnit.minute.name);

  int secondsOf(Rate rate) {
    final secondsPerHour = Duration.secondsPerMinute * Duration.minutesPerHour;
    if (rate.periodUnit == PeriodUnit.hour.name) {
      return rate.periodUnitCount! * secondsPerHour;
    }
    return rate.periodUnitCount! * Duration.secondsPerMinute;
  }

  // periodUnitCount が 1 の日は目標に戻す。日送りの既定が 1 なので、通知行は足さない
  bool isRepeatByNDay(Rate rate) =>
      rate.type == TargetType.equalTo.name &&
      rate.unit == TargetUnit.count.name &&
      rate.amount == oneCount &&
      rate.periodUnit == PeriodUnit.day.name &&
      rate.periodUnitCount != null &&
      rate.periodUnitCount! > onePeriod;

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
    final period = periodOf(rate.periodUnitCount, rate.periodUnit);
    if (period == null) continue;
    final id = await db.into(db.targets).insert(
          TargetsCompanion.insert(
            memId: rate.memId,
            type: rate.type,
            unit: rate.unit,
            value: rate.amount,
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
      rate.periodUnitCount,
      null,
    ).message;
    await db.into(db.memRepeatedNotifications).insert(
          MemRepeatedNotificationsCompanion.insert(
            memId: rate.memId,
            type: MemNotificationType.repeatByNDay.name,
            timeOfDaySeconds: rate.periodUnitCount!,
            message: message,
            createdAt: rate.createdAt,
            updatedAt: Value(rate.updatedAt),
            archivedAt: Value(rate.archivedAt),
          ),
        );
  }
}
