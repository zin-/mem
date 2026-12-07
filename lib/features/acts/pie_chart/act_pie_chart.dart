import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/acts_summary.dart';
import 'package:mem/features/acts/mem_act_breakdown.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/framework/date_and_time/duration_ext.dart';
import 'package:mem/values/dimens.dart';

class ActPieChart extends StatelessWidget {
  final MemActBreakdown _breakdown;
  final Map<int, String> _nameByMemId;
  final AggregationType _aggregationType;

  const ActPieChart(
    this._breakdown,
    this._nameByMemId, {
    AggregationType aggregationType = AggregationType.count,
    super.key,
  }) : _aggregationType = aggregationType;

  List<_Slice> _slices() => [
        for (final child in _breakdown.children)
          _Slice(child.memId, child.count, child.duration),
        _Slice(
          _breakdown.ownCount.memId,
          _breakdown.ownCount.value,
          _breakdown.ownDuration.value,
        ),
      ];

  // on* は文字色なので、扇は役割色だけを繰り返す
  List<Color> _colors(ColorScheme scheme) => [
        scheme.primary,
        scheme.secondary,
        scheme.tertiary,
        scheme.error,
      ];

  @override
  Widget build(BuildContext context) => v(
        () {
          final slices = _slices();
          final amounts = [
            for (final slice in slices) slice.amount(_aggregationType),
          ];
          final total = amounts.fold(
            0.0,
            (sum, amount) => sum + amount.value,
          );
          final colors = _colors(Theme.of(context).colorScheme);

          Color colorAt(int index) => colors[index % colors.length];
          String nameAt(_Slice slice) => _nameByMemId[slice.memId] ?? '';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < slices.length; index++)
                ActPieSliceLabel(
                  nameAt(slices[index]),
                  amounts[index].label,
                  colorAt(index),
                ),
              if (total > 0)
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // 期間の枠の短い辺を直径にする。画面全体だと下の期間に被る
                      final diameter = constraints.biggest.shortestSide;
                      return Center(
                        child: SizedBox(
                          width: diameter,
                          height: diameter,
                          child: PieChart(
                            PieChartData(
                              // 扇の半径をそのまま円の半径にする
                              centerSpaceRadius: 0,
                              sections: [
                                for (var index = 0;
                                    index < amounts.length;
                                    index++)
                                  if (amounts[index].value > 0)
                                    PieChartSectionData(
                                      value: amounts[index].value,
                                      color: colorAt(index),
                                      radius: diameter / 2,
                                      // 数値は扇の中ではなくラベルに出す
                                      showTitle: false,
                                    ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
        {
          '_breakdown': _breakdown,
          '_nameByMemId': _nameByMemId,
          '_aggregationType': _aggregationType,
        },
      );
}

class ActPieSliceLabel extends StatelessWidget {
  final String _name;
  final String _amount;
  final Color _color;

  const ActPieSliceLabel(this._name, this._amount, this._color, {super.key});

  @override
  Widget build(BuildContext context) => v(
        () => Row(
          children: [
            Icon(
              Icons.circle,
              color: _color,
              size: DefaultTextStyle.of(context).style.fontSize,
            ),
            const SizedBox(width: defaultComponentPadding),
            Expanded(
              child: Text(
                _name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: defaultComponentPadding),
            Text(_amount),
          ],
        ),
        {
          '_name': _name,
          '_amount': _amount,
          '_color': _color,
        },
      );
}

class _Slice {
  final int memId;
  final int count;
  final Duration duration;

  const _Slice(this.memId, this.count, this.duration);

  ({double value, String label}) amount(AggregationType aggregation) =>
      switch (aggregation) {
        AggregationType.count => (
            value: count.toDouble(),
            label: count.toString(),
          ),
        AggregationType.time => (
            value: duration.inSeconds.toDouble(),
            label: duration.format(),
          ),
      };
}
