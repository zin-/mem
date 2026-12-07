import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/mem_act_breakdown.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/framework/date_and_time/duration_ext.dart';
import 'package:mem/values/dimens.dart';

class ActPieChart extends StatelessWidget {
  final MemActBreakdown _breakdown;
  final Map<int, String> _nameByMemId;

  const ActPieChart(this._breakdown, this._nameByMemId, {super.key});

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
          final total = slices.fold<int>(0, (sum, slice) => sum + slice.count);
          final colors = _colors(Theme.of(context).colorScheme);
          // 短い辺を直径にする。半径を直書きすると画面に追従しない
          final diameter = MediaQuery.sizeOf(context).shortestSide;

          Color colorAt(int index) => colors[index % colors.length];
          String nameAt(_Slice slice) => _nameByMemId[slice.memId] ?? '';

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (total > 0)
                  SizedBox(
                    height: diameter,
                    child: PieChart(
                      PieChartData(
                        // 扇の半径をそのまま円の半径にする
                        centerSpaceRadius: 0,
                        sections: [
                          for (var index = 0; index < slices.length; index++)
                            PieChartSectionData(
                              value: slices[index].count.toDouble(),
                              color: colorAt(index),
                              radius: diameter / 2,
                              // 記録時間は扇の中ではなくラベルに出す
                              showTitle: false,
                            ),
                        ],
                      ),
                    ),
                  ),
                for (var index = 0; index < slices.length; index++)
                  ActPieSliceLabel(
                    nameAt(slices[index]),
                    slices[index].duration,
                    colorAt(index),
                  ),
              ],
            ),
          );
        },
        {
          '_breakdown': _breakdown,
          '_nameByMemId': _nameByMemId,
        },
      );
}

class ActPieSliceLabel extends StatelessWidget {
  final String _name;
  final Duration _duration;
  final Color _color;

  const ActPieSliceLabel(this._name, this._duration, this._color, {super.key});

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
            Text(_duration.format()),
          ],
        ),
        {
          '_name': _name,
          '_duration': _duration,
          '_color': _color,
        },
      );
}

class _Slice {
  final int memId;
  final int count;
  final Duration duration;

  const _Slice(this.memId, this.count, this.duration);
}
