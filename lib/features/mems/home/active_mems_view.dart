import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/home/home_mems_card.dart';

class ActiveMemsView extends ConsumerWidget {
  const ActiveMemsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final grouped = ref.watch(activeMemsProvider);
          if (grouped == null) {
            return const SizedBox.shrink();
          }

          return HomeMemsCard(
            [...grouped.active, ...grouped.paused],
            icon: Icons.play_arrow,
          );
        },
      );
}
