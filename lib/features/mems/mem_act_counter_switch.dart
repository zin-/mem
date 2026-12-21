import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home_act_counter_mem_ids.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/view/app_bar_actions_builder.dart';
import 'package:mem/l10n/l10n.dart';

const Key keyShowsActCounterSwitch = Key('shows-act-counter');

class MemActCounterSwitchAction extends AppBarActionBuilder {
  final int _memId;
  final bool _archived;

  MemActCounterSwitchAction(this._memId, this._archived) : super();

  @override
  Widget popupMenuItemChildBuilder({
    Key Function()? key,
    Icon Function()? icon,
    String Function()? name,
    VoidCallback Function()? onPressed,
  }) =>
      MemActCounterSwitch(_memId, _archived);
}

class MemActCounterSwitch extends ConsumerWidget {
  final int _memId;
  final bool _archived;

  const MemActCounterSwitch(
    this._memId,
    this._archived, {
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final l10n = buildL10n(context);
          final ids = HomeActCounterMemIds.of(
            ref.watch(preferenceProvider(homeActCounterMemIdsKey)),
          );
          final shown = ids.shows(_memId);
          void toggle(bool value) => ref
              .read(preferenceProvider(homeActCounterMemIdsKey).notifier)
              .replace(ids.shown(_memId, value).serialized);

          return ListTile(
            leading: const Icon(Icons.home),
            title: Text(l10n.showsActCounterLabel),
            trailing: Switch(
              key: keyShowsActCounterSwitch,
              value: shown,
              onChanged: _archived ? null : toggle,
            ),
            enabled: !_archived,
            onTap: _archived ? null : () => toggle(!shown),
          );
        },
        {
          '_memId': _memId,
          '_archived': _archived,
        },
      );
}
