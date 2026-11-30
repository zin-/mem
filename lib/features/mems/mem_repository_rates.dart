part of 'mem_repository.dart';

mixin MemRepositoryRates on DriftRepository {
  Future<void> replaceRates(
    int memId, {
    required List<Rate> rates,
  }) =>
      v(
        () => driftDb.transaction(() async {
          await (driftDb.delete(driftDb.rates)
                ..where((row) => row.memId.equals(memId)))
              .go();
          for (final rate in rates) {
            final amount = rate.m;
            if (rate.n < minimumNaturalAmount) continue;
            if (rate.periodUnit == PeriodUnit.all) {
              if (amount != null) continue;
            } else if (amount == null || amount < minimumNaturalAmount) {
              continue;
            }
            await _insertRate(
              memId: memId,
              type: rate.type.name,
              unit: rate.unit.name,
              value: amount ?? rate.n,
              n: rate.n,
              periodUnit: rate.periodUnit.name,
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
    required int value,
    required int? n,
    required String? periodUnit,
  }) =>
      driftDb.into(driftDb.rates).insert(
            drift_schema.RatesCompanion.insert(
              memId: memId,
              type: type,
              unit: unit,
              value: value,
              n: drift.Value(n),
              periodUnit: drift.Value(periodUnit),
              createdAt: DateTime.now(),
            ),
          );

  Future<Map<int, List<Rate>>> _amountsByMemId(Iterable<int> memIds) async {
    Rate? rateFrom(drift_schema.Rate row) {
      final periodName = row.periodUnit;
      final periodUnit = periodName == null
          ? PeriodUnit.all
          : PeriodUnit.values.byName(periodName);
      final n = row.n ?? row.value;
      if (n < minimumNaturalAmount) return null;
      // 全期間は m を持たない。移した行は n が空なので、回数は value にある
      final int? m = periodUnit == PeriodUnit.all ? null : row.value;
      if (periodUnit != PeriodUnit.all &&
          (m == null || m < minimumNaturalAmount)) {
        return null;
      }
      return Rate(
        type: TargetType.values.byName(row.type),
        n: n,
        unit: TargetUnit.values.byName(row.unit),
        m: m,
        periodUnit: periodUnit,
      );
    }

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
