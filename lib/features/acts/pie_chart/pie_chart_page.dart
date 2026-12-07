import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart_provider.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/framework/view/async_value_view.dart';

class PieChartPage extends ConsumerWidget {
  final int memId;

  const PieChartPage({
    super.key,
    required this.memId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final name = ref.watch(actPieChartProvider(memId)).maybeWhen(
                data: (loaded) => loaded.nameByMemId[memId] ?? '',
                orElse: () => '',
              );

          return Scaffold(
            appBar: AppBar(
              title: Text(name),
            ),
            body: AsyncValueView(
              actPieChartProvider(memId),
              (loaded) => ActPieChart(
                loaded.breakdown,
                loaded.nameByMemId,
              ),
            ),
          );
        },
        {'memId': memId},
      );
}
