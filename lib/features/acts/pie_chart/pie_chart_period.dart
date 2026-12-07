import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/acts_summary.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart_provider.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_and_time_period_view.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/framework/view/async_value_view.dart';

class PieChartPeriod extends ConsumerWidget {
  final int memId;
  final Period period;
  final int offset;
  final AggregationType aggregationType;
  final TimeOfDay startOfDay;

  const PieChartPeriod({
    super.key,
    required this.memId,
    required this.period,
    required this.offset,
    required this.aggregationType,
    required this.startOfDay,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final selectedPeriod = period.toPeriod(
            DateAndTime.now(),
            startOfDay,
            offset: offset,
          );

          return AsyncValueView(
            actPieChartProvider((
              memId: memId,
              period: period,
              offset: offset,
            )),
            (loaded) => Column(
              children: [
                if (selectedPeriod is WithStartAndEnd)
                  Text(
                    selectedPeriod.formatCompactRange(
                      MaterialLocalizations.of(context),
                    ),
                    textAlign: TextAlign.center,
                  ),
                Expanded(
                  child: ActPieChart(
                    loaded.breakdown,
                    loaded.nameByMemId,
                    aggregationType: aggregationType,
                  ),
                ),
              ],
            ),
          );
        },
        {
          'memId': memId,
          'period': period,
          'offset': offset,
          'aggregationType': aggregationType,
        },
      );
}
