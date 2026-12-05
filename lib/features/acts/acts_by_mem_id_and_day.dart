import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'acts_by_mem_id_and_day.g.dart';

@riverpod
Future<List<Act>> actsByMemIdAndDay(
  Ref ref,
  int memId,
  DateTime day,
) =>
    v(
      () async {
        ref.watch(
          actEntitiesProvider.select((acts) => revisionOfMemActs(acts, memId)),
        );
        final startOfDay = ref.watch(preferenceProvider(startOfDayKey));
        final acts = await ActQueryService().fetchByMemIdAndPeriod(
          memId,
          day.dayPeriod(startOfDay),
        );
        return [for (final act in acts) act.toDomain()];
      },
      {
        'memId': memId,
        'day': day,
      },
    );
