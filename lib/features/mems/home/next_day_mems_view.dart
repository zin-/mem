import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/home_mems_card.dart';
import 'package:mem/features/mems/home/upcoming_mems.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';

class NextDayMemsView extends ConsumerWidget {
  const NextDayMemsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final mems = ref.watch(nextDayMemsProvider);
          final startOfToday = DateTimeExt.startOfToday(
            ref.watch(preferenceProvider(startOfDayKey)),
          );
          final section =
              mems.isEmpty ? null : mems.first.memListSectionDate(startOfToday);
          return HomeMemsCard(
            mems,
            title: section == null
                ? null
                : MaterialLocalizations.of(context).formatMediumDate(section),
          );
        },
      );
}
