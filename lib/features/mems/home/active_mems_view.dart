import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/list/item/view.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/values/dimens.dart';

class ActiveMemsView extends ConsumerWidget {
  const ActiveMemsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final grouped = ref.watch(activeMemsProvider);
          if (grouped == null) {
            return const SizedBox.shrink();
          }

          final iconColor = Theme.of(context).colorScheme.onSurfaceVariant;

          List<Widget> section(IconData icon, List<MemEntity> mems) {
            if (mems.isEmpty) return const [];
            return [
              Padding(
                padding: defaultPadding,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Icon(
                    icon,
                    color: iconColor,
                  ),
                ),
              ),
              for (final mem in mems)
                MemListItemView(
                  mem.toDomain(),
                  key: ValueKey(mem.id),
                ),
            ];
          }

          return Card(
            margin: cardMargin,
            clipBehavior: Clip.antiAlias,
            semanticContainer: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...section(Icons.play_arrow, grouped.active),
                ...section(Icons.pause, grouped.paused),
              ],
            ),
          );
        },
      );
}
