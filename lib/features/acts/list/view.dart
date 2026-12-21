import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sticky_header/flutter_sticky_header.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/framework/view/reload_when_shown.dart';
import 'package:mem/widgets/infinite_scroll.dart';

import 'act_list_group.dart';
import 'act_list_view.dart';
import 'app_bar.dart';
import 'item/builder.dart';
import 'sub_header.dart';

class ActList extends ConsumerStatefulWidget {
  final int? memId;
  final ScrollController? scrollController;
  final Period groupUnit;
  final ActListView? view;

  const ActList(
    this.memId,
    this.scrollController, {
    super.key,
    this.groupUnit = Period.aDay,
    this.view,
  });

  @override
  ConsumerState<ActList> createState() => _ActListState();
}

class _ActListState extends ConsumerState<ActList> {
  late Period _groupUnit;
  late ActListView _view;
  InfiniteScrollController? _infiniteScrollController;

  @override
  void initState() {
    super.initState();
    _groupUnit = widget.groupUnit;
    _view = widget.view ??
        (widget.memId == null ? ActListView.totalTime : ActListView.eachAct);
    if (widget.scrollController != null) {
      _infiniteScrollController = InfiniteScrollController(
        scrollController: widget.scrollController!,
        ref: ref,
        memId: widget.memId,
      );
    }
  }

  void _changeGroupUnit(Period unit) => setState(() => _groupUnit = unit);

  void _changeView(ActListView view) => setState(() => _view = view);

  @override
  void dispose() {
    _infiniteScrollController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => v(
        () {
          final memId = widget.memId;
          final listed = memId == null ? ref.watch(memListProvider) : null;
          final focused =
              memId == null ? null : ref.watch(memByMemIdProvider(memId));
          final ratesByMemId = <int, List<Rate>>{};
          void take(MemEntity? mem) {
            if (mem == null) return;
            final rates = mem.progressRates.toList();
            if (rates.isEmpty) return;
            ratesByMemId[mem.id] = rates;
          }

          if (listed != null) {
            for (final mem in listed) {
              take(mem);
            }
          }
          take(focused);

          Future<void> reloadActs() =>
              ref.read(actEntitiesProvider.notifier).reloadShown(memId);

          return ReloadWhenShown(
            onShown: (_) => reloadActs(),
            child: _ActList(
              memId,
              _groupUnit,
              _changeGroupUnit,
              _view,
              _changeView,
              ref.watch(preferenceProvider(startOfDayKey)),
              ref.watch(actListProvider(memId)),
              listed?.map((e) => e.toDomain()).toList() ?? const [],
              ratesByMemId,
              widget.scrollController,
              reloadActs,
            ),
          );
        },
        {
          'memId': widget.memId,
        },
      );
}

class _ActList extends StatelessWidget {
  final int? _memId;
  final Period _groupUnit;
  final void Function(Period unit) _changeGroupUnit;
  final ActListView _view;
  final void Function(ActListView view) _changeView;
  final TimeOfDay _startOfDay;
  final List<SavedActEntityV1> _actList;
  final List<Mem> _memList;
  final Map<int, List<Rate>> _ratesByMemId;
  final ScrollController? _scrollController;
  final Future<void> Function() _onRefresh;

  const _ActList(
    this._memId,
    this._groupUnit,
    this._changeGroupUnit,
    this._view,
    this._changeView,
    this._startOfDay,
    this._actList,
    this._memList,
    this._ratesByMemId,
    this._scrollController,
    this._onRefresh,
  );

  @override
  Widget build(BuildContext context) => v(
        () => RefreshIndicator(
          onRefresh: _onRefresh,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              ActListAppBar(
                _memId,
                _groupUnit,
                _changeGroupUnit,
                _view,
                _changeView,
              ),
              ..._groupedActs().entries.map(
                    (e) => SliverStickyHeader(
                      header: ActListSubHeader(
                        e.key,
                        e.value.map((act) => act.value).toList(),
                      ),
                      sliver: SliverList(
                        delegate: () {
                          final builder = ActListItemBuilder(
                            e,
                            _memList,
                            _view,
                            _ratesByMemId,
                          );

                          return SliverChildBuilderDelegate(
                            builder.build,
                            childCount: builder.childCount,
                          );
                        }(),
                      ),
                    ),
                  ),
            ],
          ),
        ),
        {
          '_memId': _memId,
          '_groupUnit': _groupUnit,
          '_view': _view,
          '_startOfDay': _startOfDay,
          '_actList': _actList,
          '_memList': _memList,
          '_ratesByMemId': _ratesByMemId,
        },
      );

  Map<ActListGroup, List<SavedActEntityV1>> _groupedActs() {
    final groups = <ActListGroup, List<SavedActEntityV1>>{};
    for (final entity in _actList) {
      final period = entity.value.period;
      if (period == null) continue;
      final group = ActListGroup.of(
        unit: _groupUnit,
        at: period.start!,
        startOfDay: _startOfDay,
      );
      if (group == null) continue;
      (groups[group] ??= []).add(entity);
    }
    return groups;
  }
}
