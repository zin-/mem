import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/act_counter_tile.dart';
import 'package:mem/features/mems/home/act_counters.dart';
import 'package:mem/values/dimens.dart';

class ActCountersView extends ConsumerWidget {
  const ActCountersView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final memIds = [
            for (final mem in ref.watch(homeActCounterMemsProvider)) mem.id,
          ];
          if (memIds.isEmpty) {
            return const SizedBox.shrink();
          }

          return Padding(
            padding: homeActCounterTilesPadding,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tileWidth =
                    constraints.maxWidth / homeActCounterTileColumnCount;

                return Wrap(
                  children: [
                    for (final memId in memIds)
                      SizedBox(
                        width: tileWidth,
                        child: ActCounterTile(memId),
                      ),
                  ],
                );
              },
            ),
          );
        },
      );
}
