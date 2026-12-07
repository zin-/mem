import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/acts_summary.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart_provider.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/framework/view/async_value_view.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/values/dimens.dart';

class PieChartPage extends ConsumerStatefulWidget {
  final int memId;

  const PieChartPage({
    super.key,
    required this.memId,
  });

  @override
  ConsumerState<PieChartPage> createState() => _PieChartPageState();
}

class _PieChartPageState extends ConsumerState<PieChartPage> {
  AggregationType _aggregationType = AggregationType.count;

  @override
  Widget build(BuildContext context) => v(
        () {
          final name = ref.watch(actPieChartProvider(widget.memId)).maybeWhen(
                data: (loaded) => loaded.nameByMemId[widget.memId] ?? '',
                orElse: () => '',
              );

          final title =
              name.isEmpty ? '' : '$name : ${_aggregationType.name}';

          return Scaffold(
            appBar: AppBar(
              title: Text(title),
              actions: [
                PopupMenuButton<AggregationType>(
                  itemBuilder: (context) => [
                    for (final type in AggregationType.values)
                      PopupMenuItem(
                        enabled: type != _aggregationType,
                        onTap: () => setState(() => _aggregationType = type),
                        child: Text(type.name),
                      ),
                  ],
                  tooltip: buildL10n(context).timePeriod,
                  padding: defaultPadding,
                  icon: const Icon(Icons.more_vert),
                ),
              ],
            ),
            body: AsyncValueView(
              actPieChartProvider(widget.memId),
              (loaded) => ActPieChart(
                loaded.breakdown,
                loaded.nameByMemId,
                aggregationType: _aggregationType,
              ),
            ),
          );
        },
        {
          'memId': widget.memId,
          '_aggregationType': _aggregationType,
        },
      );
}
