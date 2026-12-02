import 'package:collection/collection.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/acts_summary.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

class LineChartWrapper extends StatelessWidget {
  // 端の日付ラベルと重なるので、軸のこの割合は空文字にする
  final double _edgeLabelFraction = 0.1;

// 日。約4ヶ月。超えると各月の先頭週が重なるので、1・4・7・10月だけ残す
  final int _quarterlySpanDays = 31 * 4;

// 移動平均の窓
  final int _movingAverageWindow = 5;

  // もうちょい汎用的な型を作る？
  //  YAGNIに反するのでやらない
  //  将来的にはActTotalTimeByDateを作る #248
  //  この際にChart用の入力値を作ることになるので、それが汎用的な型になるはず
  final ActsSummary _actsSummary;
  final String Function(double value) _valueFormatter;

  const LineChartWrapper(this._actsSummary, this._valueFormatter, {super.key});

  @override
  Widget build(BuildContext context) {
    final yAxisTitles = AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 40,
        getTitlesWidget: (value, meta) => Text(
          _valueFormatter(value),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );

    final points = _actsSummary.groupedListByDate.entries
        .sorted((a, b) => a.key.compareTo(b.key));
    final dayStep = points.length > 1
        ? points[points.length - 2].key.calendarDaysUntil(points.last.key)
        : 1;
    final actCount = points
        .map((e) => FlSpot(
              e.key.millisecondsSinceEpoch.toDouble(),
              e.value,
            ))
        .toList(growable: false);
    final sma = _actsSummary.simpleMovingAverage(_movingAverageWindow);
    final lwma = _actsSummary.linearWeightedMovingAverage(_movingAverageWindow);

    final min = _actsSummary.min;
    final max = [
      _actsSummary.max,
      sma.values.isEmpty ? 0 : sma.values.max,
      lwma.values.isEmpty ? 0 : lwma.values.max,
    ].max;

    final interval = Duration(days: dayStep).inMilliseconds.toDouble();
    final weekly = dayStep >= DateTime.daysPerWeek;
    final quarterly = points.length > 1 &&
        points.first.key.calendarDaysUntil(points.last.key) >
            _quarterlySpanDays;

    final titlesData = FlTitlesData(
      topTitles: const AxisTitles(),
      leftTitles: yAxisTitles,
      rightTitles: yAxisTitles,
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: interval,
          getTitlesWidget: (value, meta) => _bottomAxisLabel(
            context,
            value,
            meta,
            weekly: weekly,
            quarterly: quarterly,
          ),
        ),
      ),
    );

    LineChartBarData movingAverageBar(
      Map<DateAndTime, double> averages,
      Color color,
    ) {
      return LineChartBarData(
        spots: averages.entries
            .map(
              (e) => FlSpot(
                e.key.millisecondsSinceEpoch.toDouble(),
                double.parse(e.value.toStringAsPrecision(3)),
              ),
            )
            .toList(),
        isCurved: true,
        dotData: const FlDotData(show: false),
        color: color,
      );
    }

    return LineChart(
      LineChartData(
        // fl_chart は baseline の倍数で目盛りを打つ。先頭に合わせないと週の月曜に乗らない
        baselineX: points.isEmpty
            ? null
            : points.first.key.millisecondsSinceEpoch.toDouble(),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: max == min ? 1 : ((max - min) / 4).ceilToDouble(),
        ),
        minY: min > 0 ? min - 1 : 0,
        maxY: max + 1,
        titlesData: titlesData,
        lineBarsData: [
          movingAverageBar(sma, Colors.teal),
          movingAverageBar(lwma, Colors.tealAccent),
          LineChartBarData(
            spots: actCount,
          ),
        ],
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            fitInsideVertically: true,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final textStyle = TextStyle(
                  color: spot.bar.gradient?.colors.first ?? spot.bar.color,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                );
                return LineTooltipItem(
                  _valueFormatter(spot.y),
                  textStyle,
                );
              }).toList();
            },
          ),
        ),
      ),
    );
  }

  Widget _bottomAxisLabel(
    BuildContext context,
    double value,
    TitleMeta meta, {
    required bool weekly,
    required bool quarterly,
  }) {
    final dateTime = DateTime.fromMillisecondsSinceEpoch(value.toInt());
    final localizations = MaterialLocalizations.of(context);
    final edge = meta.parentAxisSize * _edgeLabelFraction;

    final String text;
    if (value == meta.min || value == meta.max) {
      text = localizations.formatShortMonthDay(dateTime);
    } else if (meta.axisPosition < edge ||
        meta.parentAxisSize - edge < meta.axisPosition) {
      text = "";
    } else if (weekly) {
      text = dateTime.day <= DateTime.daysPerWeek &&
              (!quarterly || dateTime.month % 3 == 1)
          ? localizations.formatShortMonthDay(dateTime)
          : "";
    } else if (dateTime.day == 1) {
      text = localizations.formatShortMonthDay(dateTime);
    } else if (dateTime.day == 10 || dateTime.day == 20) {
      text = dateTime.day.toString();
    } else {
      text = "";
    }

    return Text(text);
  }
}
