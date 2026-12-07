import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act_period_chart_page.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart_provider.dart';
import 'package:mem/features/acts/pie_chart/pie_chart_period.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/framework/date_and_time/period.dart';

// タイトルは今の期間の名前。送ったページの名前にはしない
const _currentPeriodOffset = 0;

class PieChartPage extends StatelessWidget {
  final int memId;

  const PieChartPage({
    super.key,
    required this.memId,
  });

  @override
  Widget build(BuildContext context) => v(
        () => ActPeriodChartPage(
          initialPeriod: Period.all,
          title: (ref, period, aggregationType) {
            final name = ref
                .watch(
                  actPieChartProvider((
                    memId: memId,
                    period: period,
                    offset: _currentPeriodOffset,
                  )),
                )
                .maybeWhen(
                  data: (loaded) => loaded.nameByMemId[memId] ?? '',
                  orElse: () => '',
                );
            return name.isEmpty ? '' : '$name : ${aggregationType.name}';
          },
          periodPage: (
            offset,
            period,
            aggregationType,
            startOfDay,
            _,
          ) {
            return PieChartPeriod(
              memId: memId,
              period: period,
              offset: offset,
              aggregationType: aggregationType,
              startOfDay: startOfDay,
            );
          },
        ),
        {
          'memId': memId,
        },
      );
}
