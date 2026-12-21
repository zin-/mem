import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/act_counter_tile.dart';
import 'package:mem/features/mems/home/act_counter_tiles.dart';
import 'package:mem/values/dimens.dart';

class ActCounterTilesView extends ConsumerWidget {
  const ActCounterTilesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final mems = ref.watch(homeActCounterMemsProvider);
          if (mems.isEmpty) {
            return const SizedBox.shrink();
          }

          final counts = ref.watch(homeActCounterDayCountByMemIdProvider).value;

          return Padding(
            padding: homeActCounterTilesPadding,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tileWidth =
                    constraints.maxWidth / homeActCounterTileColumnCount;

                return Wrap(
                  children: [
                    for (final mem in mems)
                      SizedBox(
                        width: tileWidth,
                        child: ActCounterTile(mem, counts?[mem.id]),
                      ),
                  ],
                );
              },
            ),
          );
        },
      );
}
