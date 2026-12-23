import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/repository/entity.dart';

/// 詳細で編集する 1 行。中身は [Rate]。
///
/// M が 0 の行は Rate にできない。比較や N は [value] に残し、表示する M だけ [amount] に置く。
class RateViewData with EntityV1<Rate> {
  final int id;

  final int amount;

  RateViewData(
    Rate value, {
    required this.id,
    int? amount,
  }) : amount = amount ?? _amountOf(value) {
    assert(
      this.amount < minimumNaturalAmount || this.amount == _amountOf(value),
      'amount must match the rate unless it is 0',
    );
    this.value = value;
  }

  factory RateViewData.blank(int id) => RateViewData(
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: minimumNaturalAmount,
          periodUnit: PeriodUnit.day,
        ),
        id: id,
        amount: 0,
      );

  // 1日の回数は曜日行で編集する。残りの Rate の空行は週から始める
  factory RateViewData.blankRemaining(int id) => RateViewData(
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: minimumNaturalAmount,
          periodUnit: PeriodUnit.week,
        ),
        id: id,
        amount: 0,
      );

  factory RateViewData.blankLifetime() => RateViewData(
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: null,
          periodUnit: PeriodUnit.all,
        ),
        id: 0,
        amount: 0,
      );

  static int _amountOf(Rate rate) => rate.measure;

  Rate? toRate() => amount < minimumNaturalAmount ? null : value;

  RateViewData withType(TargetType type) => updatedWith(
        (rate) => Rate(
          type: type,
          periodUnitCount: rate.periodUnitCount,
          unit: rate.unit,
          amount: rate.amount,
          periodUnit: rate.periodUnit,
          weekdays: rate.weekdays,
        ),
      );

  RateViewData withUnit(TargetUnit unit) => updatedWith(
        (rate) => Rate(
          type: rate.type,
          periodUnitCount: rate.periodUnitCount,
          unit: unit,
          amount: rate.amount,
          periodUnit: rate.periodUnit,
          weekdays: rate.weekdays,
        ),
      );

  RateViewData withPeriodUnitCount(int periodUnitCount) => updatedWith(
        (rate) => Rate(
          type: rate.type,
          periodUnitCount: periodUnitCount,
          unit: rate.unit,
          amount: rate.amount,
          periodUnit: rate.periodUnit,
          weekdays: rate.weekdays,
        ),
      );

  RateViewData withPeriodUnit(PeriodUnit periodUnit) => updatedWith(
        (rate) => Rate(
          type: rate.type,
          periodUnitCount: rate.periodUnitCount,
          unit: rate.unit,
          amount: rate.amount,
          periodUnit: periodUnit,
          weekdays: rate.weekdays,
        ),
      );

  RateViewData withAmount(int amount) {
    if (amount < minimumNaturalAmount) {
      return RateViewData(value, id: id, amount: amount);
    }
    if (value.periodUnit == PeriodUnit.all) {
      return RateViewData(
        Rate(
          type: value.type,
          periodUnitCount: amount,
          unit: value.unit,
          amount: null,
          periodUnit: PeriodUnit.all,
          weekdays: value.weekdays,
        ),
        id: id,
      );
    }
    return RateViewData(
      Rate(
        type: value.type,
        periodUnitCount: value.periodUnitCount,
        unit: value.unit,
        amount: amount,
        periodUnit: value.periodUnit,
        weekdays: value.weekdays,
      ),
      id: id,
    );
  }

  @override
  Map<String, Object?> get toMap => {
        'id': id,
        'type': value.type.name,
        'unit': value.unit.name,
        'periodUnitCount': value.periodUnitCount,
        'amount': amount,
        'periodUnit': value.periodUnit.name,
      };

  @override
  RateViewData updatedWith(Rate Function(Rate v) update) => RateViewData(
        update(value),
        id: id,
        amount: amount,
      );
}
