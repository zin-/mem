import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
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
        final startOfDay = ref.watch(preferenceProvider(startOfDayKey));
        final period = day.dayPeriod(startOfDay);
        return actsByMemIdAndPeriod(
          ref,
          memId,
          period.start,
          period.end,
        );
      },
      {
        'memId': memId,
        'day': day,
      },
    );

@riverpod
Future<List<Act>> actsByMemIdAndPeriod(
  Ref ref,
  int memId,
  DateTime start,
  DateTime end,
) =>
    v(
      () async {
        ref.watch(
          actEntitiesProvider.select((acts) => revisionOfMemActs(acts, memId)),
        );
        final acts = await ActQueryService().fetchByMemIds(
          {memId},
          DateAndTimePeriod(
            start: DateAndTime.from(start, timeOfDay: start),
            end: DateAndTime.from(end, timeOfDay: end),
          ),
        );
        return [for (final act in acts) act.toDomain()];
      },
      {
        'memId': memId,
        'start': start,
        'end': end,
      },
    );
