part of 'mem_repository.dart';

mixin MemRepositoryRates on DriftRepository {
  Future<void> replaceRates(
    int memId, {
    required Iterable<Rate> rates,
  }) =>
      v(
        () => driftDb.transaction(() async {
          await (driftDb.delete(driftDb.rates)
                ..where((row) => row.memId.equals(memId)))
              .go();
          for (final rate in rates) {
            final amount = rate.amount;
            if (rate.periodUnitCount < minimumNaturalAmount) continue;
            if (rate.periodUnit == PeriodUnit.all) {
              if (amount != null) continue;
            } else if (amount == null || amount < minimumNaturalAmount) {
              continue;
            }
            await _insertRate(
              memId: memId,
              type: rate.type.name,
              unit: rate.unit.name,
              amount: amount ?? rate.periodUnitCount,
              periodUnitCount: rate.periodUnitCount,
              periodUnit: rate.periodUnit.name,
              weekdays: _storedWeekdays(rate.weekdays),
            );
          }
        }),
        {
          'memId': memId,
          'rates': rates,
        },
      );

  Future<void> _insertRate({
    required int memId,
    required String type,
    required String unit,
    required int amount,
    required int? periodUnitCount,
    required String? periodUnit,
    required String? weekdays,
  }) =>
      driftDb.into(driftDb.rates).insert(
            drift_schema.RatesCompanion.insert(
              memId: memId,
              type: type,
              unit: unit,
              amount: amount,
              periodUnitCount: drift.Value(periodUnitCount),
              periodUnit: drift.Value(periodUnit),
              weekdays: drift.Value(weekdays),
              createdAt: DateTime.now(),
            ),
          );

  Future<bool> _tableExists(String name) async {
    final rows = await driftDb.customSelect(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [drift.Variable.withString(name)],
    ).get();
    return rows.isNotEmpty;
  }

  Future<Map<int, List<Rate>>> _amountsByMemId(Iterable<int> memIds) async {
    Rate? rateFrom(drift_schema.Rate row) {
      final periodName = row.periodUnit;
      final periodUnit = periodName == null
          ? PeriodUnit.all
          : PeriodUnit.values.byName(periodName);
      final periodUnitCount = row.periodUnitCount ?? row.amount;
      if (periodUnitCount < minimumNaturalAmount) return null;
      // 全期間は amount を持たない。移した行は period_unit_count が空なので、回数は amount にある
      final int? amount = periodUnit == PeriodUnit.all ? null : row.amount;
      if (periodUnit != PeriodUnit.all &&
          (amount == null || amount < minimumNaturalAmount)) {
        return null;
      }
      return Rate(
        type: TargetType.values.byName(row.type),
        periodUnitCount: periodUnitCount,
        unit: TargetUnit.values.byName(row.unit),
        amount: amount,
        periodUnit: periodUnit,
        weekdays: _weekdaysFrom(row.weekdays),
      );
    }

    // 6 から 5 に戻した直後は rates が無い
    if (!await _tableExists(driftDb.rates.actualTableName)) return {};
    final list = memIds.toSet().toList();
    final out = <int, List<Rate>>{};
    for (var i = 0; i < list.length; i += _latestActPerMemChunkSize) {
      final end = math.min(i + _latestActPerMemChunkSize, list.length);
      final chunk = list.sublist(i, end);
      final rows = await (driftDb.select(driftDb.rates)
            ..where((t) => t.memId.isIn(chunk))
            ..orderBy([(t) => drift.OrderingTerm.asc(t.id)]))
          .get();
      for (final row in rows) {
        final rate = rateFrom(row);
        if (rate == null) continue;
        (out[row.memId] ??= <Rate>[]).add(rate);
      }
    }
    return out;
  }

  Future<Map<int, Target>> _targetsByMemId(Iterable<int> memIds) async {
    // schema 6 で targets を削除し、その役割は rates に委譲された
    if (!await _tableExists(driftDb.targets.actualTableName)) return {};
    final list = memIds.toSet().toList();
    final out = <int, Target>{};
    for (var i = 0; i < list.length; i += _latestActPerMemChunkSize) {
      final end = math.min(i + _latestActPerMemChunkSize, list.length);
      final chunk = list.sublist(i, end);
      final rows = await (driftDb.select(driftDb.targets)
            ..where((t) => t.memId.isIn(chunk)))
          .get();
      for (final row in rows) {
        out.putIfAbsent(
          row.memId,
          () => TargetEntity.fromTuple(row).toDomain(),
        );
      }
    }
    return out;
  }
}
