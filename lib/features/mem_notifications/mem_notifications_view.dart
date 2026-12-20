import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_notifications/mem_notifications_text.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/mems/transitions.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/values/colors.dart';
import 'package:mem/values/durations.dart';

import 'mem_notifications_page.dart';

const keyMemNotificationsView = Key('mem-notifications');

class MemNotificationsView extends ConsumerWidget {
  final int? _memId;

  const MemNotificationsView(this._memId, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final mem = ref.watch(
            memEntitiesProvider.select(
              (mems) => mems.singleWhereOrNull((entity) => entity.id == _memId),
            ),
          );
          final rates = mem?.progressRates ?? const <Rate>[];
          final hasSource = mem?.routine != null ||
              rates.any((rate) => rate.periodUnit != PeriodUnit.all) ||
              (mem?.reminders.isNotEmpty ?? false);
          return _MemNotificationsView(_memId, hasSource);
        },
        {
          '_memId': _memId,
        },
      );
}

class _MemNotificationsView extends StatelessWidget {
  final int? _memId;
  final bool _hasSource;

  const _MemNotificationsView(
    this._memId,
    this._hasSource,
  ) : super(
          key: keyMemNotificationsView,
        );

  @override
  Widget build(BuildContext context) => v(
        () {
          final l10n = buildL10n(context);

          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.notifications,
              color: _hasSource ? null : secondaryGreyColor,
            ),
            title: MemNotificationText(_memId),
            trailing: IconButton(
              onPressed: () => v(
                () => Navigator.of(context).push(
                  PageRouteBuilder(
                    pageBuilder: (context, animation, secondaryAnimation) =>
                        MemNotificationsPage(_memId),
                    transitionsBuilder: detailTransitionsBuilder,
                    transitionDuration: defaultTransitionDuration,
                    reverseTransitionDuration: defaultTransitionDuration,
                  ),
                ),
              ),
              icon: Icon(
                _hasSource ? Icons.edit : Icons.notification_add,
              ),
              tooltip: _hasSource ? l10n.editNotification : l10n.addNotification,
            ),
          );
        },
        {
          '_memId': _memId,
          '_hasSource': _hasSource,
        },
      );
}
