import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sticky_header/flutter_sticky_header.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/framework/date_and_time/date_and_time_view.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/nullable.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'app_bar.dart';
import 'item/view.dart';

class MemListWidget extends ConsumerWidget {
  final ScrollController _scrollController;

  const MemListWidget(this._scrollController, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final mems = ref.watch(memListProviderV1);
          final periodCountByMemId =
              ref.watch(listPeriodCountByMemIdProvider).value ?? const {};

          return _MemListWidget(
            _scrollController,
            mems,
            periodCountByMemId,
            ref.watch(preferenceProvider(startOfDayKey)),
            ref.watch(savedMemNotificationsProvider),
            () async {
              ref.invalidate(loadMemListProvider);
              await ref.read(loadMemListProvider.future);
            },
          );
        },
      );
}

class _MemListWidget extends StatelessWidget {
  final ScrollController _scrollController;
  final List<MemEntity> _memList;
  final Map<int, int> _periodCountByMemId;
  final TimeOfDay _startOfDay;
  final Iterable<MemNotificationEntityV1> _memNotifications;
  final Future<void> Function() _onRefresh;

  const _MemListWidget(
    this._scrollController,
    this._memList,
    this._periodCountByMemId,
    this._startOfDay,
    this._memNotifications,
    this._onRefresh,
  );

  @override
  Widget build(BuildContext context) => v(
        () {
          final startOfToday = DateTimeExt.startOfToday(_startOfDay);
          final l10n = buildL10n(context);

          final hasActMemList = _memList.groupListsBy(
            (mem) {
              final latestAct = mem.latestAct;
              return latestAct is ActiveAct || latestAct is PausedAct;
            },
          );

          return RefreshIndicator(
            onRefresh: _onRefresh,
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                const MemListAppBar(),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final mem = hasActMemList[true]![index].toDomain();
                      return MemListItemView(
                        mem,
                        key: ValueKey(mem.id),
                      );
                    },
                    childCount: hasActMemList[true]?.length ?? 0,
                  ),
                ),
                ...(hasActMemList[false] ?? [])
                    .groupListsBy(
                      (element) {
                        final memNotifications = _memNotifications
                            .where((e) => e.value.memId == element.id)
                            .map((e) => e.value);
                        return element.toDomain().memListSectionDate(
                              startOfToday,
                              memNotifications,
                              target: element.target,
                              rates: element.rates,
                              todayCount: _periodCountByMemId[element.id] ?? 0,
                            );
                      },
                    )
                    .entries
                    .sorted((a, b) => nullableCompare(a.key, b.key))
                    .map(
                      (e) => SliverStickyHeader(
                        header: Container(
                          height: 60.0,
                          color: Theme.of(context).colorScheme.surface,
                          padding: EdgeInsets.symmetric(horizontal: 16.0),
                          alignment: Alignment.centerLeft,
                          child: e.key == null
                              ? Text(l10n.memListToDoSubHeader)
                              : DateAndTimeText(e.key!),
                        ),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final mem = e.value[index].toDomain();
                              return MemListItemView(
                                mem,
                                key: ValueKey(mem.id),
                              );
                            },
                            childCount: e.value.length,
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
        {
          '_scrollController': _scrollController,
          '_memList': _memList,
        },
      );
}
