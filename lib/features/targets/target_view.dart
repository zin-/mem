import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/rate_view_data.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_states.dart';
import 'package:mem/framework/date_and_time/time_text_form_field.dart';
import 'package:mem/framework/view/integer_text_form_field.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/values/dimens.dart';

Key keyRateRow(int id) => Key('rate-row-$id');

Key keyRateAmount(int id) => Key('rate-amount-$id');

Key keyRatePeriodUnitCount(int id) => Key('rate-n-$id');

Key keyDeleteRate(int id) => Key('rate-delete-$id');

const keyAddRate = Key('rate-add');

const keyLifetimeRow = Key('lifetime-row');

const keyLifetimeAmount = Key('lifetime-amount');

// 回。回数の入力上限
const _maxCountAmount = 999999;

// 秒。99時間。それより長い時間は入れない
const _maxTimeAmount = 99 * Duration.secondsPerHour;

class TargetText extends ConsumerWidget {
  final int? _memId;

  const TargetText(this._memId, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editing = ref.watch(targetStateProvider(_memId));
    final notifier = ref.read(targetStateProvider(_memId).notifier);
    final l10n = buildL10n(context);

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.check_circle),
      title: switch (editing) {
        AsyncData(:final value) => _RateEditor(
            value,
            l10n,
            onRow: notifier.replacedRow,
            onAdd: notifier.addedRow,
            onRemove: notifier.removedRow,
            onLifetime: notifier.replacedLifetime,
          ),
        AsyncError() => const Text('Oops, something unexpected happened'),
        _ => const CircularProgressIndicator(),
      },
    );
  }
}

class _RateEditor extends StatelessWidget {
  final RateEditing _editing;
  final AppLocalizations _l10n;
  final void Function(RateViewData row) _onRow;
  final void Function() _onAdd;
  final void Function(int id) _onRemove;
  final void Function(RateViewData lifetime) _onLifetime;

  const _RateEditor(
    this._editing,
    this._l10n, {
    required void Function(RateViewData row) onRow,
    required void Function() onAdd,
    required void Function(int id) onRemove,
    required void Function(RateViewData lifetime) onLifetime,
  })  : _onRow = onRow,
        _onAdd = onAdd,
        _onRemove = onRemove,
        _onLifetime = onLifetime;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final row in _editing.rows)
            _RateRow(
              row,
              _l10n,
              onRow: _onRow,
              onRemove: _onRemove,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              key: keyAddRate,
              onPressed: _onAdd,
              icon: const Icon(Icons.add),
            ),
          ),
          _LifetimeRow(
            _editing.lifetime,
            _l10n,
            onLifetime: _onLifetime,
          ),
        ],
      );
}

class _RateRow extends StatelessWidget {
  final RateViewData _row;
  final AppLocalizations _l10n;
  final void Function(RateViewData row) _onRow;
  final void Function(int id) _onRemove;

  const _RateRow(
    this._row,
    this._l10n, {
    required void Function(RateViewData row) onRow,
    required void Function(int id) onRemove,
  })  : _onRow = onRow,
        _onRemove = onRemove;

  @override
  Widget build(BuildContext context) => Column(
        key: keyRateRow(_row.id),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: _typeMenu(_row.value.type, (type) {
                _onRow(_row.withType(type));
              })),
              Expanded(
                  child: _unitMenu(_row.value.unit, (unit) {
                _onRow(_row.withUnit(unit));
              })),
              IconButton(
                key: keyDeleteRate(_row.id),
                onPressed: () => _onRemove(_row.id),
                icon: const Icon(Icons.delete),
              ),
            ],
          ),
          SizedBox(height: defaultComponentPadding),
          Row(
            children: [
              Expanded(
                child: _AmountField(
                  _row.amount,
                  _row.value.unit,
                  _l10n,
                  fieldKey: keyRateAmount(_row.id),
                  onChanged: (amount) => _onRow(_row.withAmount(amount)),
                ),
              ),
              const Text('/'),
              Expanded(
                child: IntegerTextFormField(
                  _row.value.periodUnitCount,
                  key: keyRatePeriodUnitCount(_row.id),
                  minValue: minimumNaturalAmount,
                  maxValue: _maxCountAmount,
                  emptyErrorMessage: _l10n.requiredError,
                  nonNumericErrorMessage: _l10n.targetInputNumberError,
                  belowMinErrorMessage: _l10n.targetInputNegativeError,
                  aboveMaxErrorMessage: _l10n.targetInputMaxCountError,
                  onChanged: (value) {
                    if (value == null) return;
                    _onRow(_row.withPeriodUnitCount(value));
                  },
                ),
              ),
              Expanded(
                child: DropdownButton<PeriodUnit>(
                  isExpanded: true,
                  value: _row.value.periodUnit,
                  items: [
                    for (final unit in PeriodUnit.values)
                      if (unit != PeriodUnit.all)
                        DropdownMenuItem(
                          value: unit,
                          child: Text(unit.name),
                        ),
                  ],
                  onChanged: (unit) {
                    if (unit == null) return;
                    _onRow(_row.withPeriodUnit(unit));
                  },
                ),
              ),
            ],
          ),
        ],
      );
}

class _LifetimeRow extends StatelessWidget {
  final RateViewData _lifetime;
  final AppLocalizations _l10n;
  final void Function(RateViewData lifetime) _onLifetime;

  const _LifetimeRow(
    this._lifetime,
    this._l10n, {
    required void Function(RateViewData lifetime) onLifetime,
  }) : _onLifetime = onLifetime;

  @override
  Widget build(BuildContext context) => Column(
        key: keyLifetimeRow,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: _typeMenu(_lifetime.value.type, (type) {
                _onLifetime(_lifetime.withType(type));
              })),
              Expanded(
                  child: _unitMenu(_lifetime.value.unit, (unit) {
                _onLifetime(_lifetime.withUnit(unit));
              })),
            ],
          ),
          SizedBox(height: defaultComponentPadding),
          _AmountField(
            _lifetime.amount,
            _lifetime.value.unit,
            _l10n,
            fieldKey: keyLifetimeAmount,
            onChanged: (amount) => _onLifetime(_lifetime.withAmount(amount)),
          ),
        ],
      );
}

class _AmountField extends StatelessWidget {
  final int _amount;
  final TargetUnit _unit;
  final AppLocalizations _l10n;
  final Key _fieldKey;
  final void Function(int amount) _onChanged;

  const _AmountField(
    this._amount,
    this._unit,
    this._l10n, {
    required Key fieldKey,
    required void Function(int amount) onChanged,
  })  : _fieldKey = fieldKey,
        _onChanged = onChanged;

  @override
  Widget build(BuildContext context) => switch (_unit) {
        TargetUnit.count => IntegerTextFormField(
            _amount,
            key: _fieldKey,
            minValue: 0,
            maxValue: _maxCountAmount,
            emptyErrorMessage: _l10n.requiredError,
            nonNumericErrorMessage: _l10n.targetInputNumberError,
            belowMinErrorMessage: _l10n.targetInputNegativeError,
            aboveMaxErrorMessage: _l10n.targetInputMaxCountError,
            onChanged: (value) {
              if (value == null) return;
              _onChanged(value);
            },
          ),
        TargetUnit.time => TimeTextFormField(
            _amount,
            (picked) {
              if (picked == null || picked > _maxTimeAmount) return;
              _onChanged(picked);
            },
            key: _fieldKey,
          ),
      };
}

DropdownButton<TargetType> _typeMenu(
  TargetType type,
  void Function(TargetType type) onChanged,
) =>
    DropdownButton<TargetType>(
      isExpanded: true,
      value: type,
      items: [
        for (final value in TargetType.values)
          DropdownMenuItem(
            value: value,
            child: Text(value.name),
          ),
      ],
      onChanged: (value) {
        if (value == null) return;
        onChanged(value);
      },
    );

DropdownButton<TargetUnit> _unitMenu(
  TargetUnit unit,
  void Function(TargetUnit unit) onChanged,
) =>
    DropdownButton<TargetUnit>(
      isExpanded: true,
      value: unit,
      items: [
        for (final value in TargetUnit.values)
          DropdownMenuItem(
            value: value,
            child: Text(value.name),
          ),
      ],
      onChanged: (value) {
        if (value == null) return;
        onChanged(value);
      },
    );
