import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act_period_chart_page.dart';
import 'package:mem/features/acts/line_chart/act_line_chart.dart';
import 'package:mem/features/acts/pie_chart/pie_chart_period.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/l10n/l10n.dart';

class ActChartPage extends ConsumerStatefulWidget {
  final int memId;

  const ActChartPage({
    super.key,
    required this.memId,
  });

  @override
  ConsumerState<ActChartPage> createState() => _MemChartPageState();
}

class _MemChartPageState extends ConsumerState<ActChartPage> {
  var _showPie = false;

  @override
  Widget build(BuildContext context) => v(
        () {
          final hasChildren = ref.watch(
            memByMemIdProvider(widget.memId).select(
              (mem) => mem?.childMemIds.isNotEmpty ?? false,
            ),
          );
          final showPie = hasChildren && _showPie;
          final l10n = buildL10n(context);

          return ActPeriodChartPage(
            initialPeriod: Period.aWeek,
            actions: [
              if (hasChildren)
                IconButton(
                  tooltip: showPie
                      ? l10n.actChartPageTitle
                      : l10n.actPieChartPageTitle,
                  onPressed: () => v(
                    () => setState(() => _showPie = !_showPie),
                  ),
                  icon: Icon(showPie ? Icons.show_chart : Icons.pie_chart),
                ),
            ],
            title: (ref, _, aggregationType) {
              final memName = ref.read(
                editingMemByMemIdProvider(widget.memId).select(
                  (mem) => mem.value.name,
                ),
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
              if (showPie) {
                return PieChartPeriod(
                  memId: widget.memId,
                  period: period,
                  offset: offset,
                  aggregationType: aggregationType,
                  startOfDay: startOfDay,
                );
              }
              return ActLineChart(
                memId: widget.memId,
                period: period,
                offset: offset,
                aggregationType: aggregationType,
                startOfDay: startOfDay,
                pageController: pageController,
              );
            },
          );
        },
        {
          'memId': widget.memId,
          '_showPie': _showPie,
        },
      );
}
