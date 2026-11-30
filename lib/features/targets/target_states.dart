import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/rate_view_data.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'target_states.g.dart';

class RateEditing {
  final List<RateViewData> rows;
  final RateViewData lifetime;
  final int nextRowId;

  const RateEditing({
    required this.rows,
    required this.lifetime,
    required this.nextRowId,
  });

  factory RateEditing.initial() => RateEditing(
        rows: [RateViewData.blank(0)],
        lifetime: RateViewData.blankLifetime(),
        nextRowId: 1,
      );

  factory RateEditing.fromRates(Iterable<Rate> rates) {
    Rate? lifetime;
    final rows = <RateViewData>[];
    for (final rate in rates) {
      if (rate.periodUnit == PeriodUnit.all) {
        lifetime ??= rate;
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
    );
  }

  RateEditing copyWith({
    List<RateViewData>? rows,
    RateViewData? lifetime,
    int? nextRowId,
  }) =>
      RateEditing(
        rows: rows ?? this.rows,
        lifetime: lifetime ?? this.lifetime,
        nextRowId: nextRowId ?? this.nextRowId,
      );

  RateEditing addedRow() => RateEditing(
        rows: [...rows, RateViewData.blank(nextRowId)],
        lifetime: lifetime,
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

  Iterable<Rate> toRates() => [
        for (final row in rows)
          if (row.toRate() case final rate?) rate,
        if (lifetime.toRate() case final rate?) rate,
      ];
}

@riverpod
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
}
