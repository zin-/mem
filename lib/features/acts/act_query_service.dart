import 'package:drift/drift.dart';
import 'package:mem/databases/database.dart' hide Act, Target;
import 'package:mem/databases/database.dart' as drift_schema;
import 'package:mem/databases/table_definitions/acts.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/acts/act_service.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/list/list_period_count.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/today_act_count.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/singleton.dart';

Expression<bool> actExcludingSkippedForPerformance(Acts t) =>
    t.actKind.isNull() | t.actKind.equals(ActKind.skipped.name).not();

class ActQueryService {
  AppDatabase get _db => DriftDatabaseAccessor().driftDatabase;

  Future<int> countByMemIdIs(MemId memId) => v(
        () async {
          final countExpr = countAll();
          final query = _db.selectOnly(_db.acts)..addColumns([countExpr]);
          if (memId != null) {
            query.where(_db.acts.memId.equals(memId));
          }
          final row = await query.getSingle();
          return row.read(countExpr) ?? 0;
        },
        {
          'memId': memId,
        },
      );

  Future<int> activeCount() => v(
        () async {
          final countExpr = countAll();
          final row = await (_db.selectOnly(_db.acts)
                ..addColumns([countExpr])
                ..where(
                  _db.acts.start.isNotNull() & _db.acts.end.isNull(),
                ))
              .getSingle();
          return row.read(countExpr) ?? 0;
        },
      );

  Future<List<ActEntity>> fetchLatestAndPausedByMemIds(Iterable<int>? memIds) =>
      v(
        () async {
          var query = _db.select(_db.acts)
            ..where((t) => t.pausedAt.isNotNull());
          if (memIds != null) {
            query = query..where((t) => t.memId.isIn(memIds));
          }
          final rows = await query.get();
          final latestByMemId = <int, drift_schema.Act>{};
          for (final row in rows) {
            final existing = latestByMemId[row.memId];
            final rowStart = row.start;
            if (existing == null) {
              latestByMemId[row.memId] = row;
              continue;
            }
            final existingStart = existing.start;
            if (existingStart == null) {
              latestByMemId[row.memId] = row;
              continue;
            }
            if (rowStart == null) continue;
            if (rowStart.isAfter(existingStart)) {
              latestByMemId[row.memId] = row;
            }
          }
          return latestByMemId.values.map(ActEntity.fromTuple).toList();
        },
        {'memIds': memIds},
      );

  Future<ActEntity?> fetchLatestByMemIds(int memId) => v(
        () async {
          final rows = await (_db.select(_db.acts)
                ..where((t) => t.memId.equals(memId))
                ..orderBy([(t) => OrderingTerm.desc(t.start)])
                ..limit(1))
              .get();
          return rows.isEmpty ? null : ActEntity.fromTuple(rows.first);
        },
        {'memId': memId},
      );

  Future<ListWithTotalCount<ActEntity>> fetchPaging(
    int? memId,
    int offset,
    int limit,
  ) =>
      v(
        () async {
          var query = _db.select(_db.acts);
          if (memId != null) {
            query = query..where((t) => t.memId.equals(memId));
          }
          final rows = await (query
                ..orderBy([(t) => OrderingTerm.desc(t.start)])
                ..limit(limit, offset: offset))
              .get();
          return ListWithTotalCount(
            rows.map(ActEntity.fromTuple).toList(),
            await countByMemIdIs(memId),
          );
        },
        {
          'memId': memId,
          'offset': offset,
          'limit': limit,
        },
      );

  Future<int> countByMemIdAndPeriod(
    int memId,
    DateAndTimePeriod? period,
  ) =>
      v(
        () async {
          final countExpr = countAll();
          final row = await (_db.selectOnly(_db.acts)
                ..addColumns([countExpr])
                ..where(_actsInPeriod(_db.acts, [memId], period)))
              .getSingle();
          return row.read(countExpr) ?? 0;
        },
        {
          'memId': memId,
          'period': period,
        },
      );

  Future<List<ActEntity>> fetchByMemIdAndPeriod(
    int memId,
    DateAndTimePeriod? period,
  ) =>
      fetchByMemIds([memId], period);

  Future<List<ActEntity>> fetchByMemIds(
    Iterable<int> memIds,
    DateAndTimePeriod? period,
  ) =>
      v(
        () async {
          final list = memIds.toSet().toList();
          if (list.isEmpty) return [];
          final rows = await (_db.select(_db.acts)
                ..where((t) => _actsInPeriod(t, list, period)))
              .get();
          return rows.map(ActEntity.fromTuple).toList();
        },
        {
          'memIds': memIds,
          'period': period,
        },
      );

  Expression<bool> _actsInPeriod(
    Acts table,
    Iterable<int> memIds,
    DateAndTimePeriod? period,
  ) {
    final matched =
        table.memId.isIn(memIds) & actExcludingSkippedForPerformance(table);
    if (period is! WithStartAndEnd) {
      return matched;
    }
    return matched &
        table.start.isBiggerOrEqualValue(period.start) &
        table.start.isSmallerThanValue(period.end);
  }

  Future<List<ActEntity>> fetchFinishedStartedAround({
    required DateTime since,
    required DateTime until,
  }) =>
      v(
        () async {
          final rows = await (_db.select(_db.acts)
                ..where(
                  (t) =>
                      t.actKind.equals(ActKind.finished.name) &
                      (t.startIsAllDay.isNull() |
                          t.startIsAllDay.equals(false)) &
                      t.start.isBiggerOrEqualValue(since) &
                      t.start.isSmallerOrEqualValue(until),
                )
                ..orderBy([(t) => OrderingTerm.desc(t.end)]))
              .get();
          return rows.map(ActEntity.fromTuple).toList();
        },
        {
          'since': since,
          'until': until,
        },
      );

  Future<Act?> resolveScheduleAnchorForNotifications({
    required int memId,
    required Act? latestAct,
    Act? scheduleAnchorAct,
  }) =>
      v(
        () async {
          var anchor = scheduleAnchorAct;
          if (latestAct?.isSkipped == true && anchor == null) {
            anchor = await fetchScheduleAnchorByMemIds(memId)
                .then((v) => v?.toDomain());
          }
          return scheduleAnchorForNotifications(
            latestAct: latestAct,
            scheduleAnchorAct: anchor,
          );
        },
        {
          'memId': memId,
          'latestAct': latestAct,
          'scheduleAnchorAct': scheduleAnchorAct,
        },
      );

  Future<ActEntity?> fetchScheduleAnchorByMemIds(int memId) async =>
      (await fetchScheduleAnchorsByMemIds([memId]))[memId];

  Future<Map<int, ActEntity>> fetchScheduleAnchorsByMemIds(
    Iterable<int> memIds,
  ) =>
      v(
        () async {
          final list = memIds.toSet().toList();
          if (list.isEmpty) return {};
          final rows = await (_db.select(_db.acts)
                ..where(
                  (t) =>
                      t.memId.isIn(list) & actExcludingSkippedForPerformance(t),
                )
                ..orderBy([(t) => OrderingTerm.desc(t.start)]))
              .get();
          final out = <int, ActEntity>{};
          for (final row in rows) {
            out.putIfAbsent(row.memId, () => ActEntity.fromTuple(row));
          }
          return out;
        },
        {'memIds': memIds},
      );

  Future<TodayActCount?> todayActCount({
    required int memId,
    required DateAndTimePeriod period,
    Target? target,
    TargetRepository? targets,
  }) =>
      v(
        () async {
          Target? resolved = target;
          if (resolved == null) {
            final rows =
                await (targets ?? TargetRepository()).shipByMemId(memId);
            if (rows.isNotEmpty) {
              resolved = rows.first.toDomain();
            }
          }
          final count = await countByMemIdAndPeriod(memId, period);
          return TodayActCount.of(resolved, count);
        },
        {
          'memId': memId,
          'period': period,
          'target': target,
        },
      );

  Future<Map<int, int>> listPeriodCountsByMemId({
    required Iterable<
            ({
              int id,
              Target? target,
              DateAndTimePeriod? period,
            })>
        mems,
  }) =>
      v(
        () async {
          // ListPeriodCount.of は件数を見ない。判定だけに渡す
          const ignoredCount = 0;
          final counted = <({int id, DateAndTimePeriod period})>[];
          for (final mem in mems) {
            final period = mem.period;
            if (period == null) continue;
            if (ListPeriodCount.of(target: mem.target, value: ignoredCount) ==
                null) {
              continue;
            }
            counted.add((id: mem.id, period: period));
          }
          if (counted.isEmpty) return {};

          final rows = await fetchByMemIds(
            counted.map((mem) => mem.id),
            _countRange(counted.map((mem) => mem.period)),
          );
          final rowsByMemId = <int, List<ActEntity>>{};
          for (final row in rows) {
            final memId = row.memId;
            if (memId == null) continue;
            (rowsByMemId[memId] ??= []).add(row);
          }

          final counts = <int, int>{};
          for (final mem in counted) {
            counts[mem.id] = _countInPeriod(
              rowsByMemId[mem.id] ?? const [],
              mem.period,
            );
          }
          return counts;
        },
        {
          'mems': mems,
        },
      );

  DateAndTimePeriod? _countRange(Iterable<DateAndTimePeriod> periods) {
    if (periods.any((period) => period is! WithStartAndEnd)) {
      return null;
    }
    DateAndTime? start;
    DateAndTime? end;
    for (final period in periods) {
      final bounded = period as WithStartAndEnd;
      if (start == null || bounded.start.isBefore(start)) {
        start = bounded.start;
      }
      if (end == null || bounded.end.isAfter(end)) {
        end = bounded.end;
      }
    }
    if (start == null || end == null) return null;
    return DateAndTimePeriod(start: start, end: end);
  }

  int _countInPeriod(Iterable<ActEntity> acts, DateAndTimePeriod period) {
    if (period is! WithStartAndEnd) return acts.length;
    var count = 0;
    for (final act in acts) {
      final start = act.start;
      if (start != null && period.includesStart(start)) count++;
    }
    return count;
  }

  ActQueryService._();

  factory ActQueryService() => Singleton.of(() => ActQueryService._());
}
