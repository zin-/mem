import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/rate_view_data.dart';
import 'package:mem/features/targets/target.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'target_states.g.dart';

class RateEditing {
  final List<RateViewData> rows;
  final RateViewData lifetime;
  final int nextRowId;
  final Map<int, int> dailyCounts;
  final TargetType dailyCountType;
  final Set<int> addedWeekdays;

  const RateEditing({
    required this.rows,
    required this.lifetime,
    required this.nextRowId,
    this.dailyCounts = const {},
    this.dailyCountType = TargetType.equalTo,
    this.addedWeekdays = const {},
  });

  factory RateEditing.initial() => RateEditing(
        rows: const [],
        lifetime: RateViewData.blankLifetime(),
        nextRowId: 0,
      );

  factory RateEditing.fromRates(Iterable<Rate> rates) {
    Rate? lifetime;
    final rows = <RateViewData>[];
    final dailyCounts = <int, int>{};
    var dailyCountType = TargetType.equalTo;
    var sawDailyCount = false;
    for (final rate in rates) {
      if (rate.periodUnit == PeriodUnit.all) {
        lifetime ??= rate;
        continue;
      }
      if (rate.isOneDayCount) {
        if (!sawDailyCount) {
          dailyCountType = rate.type;
          sawDailyCount = true;
        }
        final days = rate.weekdays.isEmpty
            ? [
                for (var weekday = DateTime.monday;
                    weekday <= DateTime.sunday;
                    weekday++)
                  weekday,
              ]
            : rate.weekdays;
        for (final weekday in days) {
          dailyCounts.putIfAbsent(weekday, () => rate.measure);
        }
        continue;
      }
      rows.add(RateViewData(rate, id: rows.length));
    }
    return RateEditing(
      rows: rows,
      lifetime: lifetime == null
          ? RateViewData.blankLifetime()
          : RateViewData(lifetime, id: 0),
      nextRowId: rows.length,
      dailyCounts: Map<int, int>.unmodifiable(dailyCounts),
      dailyCountType: dailyCountType,
      addedWeekdays: const {},
    );
  }

  RateEditing copyWith({
    List<RateViewData>? rows,
    RateViewData? lifetime,
    int? nextRowId,
    Map<int, int>? dailyCounts,
    TargetType? dailyCountType,
    Set<int>? addedWeekdays,
  }) =>
      RateEditing(
        rows: rows ?? this.rows,
        lifetime: lifetime ?? this.lifetime,
        nextRowId: nextRowId ?? this.nextRowId,
        dailyCounts: dailyCounts ?? this.dailyCounts,
        dailyCountType: dailyCountType ?? this.dailyCountType,
        addedWeekdays: addedWeekdays ?? this.addedWeekdays,
      );

  RateEditing addedRow() => copyWith(
        rows: [...rows, RateViewData.blankRemaining(nextRowId)],
        nextRowId: nextRowId + 1,
      );

  RateEditing removedRow(int id) => copyWith(
        rows: [
          for (final row in rows)
            if (row.id != id) row,
        ],
      );

  RateEditing replacedRow(RateViewData row) => copyWith(
        rows: [
          for (final existing in rows)
            if (existing.id == row.id) row else existing,
        ],
      );

  RateEditing replacedDailyCount(int weekday, int count) => copyWith(
        dailyCounts: {
          ...dailyCounts,
          weekday: count,
        },
      );

  RateEditing addedWeekday(int weekday) => copyWith(
        addedWeekdays: {...addedWeekdays, weekday},
      );

  RateEditing removedWeekday(int weekday) => copyWith(
        dailyCounts: {
          ...dailyCounts,
          weekday: 0,
        },
        addedWeekdays: {
          for (final day in addedWeekdays)
            if (day != weekday) day,
        },
      );

  bool showsWeekday(int weekday, {required bool hasTime}) =>
      hasTime ||
      dailyCountOn(weekday) >= minimumNaturalAmount ||
      addedWeekdays.contains(weekday);

  int dailyCountOn(int weekday) => dailyCounts[weekday] ?? 0;

  Iterable<Rate> toRates() => [
        ..._dailyCountRates(),
        for (final row in rows)
          if (row.toRate() case final rate?) rate,
        if (lifetime.toRate() case final rate?) rate,
      ];

  Iterable<Rate> _dailyCountRates() {
    final byCount = <int, Set<int>>{};
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++) {
      final count = dailyCountOn(weekday);
      if (count < minimumNaturalAmount) continue;
      byCount.putIfAbsent(count, () => <int>{}).add(weekday);
    }
    if (byCount.isEmpty) return const [];
    if (byCount.length == 1 && byCount.values.single.length == _weekdayCount) {
      return [
        Rate(
          type: dailyCountType,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: byCount.keys.single,
          periodUnit: PeriodUnit.day,
        ),
      ];
    }
    return [
      for (final entry in byCount.entries)
        Rate(
          type: dailyCountType,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: entry.key,
          periodUnit: PeriodUnit.day,
          weekdays: entry.value,
        ),
    ];
  }
}

// 曜日。月曜から日曜まで
const _weekdayCount = 7;

// 通知画面を閉じても、詳細の保存まで編集を残す
@Riverpod(keepAlive: true)
class TargetState extends _$TargetState {
  @override
  Future<RateEditing> build(int? memId) async {
    if (memId == null) return RateEditing.initial();
    final mem = await MemRepository().shipById(memId);
    return RateEditing.fromRates(mem.rates);
  }

  void replacedRow(RateViewData row) {
    state = AsyncData(state.requireValue.replacedRow(row));
  }

  void addedRow() {
    state = AsyncData(state.requireValue.addedRow());
  }

  void removedRow(int id) {
    state = AsyncData(state.requireValue.removedRow(id));
  }

  void replacedLifetime(RateViewData lifetime) {
    state = AsyncData(state.requireValue.copyWith(lifetime: lifetime));
  }

  void replacedDailyCount(int weekday, int count) {
    state = AsyncData(state.requireValue.replacedDailyCount(weekday, count));
  }

  void addedWeekday(int weekday) {
    state = AsyncData(state.requireValue.addedWeekday(weekday));
  }

  void removedWeekday(int weekday) {
    state = AsyncData(state.requireValue.removedWeekday(weekday));
  }
}
