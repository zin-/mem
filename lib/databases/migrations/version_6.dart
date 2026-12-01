import 'package:drift/drift.dart';
import 'package:mem/databases/database.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart'
    show MemNotificationType, MemNotification;
import 'package:mem/features/targets/rate.dart' show PeriodUnit;
import 'package:mem/features/targets/target.dart' show TargetType, TargetUnit;
import 'package:mem/framework/date_and_time/period.dart' show Period;

// targets と repeatByNDay を rates へ移した版
const schemaVersionWithRates = 6;

Future<void> migrate5To6(AppDatabase db, Migrator m) async {
  await m.createTable(db.rates);
  await _copyTargetsAndRepeatByNDay(db);
  await m.drop(db.targets);
}

Future<void> _copyTargetsAndRepeatByNDay(AppDatabase db) async {
  // 回数。前回からの間隔と N 日ごとは 1 回として移す
  const oneCount = 1;
  // 1 日・1 週・1 か月・1 年は、その単位の 1 つ
  const onePeriod = 1;
  // time がこれ未満の repeatByNDay は Rate にしない
  const minimumRepeatDays = 1;

  ({int? n, PeriodUnit? periodUnit}) periodRate(Period period) =>
      switch (period) {
        Period.aDay => (n: onePeriod, periodUnit: PeriodUnit.day),
        Period.aWeek => (n: onePeriod, periodUnit: PeriodUnit.week),
        Period.aMonth => (n: onePeriod, periodUnit: PeriodUnit.month),
        Period.threeMonth => (
            n: Period.threeMonth.months,
            periodUnit: PeriodUnit.month,
          ),
        Period.aYear => (n: onePeriod, periodUnit: PeriodUnit.year),
        Period.all => (n: null, periodUnit: null),
      };

  ({int n, PeriodUnit periodUnit})? intervalRate(int? seconds) {
    if (seconds == null) return null;
    final secondsPerHour = Duration.secondsPerMinute * Duration.minutesPerHour;
    if (seconds % secondsPerHour == 0) {
      final hours = seconds ~/ secondsPerHour;
      if (hours < 1) return null;
      return (n: hours, periodUnit: PeriodUnit.hour);
    }
    final minutes = seconds ~/ Duration.secondsPerMinute;
    if (minutes < 1) return null;
    return (n: minutes, periodUnit: PeriodUnit.minute);
  }

  Future<void> insertRate({
    required int memId,
    required String type,
    required String unit,
    required int value,
    required int? n,
    required PeriodUnit? periodUnit,
    required DateTime createdAt,
    required DateTime? updatedAt,
    required DateTime? archivedAt,
  }) =>
      db.into(db.rates).insert(
            RatesCompanion.insert(
              memId: memId,
              type: type,
              unit: unit,
              amount: value,
              periodUnitCount: Value(n),
              periodUnit: Value(periodUnit?.name),
              createdAt: createdAt,
              updatedAt: Value(updatedAt),
              archivedAt: Value(archivedAt),
            ),
          );

  final targetRows = await db.select(db.targets).get();
  for (final target in targetRows) {
    final mapped = periodRate(Period.values.byName(target.period));
    await insertRate(
      memId: target.memId,
      type: target.type,
      unit: target.unit,
      value: target.value,
      n: mapped.n,
      periodUnit: mapped.periodUnit,
      createdAt: target.createdAt,
      updatedAt: target.updatedAt,
      archivedAt: target.archivedAt,
    );
    final interval = intervalRate(target.secondsAfterLastAct);
    if (interval == null) continue;
    await insertRate(
      memId: target.memId,
      type: target.type,
      unit: TargetUnit.count.name,
      value: oneCount,
      n: interval.n,
      periodUnit: interval.periodUnit,
      createdAt: target.createdAt,
      updatedAt: target.updatedAt,
      archivedAt: target.archivedAt,
    );
  }

  final seen = {
    for (final rate in await db.select(db.rates).get())
      (
        rate.memId,
        rate.type,
        rate.unit,
        rate.amount,
        rate.periodUnitCount,
        rate.periodUnit,
      ),
  };
  final notifications = await db.select(db.memRepeatedNotifications).get();
  for (final notification in notifications) {
    if (notification.type != MemNotificationType.repeatByNDay.name ||
        notification.timeOfDaySeconds < minimumRepeatDays) {
      continue;
    }
    final key = (
      notification.memId,
      TargetType.equalTo.name,
      TargetUnit.count.name,
      oneCount,
      notification.timeOfDaySeconds,
      PeriodUnit.day.name,
    );
    if (!seen.add(key)) continue;
    await insertRate(
      memId: notification.memId,
      type: TargetType.equalTo.name,
      unit: TargetUnit.count.name,
      value: oneCount,
      n: notification.timeOfDaySeconds,
      periodUnit: PeriodUnit.day,
      createdAt: notification.createdAt,
      updatedAt: notification.updatedAt,
      archivedAt: notification.archivedAt,
    );
  }

  await (db.delete(db.memRepeatedNotifications)
        ..where(
          (row) =>
              row.type.equals(MemNotificationType.repeatByNDay.name) &
              row.timeOfDaySeconds.isBiggerOrEqualValue(minimumRepeatDays),
        ))
      .go();
}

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
    if ((n == null && periodUnit == null) ||
        periodUnit == PeriodUnit.all.name) {
      return Period.all;
    }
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
    final value = period == Period.all
        ? (rate.periodUnitCount ?? rate.amount)
        : rate.amount;
    final id = await db.into(db.targets).insert(
          TargetsCompanion.insert(
            memId: rate.memId,
            type: rate.type,
            unit: rate.unit,
            value: value,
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
