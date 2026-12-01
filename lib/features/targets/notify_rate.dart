import 'dart:math' as math;

import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';

// 1日に2回以上の回数だけ、前回の終了からの間隔を使う
const minimumDailyCountForInterval = 2;

class NotifyRate {
  final int? everyNDays;
  final int? dailyCount;
  final int? intervalSeconds;

  NotifyRate._({
    required this.everyNDays,
    required this.dailyCount,
    required this.intervalSeconds,
  });

  bool get stepsByDays =>
      everyNDays != null && everyNDays! > minimumNaturalAmount;

  // 0日だと skip の日を越えられず、同じ日を足し続ける
  int daySpan(Iterable<int> notificationDays) {
    final candidates = [
      if (everyNDays != null) everyNDays!,
      for (final days in notificationDays)
        if (days >= minimumNaturalAmount) days,
    ];
    if (candidates.isEmpty) return minimumNaturalAmount;
    return candidates.reduce(math.max);
  }

  static NotifyRate of(Iterable<Rate> rates) {
    int? everyNDays;
    int? dailyCount;
    final intervalSeconds = <int>[];
    for (final rate in rates) {
      if (rate.unit != TargetUnit.count) continue;
      if (_isOneCountPerSomeDays(rate) &&
          (everyNDays == null || rate.periodUnitCount > everyNDays)) {
        everyNDays = rate.periodUnitCount;
      }
      if (_isDailyCount(rate)) {
        final amount = rate.amount!;
        if (dailyCount == null || amount > dailyCount) dailyCount = amount;
      }
      final seconds = _intervalSeconds(rate);
      if (seconds != null) intervalSeconds.add(seconds);
    }
    return NotifyRate._(
      everyNDays: everyNDays,
      dailyCount: dailyCount,
      // 1日2回以上があるときだけ間隔にする。時と分が両方あるときは次に来る短い方
      intervalSeconds: dailyCount == null || intervalSeconds.isEmpty
          ? null
          : intervalSeconds.reduce(math.min),
    );
  }

  static bool _isOneCountPerSomeDays(Rate rate) =>
      rate.periodUnit == PeriodUnit.day && rate.amount == minimumNaturalAmount;

  static bool _isDailyCount(Rate rate) =>
      rate.periodUnit == PeriodUnit.day &&
      rate.periodUnitCount == minimumNaturalAmount &&
      (rate.amount ?? 0) >= minimumDailyCountForInterval;

  static int? _intervalSeconds(Rate rate) {
    if (rate.amount != minimumNaturalAmount) return null;
    if (rate.periodUnit == PeriodUnit.hour) {
      return rate.periodUnitCount *
          Duration.secondsPerMinute *
          Duration.minutesPerHour;
    }
    if (rate.periodUnit == PeriodUnit.minute) {
      return rate.periodUnitCount * Duration.secondsPerMinute;
    }
    return null;
  }
}
