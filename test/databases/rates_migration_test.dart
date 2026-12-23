import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart';
import 'package:mem/databases/migrations/version_10.dart'
    show schemaVersionWithWeekdaySchedule;
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/targets/rate.dart' show PeriodUnit;
import 'package:mem/features/targets/target.dart' show TargetType, TargetUnit;
import 'package:mem/framework/date_and_time/period.dart';

// rates へ移す schema
const _schemaWithRates = 6;

// その直前。targets と repeatByNDay がまだ元の表にある
const _schemaBeforeRates = _schemaWithRates - 1;

void main() {
  test('rates columns follow the Rate field order', () async {
    final db = AppDatabase.memory();
    await Migrator(db).createAll();
    final info = await db.customSelect('PRAGMA table_info(rates)').get();
    // BaseColumns と id は他の表と同じ位置。続けて Rate の type, periodUnitCount, unit, amount, periodUnit, weekdays。
    // mem_id は targets と同じく末尾
    expect(
      info.map((row) => row.read<String>('name')),
      [
        'created_at',
        'updated_at',
        'archived_at',
        'id',
        'type',
        'period_unit_count',
        'unit',
        'amount',
        'period_unit',
        'weekdays',
        'mem_id',
      ],
    );
    // 毎日の1日回数は曜日が空なので null
    expect(
      info
          .singleWhere((row) => row.read<String>('name') == 'weekdays')
          .read<int>('notnull'),
      0,
    );
    await db.close();
  });

  test(
    'onUpgrade from 5 to 6 copies period targets into rates and drops targets',
    () async {
      final db = await _openBeforeRates();
      final createdAt = DateTime(2024, 6, 3, 12);
      final updatedAt = DateTime(2024, 6, 4, 8);
      final archivedAt = DateTime(2024, 6, 5, 9);

      final day = await _insertMem(db, 'day', createdAt);
      await _insertTarget(
        db,
        memId: day,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 3,
        period: Period.aDay,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      final week = await _insertMem(db, 'week', createdAt);
      await _insertTarget(
        db,
        memId: week,
        type: TargetType.lessThan,
        unit: TargetUnit.time,
        // 秒。1 日 30 分。時間の m は秒のまま移す
        value: Duration(minutes: 30).inSeconds,
        period: Period.aWeek,
        createdAt: createdAt,
      );
      final month = await _insertMem(db, 'month', createdAt);
      await _insertTarget(
        db,
        memId: month,
        type: TargetType.moreThan,
        unit: TargetUnit.count,
        value: 4,
        period: Period.aMonth,
        createdAt: createdAt,
      );
      final year = await _insertMem(db, 'year', createdAt);
      await _insertTarget(
        db,
        memId: year,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.aYear,
        createdAt: createdAt,
      );
      final threeMonths = await _insertMem(db, 'three months', createdAt);
      await _insertTarget(
        db,
        memId: threeMonths,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.threeMonth,
        createdAt: createdAt,
      );
      final lifetime = await _insertMem(db, 'lifetime', createdAt);
      await _insertTarget(
        db,
        memId: lifetime,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 5,
        period: Period.all,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );

      await _upgrade(db);

      // アプリの schema は 10 まで進んでいる。この onUpgrade は 5→6 だけを呼ぶ
      expect(db.schemaVersion, schemaVersionWithWeekdaySchedule);
      final rows = await db.select(db.rates).get();
      expect(rows, hasLength(6));
      _expectRate(
        rows,
        memId: day,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 3,
        n: 1,
        periodUnit: PeriodUnit.day,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      _expectRate(
        rows,
        memId: week,
        type: TargetType.lessThan,
        unit: TargetUnit.time,
        value: Duration(minutes: 30).inSeconds,
        n: 1,
        periodUnit: PeriodUnit.week,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: month,
        type: TargetType.moreThan,
        unit: TargetUnit.count,
        value: 4,
        n: 1,
        periodUnit: PeriodUnit.month,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: year,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        n: 1,
        periodUnit: PeriodUnit.year,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: threeMonths,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        n: Period.threeMonth.months,
        periodUnit: PeriodUnit.month,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: lifetime,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 5,
        n: null,
        periodUnit: null,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      expect(await _tableNames(db, 'targets'), isEmpty);
      await db.close();
    },
  );

  test(
    'onUpgrade from 5 to 6 copies seconds after last act as a count rate',
    () async {
      final db = await _openBeforeRates();
      final createdAt = DateTime(2024, 7, 1, 9);
      // 秒。3600 で割り切れるので時になる
      final twoHours = Duration(hours: 2);
      // 秒。3600 で割り切れない 60 の倍数なので分になる
      final ninetyMinutes = Duration(minutes: 90);
      // 秒。1 分未満なので間隔の Rate にしない
      const underOneMinuteSeconds = 30;

      final hourly = await _insertMem(db, 'hourly', createdAt);
      await _insertTarget(
        db,
        memId: hourly,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 2,
        period: Period.aDay,
        secondsAfterLastAct: twoHours.inSeconds,
        createdAt: createdAt,
      );
      final byMinute = await _insertMem(db, 'by minute', createdAt);
      await _insertTarget(
        db,
        memId: byMinute,
        type: TargetType.moreThan,
        unit: TargetUnit.count,
        value: 3,
        period: Period.aDay,
        secondsAfterLastAct: ninetyMinutes.inSeconds,
        createdAt: createdAt,
      );
      final zero = await _insertMem(db, 'zero', createdAt);
      await _insertTarget(
        db,
        memId: zero,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.aWeek,
        secondsAfterLastAct: 0,
        createdAt: createdAt,
      );
      final underOneMinute = await _insertMem(db, 'under one minute', createdAt);
      await _insertTarget(
        db,
        memId: underOneMinute,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.aDay,
        secondsAfterLastAct: underOneMinuteSeconds,
        createdAt: createdAt,
      );
      final none = await _insertMem(db, 'none', createdAt);
      await _insertTarget(
        db,
        memId: none,
        type: TargetType.lessThan,
        unit: TargetUnit.time,
        value: Duration(minutes: 1).inSeconds,
        period: Period.aMonth,
        createdAt: createdAt,
      );

      await _upgrade(db);

      final rows = await db.select(db.rates).get();
      expect(rows, hasLength(7));
      _expectRate(
        rows,
        memId: hourly,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 2,
        n: 1,
        periodUnit: PeriodUnit.day,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: hourly,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        n: twoHours.inHours,
        periodUnit: PeriodUnit.hour,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: byMinute,
        type: TargetType.moreThan,
        unit: TargetUnit.count,
        value: 3,
        n: 1,
        periodUnit: PeriodUnit.day,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: byMinute,
        type: TargetType.moreThan,
        unit: TargetUnit.count,
        value: 1,
        n: ninetyMinutes.inMinutes,
        periodUnit: PeriodUnit.minute,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: zero,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        n: 1,
        periodUnit: PeriodUnit.week,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: underOneMinute,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        n: 1,
        periodUnit: PeriodUnit.day,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: none,
        type: TargetType.lessThan,
        unit: TargetUnit.time,
        value: Duration(minutes: 1).inSeconds,
        n: 1,
        periodUnit: PeriodUnit.month,
        createdAt: createdAt,
      );
      await db.close();
    },
  );

  test(
    'onUpgrade from 5 to 6 copies repeatByNDay into rates without duplicating',
    () async {
      final db = await _openBeforeRates();
      final createdAt = DateTime(2024, 8, 2, 7);
      final updatedAt = DateTime(2024, 8, 3, 8);
      final archivedAt = DateTime(2024, 8, 4, 9);
      // 日。2 日に 1 回と、1 日 1 回は別の Rate
      const everyTwoDays = 2;

      final dailyAndEveryTwoDays = await _insertMem(db, 'both', createdAt);
      await _insertTarget(
        db,
        memId: dailyAndEveryTwoDays,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.aDay,
        createdAt: createdAt,
      );
      await _insertNotification(
        db,
        memId: dailyAndEveryTwoDays,
        type: MemNotificationType.repeatByNDay,
        time: everyTwoDays,
        message: 'every two days',
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );

      final alreadyThere = await _insertMem(db, 'same', createdAt);
      await _insertTarget(
        db,
        memId: alreadyThere,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.aDay,
        createdAt: createdAt,
      );
      await _insertNotification(
        db,
        memId: alreadyThere,
        type: MemNotificationType.repeatByNDay,
        time: 1,
        message: 'every day',
        createdAt: createdAt,
      );

      final onlyNotification = await _insertMem(db, 'only n day', createdAt);
      await _insertNotification(
        db,
        memId: onlyNotification,
        type: MemNotificationType.repeatByNDay,
        time: everyTwoDays,
        message: 'only notification',
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

      final disabled = await _insertMem(db, 'disabled', createdAt);
      final disabledId = await _insertNotification(
        db,
        memId: disabled,
        type: MemNotificationType.repeatByNDay,
        time: 0,
        message: 'empty',
        createdAt: createdAt,
      );

      final kept = await _insertMem(db, 'kept', createdAt);
      final repeatId = await _insertNotification(
        db,
        memId: kept,
        type: MemNotificationType.repeat,
        time: Duration(hours: 8).inSeconds,
        message: 'at eight',
        createdAt: createdAt,
      );
      final weekdayId = await _insertNotification(
        db,
        memId: kept,
        type: MemNotificationType.repeatByDayOfWeek,
        time: DateTime.monday,
        message: 'monday',
        createdAt: createdAt,
      );
      final afterStartId = await _insertNotification(
        db,
        memId: kept,
        type: MemNotificationType.afterActStarted,
        time: Duration(minutes: 15).inSeconds,
        message: 'finish?',
        createdAt: createdAt,
      );

      await _upgrade(db);

      final rows = await db.select(db.rates).get();
      expect(rows.where((row) => row.memId == disabled), isEmpty);
      expect(rows.where((row) => row.memId == kept), isEmpty);
      expect(
        rows.where((row) => row.memId == dailyAndEveryTwoDays),
        hasLength(2),
      );
      expect(rows.where((row) => row.memId == alreadyThere), hasLength(1));
      expect(rows.where((row) => row.memId == onlyNotification), hasLength(1));
      _expectRate(
        rows,
        memId: dailyAndEveryTwoDays,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        n: 1,
        periodUnit: PeriodUnit.day,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: dailyAndEveryTwoDays,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        n: everyTwoDays,
        periodUnit: PeriodUnit.day,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      _expectRate(
        rows,
        memId: alreadyThere,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        n: 1,
        periodUnit: PeriodUnit.day,
        createdAt: createdAt,
      );
      _expectRate(
        rows,
        memId: onlyNotification,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        n: everyTwoDays,
        periodUnit: PeriodUnit.day,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

      final notifications = await db.select(db.memRepeatedNotifications).get();
      expect(
        notifications.map((row) => row.id),
        unorderedEquals([disabledId, repeatId, weekdayId, afterStartId]),
      );
      await db.close();
    },
  );

  test(
    'onDowngrade from 6 to 5 restores targets and repeatByNDay',
    () async {
      final db = await _openBeforeRates();
      final createdAt = DateTime(2024, 9, 1, 8);
      final updatedAt = DateTime(2024, 9, 2, 9);
      final archivedAt = DateTime(2024, 9, 3, 10);
      // 秒。3600 で割り切れるので、戻すと時から秒になる
      final twoHours = Duration(hours: 2);
      // 秒。60 の倍数で 3600 では割り切れないので、戻すと分から秒になる
      final ninetyMinutes = Duration(minutes: 90);
      // 日。1 日 1 回の目標とは別の Rate なので、通知として戻る
      const everyTwoDays = 2;

      final day = await _insertMem(db, 'day', createdAt);
      await _insertTarget(
        db,
        memId: day,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 3,
        period: Period.aDay,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      final week = await _insertMem(db, 'week', createdAt);
      await _insertTarget(
        db,
        memId: week,
        type: TargetType.lessThan,
        unit: TargetUnit.time,
        value: Duration(minutes: 30).inSeconds,
        period: Period.aWeek,
        createdAt: createdAt,
      );
      final month = await _insertMem(db, 'month', createdAt);
      await _insertTarget(
        db,
        memId: month,
        type: TargetType.moreThan,
        unit: TargetUnit.count,
        value: 4,
        period: Period.aMonth,
        createdAt: createdAt,
      );
      final year = await _insertMem(db, 'year', createdAt);
      await _insertTarget(
        db,
        memId: year,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.aYear,
        createdAt: createdAt,
      );
      final threeMonths = await _insertMem(db, 'three months', createdAt);
      await _insertTarget(
        db,
        memId: threeMonths,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.threeMonth,
        createdAt: createdAt,
      );
      final lifetime = await _insertMem(db, 'lifetime', createdAt);
      await _insertTarget(
        db,
        memId: lifetime,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 5,
        period: Period.all,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      final hourly = await _insertMem(db, 'hourly', createdAt);
      await _insertTarget(
        db,
        memId: hourly,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 2,
        period: Period.aDay,
        secondsAfterLastAct: twoHours.inSeconds,
        createdAt: createdAt,
      );
      final byMinute = await _insertMem(db, 'by minute', createdAt);
      await _insertTarget(
        db,
        memId: byMinute,
        type: TargetType.moreThan,
        unit: TargetUnit.count,
        value: 3,
        period: Period.aDay,
        secondsAfterLastAct: ninetyMinutes.inSeconds,
        createdAt: createdAt,
      );
      final dailyAndEveryTwoDays = await _insertMem(db, 'both', createdAt);
      await _insertTarget(
        db,
        memId: dailyAndEveryTwoDays,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.aDay,
        createdAt: createdAt,
      );
      await _insertNotification(
        db,
        memId: dailyAndEveryTwoDays,
        type: MemNotificationType.repeatByNDay,
        time: everyTwoDays,
        message: 'every two days',
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      final onlyEveryTwoDays = await _insertMem(db, 'only two days', createdAt);
      await _insertNotification(
        db,
        memId: onlyEveryTwoDays,
        type: MemNotificationType.repeatByNDay,
        time: everyTwoDays,
        message: 'only notification',
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
      // time が 1 の N日ごとは、1 日 1 回の目標と同じ Rate になる
      final everyDay = await _insertMem(db, 'every day', createdAt);
      await _insertNotification(
        db,
        memId: everyDay,
        type: MemNotificationType.repeatByNDay,
        time: 1,
        message: 'daily',
        createdAt: createdAt,
      );
      final disabled = await _insertMem(db, 'disabled', createdAt);
      final disabledId = await _insertNotification(
        db,
        memId: disabled,
        type: MemNotificationType.repeatByNDay,
        time: 0,
        message: 'empty',
        createdAt: createdAt,
      );
      final kept = await _insertMem(db, 'kept', createdAt);
      final repeatId = await _insertNotification(
        db,
        memId: kept,
        type: MemNotificationType.repeat,
        time: Duration(hours: 8).inSeconds,
        message: 'at eight',
        createdAt: createdAt,
      );

      await _upgrade(db);
      await _downgrade(db);

      final targets = await db.select(db.targets).get();
      _expectTarget(
        targets,
        memId: day,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 3,
        period: Period.aDay,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      _expectTarget(
        targets,
        memId: week,
        type: TargetType.lessThan,
        unit: TargetUnit.time,
        value: Duration(minutes: 30).inSeconds,
        period: Period.aWeek,
        createdAt: createdAt,
      );
      _expectTarget(
        targets,
        memId: month,
        type: TargetType.moreThan,
        unit: TargetUnit.count,
        value: 4,
        period: Period.aMonth,
        createdAt: createdAt,
      );
      _expectTarget(
        targets,
        memId: year,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.aYear,
        createdAt: createdAt,
      );
      _expectTarget(
        targets,
        memId: threeMonths,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.threeMonth,
        createdAt: createdAt,
      );
      _expectTarget(
        targets,
        memId: lifetime,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 5,
        period: Period.all,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      _expectTarget(
        targets,
        memId: hourly,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 2,
        period: Period.aDay,
        secondsAfterLastAct: twoHours.inSeconds,
        createdAt: createdAt,
      );
      _expectTarget(
        targets,
        memId: byMinute,
        type: TargetType.moreThan,
        unit: TargetUnit.count,
        value: 3,
        period: Period.aDay,
        secondsAfterLastAct: ninetyMinutes.inSeconds,
        createdAt: createdAt,
      );
      _expectTarget(
        targets,
        memId: dailyAndEveryTwoDays,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.aDay,
        createdAt: createdAt,
      );
      expect(
        targets.where((row) => row.memId == onlyEveryTwoDays),
        isEmpty,
      );
      _expectTarget(
        targets,
        memId: everyDay,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: 1,
        period: Period.aDay,
        createdAt: createdAt,
      );
      expect(targets.where((row) => row.memId == disabled), isEmpty);
      expect(targets.where((row) => row.memId == kept), isEmpty);
      expect(targets.where((row) => row.memId == hourly), hasLength(1));

      final notifications = await db.select(db.memRepeatedNotifications).get();
      _expectRepeatByNDay(
        notifications,
        memId: dailyAndEveryTwoDays,
        time: everyTwoDays,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      _expectRepeatByNDay(
        notifications,
        memId: onlyEveryTwoDays,
        time: everyTwoDays,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
      expect(
        notifications.where(
          (row) =>
              row.memId == everyDay &&
              row.type == MemNotificationType.repeatByNDay.name,
        ),
        isEmpty,
      );
      expect(
        notifications.where((row) => row.memId == day),
        isEmpty,
      );
      expect(
        notifications.map((row) => row.id).toSet(),
        containsAll([disabledId, repeatId]),
      );
      final disabledRow =
          notifications.singleWhere((row) => row.id == disabledId);
      expect(disabledRow.timeOfDaySeconds, 0);
      expect(disabledRow.message, 'empty');

      expect(await _tableNames(db, 'rates'), isEmpty);
      expect(await _tableNames(db, 'targets'), ['targets']);
      await db.close();
    },
  );

  test(
    'onDowngrade from 6 to 5 restores all-period rate saved with periodUnit all',
    () async {
      final db = AppDatabase.memory();
      await Migrator(db).createAll();
      await db.customStatement('DROP TABLE targets');
      final createdAt = DateTime(2024, 9, 1, 8);
      final updatedAt = DateTime(2024, 9, 2, 9);
      final archivedAt = DateTime(2024, 9, 3, 10);
      // 回。1 以外の自然数にして、既定値の 1 と区別する
      const totalCount = 5;

      final memId = await _insertMem(db, 'lifetime', createdAt);
      await db.into(db.rates).insert(
            RatesCompanion.insert(
              memId: memId,
              type: TargetType.equalTo.name,
              unit: TargetUnit.count.name,
              amount: totalCount,
              periodUnitCount: const Value(totalCount),
              periodUnit: Value(PeriodUnit.all.name),
              createdAt: createdAt,
              updatedAt: Value(updatedAt),
              archivedAt: Value(archivedAt),
            ),
          );

      await _downgrade(db);

      expect(await _tableNames(db, 'rates'), isEmpty);
      _expectTarget(
        await db.select(db.targets).get(),
        memId: memId,
        type: TargetType.equalTo,
        unit: TargetUnit.count,
        value: totalCount,
        period: Period.all,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      await db.close();
    },
  );

  test('onCreate creates rates and drops targets', () async {
    final db = AppDatabase.memory();
    expect(await _tableNames(db, 'rates'), ['rates']);
    expect(await _tableNames(db, 'targets'), isEmpty);
    await db.close();
  });
}

Future<AppDatabase> _openBeforeRates() async {
  final db = AppDatabase.memory();
  await Migrator(db).createAll();
  await db.customStatement('DROP TABLE rates');
  return db;
}

Future<void> _upgrade(AppDatabase db) =>
    db.migration.onUpgrade(Migrator(db), _schemaBeforeRates, _schemaWithRates);

Future<void> _downgrade(AppDatabase db) =>
    db.migration.onUpgrade(Migrator(db), _schemaWithRates, _schemaBeforeRates);

Future<int> _insertMem(AppDatabase db, String name, DateTime createdAt) async {
  final mem = await db.into(db.mems).insertReturning(
        MemsCompanion.insert(name: name, createdAt: createdAt),
      );
  return mem.id;
}

Future<void> _insertTarget(
  AppDatabase db, {
  required int memId,
  required TargetType type,
  required TargetUnit unit,
  required int value,
  required Period period,
  int? secondsAfterLastAct,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) =>
    db.into(db.targets).insert(
          TargetsCompanion.insert(
            type: type.name,
            unit: unit.name,
            value: value,
            period: period.name,
            memId: memId,
            createdAt: createdAt,
            updatedAt: Value(updatedAt),
            archivedAt: Value(archivedAt),
            secondsAfterLastAct: Value(secondsAfterLastAct),
          ),
        );

Future<int> _insertNotification(
  AppDatabase db, {
  required int memId,
  required MemNotificationType type,
  required int time,
  required String message,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) async {
  final row = await db.into(db.memRepeatedNotifications).insertReturning(
        MemRepeatedNotificationsCompanion.insert(
          memId: memId,
          type: type.name,
          timeOfDaySeconds: time,
          message: message,
          createdAt: createdAt,
          updatedAt: Value(updatedAt),
          archivedAt: Value(archivedAt),
        ),
      );
  return row.id;
}

void _expectTarget(
  List<Target> rows, {
  required int memId,
  required TargetType type,
  required TargetUnit unit,
  required int value,
  required Period period,
  int? secondsAfterLastAct,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) {
  final row = rows.singleWhere(
    (row) =>
        row.memId == memId &&
        row.type == type.name &&
        row.unit == unit.name &&
        row.value == value &&
        row.period == period.name,
  );
  expect(row.secondsAfterLastAct, secondsAfterLastAct);
  expect(row.createdAt, createdAt);
  expect(row.updatedAt, updatedAt);
  expect(row.archivedAt, archivedAt);
}

void _expectRepeatByNDay(
  List<MemRepeatedNotification> rows, {
  required int memId,
  required int time,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) {
  final row = rows.singleWhere(
    (row) =>
        row.memId == memId &&
        row.type == MemNotificationType.repeatByNDay.name &&
        row.timeOfDaySeconds == time,
  );
  // rates は通知文を持たない。未指定の repeatByNDay と同じ文に戻す
  expect(
    row.message,
    MemNotification.by(memId, MemNotificationType.repeatByNDay, time, null)
        .message,
  );
  expect(row.createdAt, createdAt);
  expect(row.updatedAt, updatedAt);
  expect(row.archivedAt, archivedAt);
}

void _expectRate(
  List<Rate> rows, {
  required int memId,
  required TargetType type,
  required TargetUnit unit,
  required int value,
  required int? n,
  required PeriodUnit? periodUnit,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) {
  final row = rows.singleWhere(
    (row) =>
        row.memId == memId &&
        row.type == type.name &&
        row.unit == unit.name &&
        row.amount == value &&
        row.periodUnitCount == n &&
        row.periodUnit == periodUnit?.name,
  );
  expect(row.createdAt, createdAt);
  expect(row.updatedAt, updatedAt);
  expect(row.archivedAt, archivedAt);
}

Future<List<String>> _tableNames(AppDatabase db, String name) async {
  final rows = await db.customSelect(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
    variables: [Variable.withString(name)],
  ).get();
  return rows.map((row) => row.read<String>('name')).toList();
}
