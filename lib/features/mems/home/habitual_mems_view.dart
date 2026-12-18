import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/habitual_mems.dart';
import 'package:mem/features/mems/home/habitual_rank_label.dart';
import 'package:mem/features/mems/home/home_mems_card.dart';

class HabitualMemsView extends ConsumerWidget {
  const HabitualMemsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final habitualMems = ref.watch(shownHabitualMemsProvider);
          final rankByMemId = {
            for (final habitual in habitualMems) habitual.mem.id: habitual.rank,
          };
          return HomeMemsCard(
            [for (final habitual in habitualMems) habitual.mem],
            icon: Icons.schedule,
            subtitle: (mem) => HabitualRankLabel(rankByMemId[mem.id]!),
          );
        },
      );
}
