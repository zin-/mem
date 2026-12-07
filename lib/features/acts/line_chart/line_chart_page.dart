import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act_period_chart_page.dart';
import 'package:mem/features/acts/line_chart/line_chart_period.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/framework/date_and_time/period.dart';

class ActLineChartPage extends StatelessWidget {
  final int memId;

  const ActLineChartPage({
    super.key,
    required this.memId,
  });

  @override
  Widget build(BuildContext context) => v(
        () => ActPeriodChartPage(
          initialPeriod: Period.aWeek,
          title: (ref, _, aggregationType) {
            final memName = ref.read(
              editingMemByMemIdProvider(memId).select((v) => v.value.name),
            );
            return '$memName : ${aggregationType.name}';
          },
          periodPage: (
            offset,
            period,
            aggregationType,
            startOfDay,
            pageController,
          ) {
            return LineChartPeriod(
              memId: memId,
              period: period,
              offset: offset,
              aggregationType: aggregationType,
              startOfDay: startOfDay,
              pageController: pageController,
            );
          },
        ),
        {
          'memId': memId,
        },
      );
}
