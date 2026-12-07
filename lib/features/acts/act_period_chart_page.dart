import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/acts_summary.dart';
import 'package:mem/features/acts/period_menu_item.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/values/dimens.dart';

// PageView の先頭。今の期間で、その offset も同じ
const _currentPeriodPage = 0;

// 本文が最大高さ以下なら、期間を分割しない
const _onePeriodCount = 1;

class ActPeriodChartPage extends ConsumerStatefulWidget {
  final Period initialPeriod;
  final String Function(
    WidgetRef ref,
    Period period,
    AggregationType aggregationType,
  ) title;
  final Widget Function(
    int offset,
    Period period,
    AggregationType aggregationType,
    TimeOfDay startOfDay,
    PageController? pageController,
  ) periodPage;
  final List<Widget> actions;

  const ActPeriodChartPage({
    super.key,
    required this.initialPeriod,
    required this.title,
    required this.periodPage,
    this.actions = const [],
  });

  @override
  ConsumerState<ActPeriodChartPage> createState() => _ActPeriodChartPageState();
}

class _ActPeriodChartPageState extends ConsumerState<ActPeriodChartPage> {
  late Period _period;
  AggregationType _aggregationType = AggregationType.count;

  // 期間の種類を変えたら今の期間へ戻す。PageStorage が前のページを戻さない
  PageController? _pageController;

  // 期間の種類を変えた直後。未接続のコントローラは今の期間で作り直す
  int? _forcedPage;

  @override
  void initState() {
    super.initState();
    _period = widget.initialPeriod;
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  void _selectPeriod(Period period) {
    setState(() {
      _period = period;
      _forcedPage = _currentPeriodPage;
    });
    final controller = _pageController;
    if (controller != null && controller.hasClients) {
      controller.jumpToPage(_currentPeriodPage);
    }
  }

  int _visiblePeriodCount(double bodyHeight) {
    if (bodyHeight <= lineChartPeriodMaxHeight) {
      return _onePeriodCount;
    }
    return (bodyHeight / lineChartPeriodMaxHeight).ceil();
  }

  PageController _pageControllerFor(int periodCount) {
    final fraction = 1 / periodCount;
    final current = _pageController;
    final forcedPage = _forcedPage;
    if (current != null &&
        current.viewportFraction == fraction &&
        (forcedPage == null || current.hasClients)) {
      _forcedPage = null;
      return current;
    }

    // viewportFraction はコンストラクタでしか渡せない
    final page = forcedPage ??
        (current != null && current.hasClients
            ? (current.page?.round() ?? _currentPeriodPage)
            : _currentPeriodPage);
    _forcedPage = null;
    final next = PageController(
      initialPage: page,
      keepPage: false,
      viewportFraction: fraction,
    );
    _pageController = next;
    if (current != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        current.dispose();
      });
    }
    return next;
  }

  @override
  Widget build(BuildContext context) => v(
        () {
          final startOfDay = ref.watch(preferenceProvider(startOfDayKey));
          final nextAggregation = _aggregationType.toggled();

          Widget periodAt(int offset, PageController? pageController) =>
              widget.periodPage(
                offset,
                _period,
                _aggregationType,
                startOfDay,
                pageController,
              );

          return Scaffold(
            appBar: AppBar(
              title: Text(widget.title(ref, _period, _aggregationType)),
              actions: [
                ...widget.actions,
                IconButton(
                  tooltip: nextAggregation.name,
                  onPressed: () => setState(
                    () => _aggregationType = nextAggregation,
                  ),
                  icon: Icon(
                    switch (nextAggregation) {
                      AggregationType.count => Icons.numbers,
                      AggregationType.time => Icons.access_time,
                    },
                  ),
                ),
                PopupMenuButton<Period>(
                  itemBuilder: (context) => <PopupMenuEntry<Period>>[
                    ...Period.values.map(
                      (period) => PeriodMenuItem(
                        period: period,
                        selected: _period,
                        onTap: () => _selectPeriod(period),
                      ),
                    ),
                  ],
                  tooltip: buildL10n(context).timePeriod,
                  padding: defaultPadding,
                  icon: const Icon(Icons.more_vert),
                ),
              ],
            ),
            body: Padding(
              padding: defaultPadding,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (_period == Period.all) {
                    // 比べる隣がないので 1 枚。最大高さを超えた分は下を空ける
                    final height =
                        constraints.maxHeight <= lineChartPeriodMaxHeight
                            ? constraints.maxHeight
                            : lineChartPeriodMaxHeight;
                    return Align(
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        width: constraints.maxWidth,
                        height: height,
                        child: periodAt(_currentPeriodPage, null),
                      ),
                    );
                  }

                  final controller = _pageControllerFor(
                    _visiblePeriodCount(constraints.maxHeight),
                  );
                  return PageView.builder(
                    scrollDirection: Axis.vertical,
                    controller: controller,
                    // 今の期間を上端に揃える。先のページほど過去なので offset は負
                    padEnds: false,
                    itemBuilder: (context, index) =>
                        periodAt(-index, controller),
                  );
                },
              ),
            ),
          );
        },
        {
          '_period': _period,
          '_aggregationType': _aggregationType,
        },
      );
}
