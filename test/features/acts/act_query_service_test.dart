import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Act, Target;
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/acts_summary.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/singleton.dart';

void main() {
  group('ActQueryService', () {
    late AppDatabase db;
    late ActQueryService query;

    setUp(() async {
      db = AppDatabase.memory();
      await Migrator(db).createAll();
      DriftDatabaseAccessor.reset();
      Singleton.override<DriftDatabaseAccessor>(
        DriftDatabaseAccessor.withDatabase(db),
      );
      query = ActQueryService();
    });

    tearDown(() async {
      await db.close();
      DriftDatabaseAccessor.reset();
    });

    Future<int> insertMem() async {
      final now = DateTime.now();
      return (await db.into(db.mems).insertReturning(
                MemsCompanion.insert(name: 'm', createdAt: now),
              ))
          .id;
    }

    Future<void> insertAct({
      required int memId,
      required DateTime start,
      String? actKind,
    }) async {
      final now = DateTime.now();
      await db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: now,
              start: Value(start),
              end: Value(start.add(const Duration(hours: 1))),
              actKind: Value(actKind),
            ),
          );
    }

    test('fetchLatestByMemIds returns latest row regardless of act_kind',
        () async {
      final memId = await insertMem();
      final base = DateTime(2024, 6, 1, 12);
      await insertAct(
        memId: memId,
        start: base,
        actKind: 'finished',
      );
      await insertAct(
        memId: memId,
        start: base.add(const Duration(days: 1)),
        actKind: 'skipped',
      );

      final latest = await query.fetchLatestByMemIds(memId);

      expect(latest?.actKind, ActKind.skipped);
    });

    test('actExcludingSkippedForPerformance omits skipped only', () async {
      final memId = await insertMem();
      await insertAct(memId: memId, start: DateTime(2024, 6, 1, 10));
      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 2, 10),
        actKind: 'finished',
      );
      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 3, 10),
        actKind: 'skipped',
      );

      final rows = await (db.select(db.acts)
            ..where(
              (t) =>
                  t.memId.equals(memId) & actExcludingSkippedForPerformance(t),
            )
            ..orderBy([(t) => OrderingTerm.desc(t.start)]))
          .get();

      expect(rows, hasLength(2));
      expect(
        rows.map(ActEntity.fromTuple).map((e) => e.actKind).toSet(),
        {null, ActKind.finished},
      );
    });

    test('fetchPaging includes skipped rows', () async {
      final memId = await insertMem();
      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 1, 10),
        actKind: 'skipped',
      );

      final page = await query.fetchPaging(memId, 0, 10);

      expect(page.list, hasLength(1));
      expect(page.list.single.actKind, ActKind.skipped);
      expect(page.totalCount, 1);
    });

    test('chart aggregation excludes skipped acts', () async {
      final memId = await insertMem();
      await insertAct(memId: memId, start: DateTime(2024, 6, 1, 10));
      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 2, 10),
        actKind: 'finished',
      );
      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 3, 10),
        actKind: 'skipped',
      );

      final rows = await (db.select(db.acts)
            ..where(
              (t) =>
                  t.memId.equals(memId) & actExcludingSkippedForPerformance(t),
            ))
          .get();
      final acts =
          rows.map(ActEntity.fromTuple).map((e) => e.toDomain()).toList();
      final summary = ActsSummary(acts, AggregationType.count);

      expect(acts, hasLength(2));
      expect(summary.getValue(acts), 2);
    });

    test('fetchScheduleAnchorByMemIds returns latest non-skipped act',
        () async {
      final memId = await insertMem();
      final finishStart = DateTime(2024, 6, 1, 10);
      final skipStart = DateTime(2024, 6, 3, 10);
      await insertAct(
        memId: memId,
        start: finishStart,
        actKind: 'finished',
      );
      await insertAct(
        memId: memId,
        start: skipStart,
        actKind: 'skipped',
      );

      final anchor = await query.fetchScheduleAnchorByMemIds(memId);

      expect(anchor?.actKind, ActKind.finished);
      expect(anchor?.start?.day, finishStart.day);
    });

    test('fetchScheduleAnchorsByMemIds batch returns anchor per skipped mem',
        () async {
      final memId = await insertMem();
      final finishStart = DateTime(2024, 6, 1, 10);
      await insertAct(
        memId: memId,
        start: finishStart,
        actKind: 'finished',
      );
      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 3, 10),
        actKind: 'skipped',
      );

      final anchors = await query.fetchScheduleAnchorsByMemIds([memId]);

      expect(anchors, hasLength(1));
      expect(anchors[memId]?.actKind, ActKind.finished);
    });

    test(
        'resolveScheduleAnchorForNotifications fetches anchor when latest is skipped',
        () async {
      final memId = await insertMem();
      final finishStart = DateTime(2024, 6, 1, 10);
      final skipStart = DateTime(2024, 6, 3, 10);
      await insertAct(
        memId: memId,
        start: finishStart,
        actKind: 'finished',
      );
      await insertAct(
        memId: memId,
        start: skipStart,
        actKind: 'skipped',
      );

      final latest = (await query.fetchLatestByMemIds(memId))?.toDomain();

      final resolved = await query.resolveScheduleAnchorForNotifications(
        memId: memId,
        latestAct: latest,
      );

      expect(resolved?.actKind, ActKind.finished);
      expect(resolved?.period?.start?.day, finishStart.day);
    });

    test('resolveScheduleAnchorForNotifications uses provided anchor',
        () async {
      final anchor = Act.by(
        1,
        startWhen: DateAndTime(2024, 6, 1),
        endWhen: DateAndTime(2024, 6, 1, 1),
        completionKind: ActKind.finished,
      );
      final latest = Act.by(
        0,
        startWhen: DateAndTime(2024, 6, 3),
        endWhen: DateAndTime(2024, 6, 3, 1),
        completionKind: ActKind.skipped,
      );

      final resolved = await query.resolveScheduleAnchorForNotifications(
        memId: 0,
        latestAct: latest,
        scheduleAnchorAct: anchor,
      );

      expect(resolved, same(anchor));
    });

    test('activeCount counts started acts that have no end', () async {
      final memId = await insertMem();

      expect(await query.activeCount(), 0);

      await insertAct(memId: memId, start: DateTime(2024, 6, 1, 10));
      await db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: DateTime.now(),
            ),
          );
      await db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: DateTime.now(),
              start: Value(DateTime(2024, 6, 2, 10)),
            ),
          );
      await db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: DateTime.now(),
              start: Value(DateTime(2024, 6, 3, 10)),
            ),
          );

      expect(await query.activeCount(), 2);
    });

    test(
        'fetchLatestAndPausedByMemIds keeps the newest paused start for the given mems',
        () async {
      final memId = await insertMem();
      final otherMemId = await insertMem();
      final pausedAt = DateTime(2024, 6, 1, 9);
      final newest = DateTime(2024, 6, 5, 10);

      Future<void> insertPaused({
        required int memId,
        DateTime? start,
      }) =>
          db.into(db.acts).insert(
                ActsCompanion.insert(
                  memId: memId,
                  createdAt: DateTime.now(),
                  start: Value(start),
                  pausedAt: Value(pausedAt),
                ),
              );

      await db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: DateTime.now(),
              start: Value(DateTime(2024, 6, 9, 10)),
            ),
          );
      await insertPaused(memId: memId);
      await insertPaused(memId: memId);
      await insertPaused(memId: memId, start: DateTime(2024, 6, 3, 10));
      await insertPaused(memId: memId);
      await insertPaused(memId: memId, start: DateTime(2024, 6, 2, 10));
      await insertPaused(memId: memId, start: newest);
      await insertPaused(
        memId: otherMemId,
        start: DateTime(2024, 6, 8, 10),
      );

      final filtered = await query.fetchLatestAndPausedByMemIds([memId]);

      expect(filtered, hasLength(1));
      expect(filtered.single.memId, memId);
      expect(
        filtered.single.start,
        DateAndTime.from(newest, timeOfDay: newest),
      );

      final all = await query.fetchLatestAndPausedByMemIds(null);

      expect(all.map((act) => act.memId).toSet(), {memId, otherMemId});
      expect(
        all.singleWhere((act) => act.memId == memId).start,
        DateAndTime.from(newest, timeOfDay: newest),
      );
    });

    test(
        'fetchByMemIds returns non-skipped acts of the given mems, including the start and excluding the end',
        () async {
      final memId = await insertMem();
      final otherIncluded = await insertMem();
      final excludedMem = await insertMem();
      // 期間の開始。start は含む
      final periodStart = DateTime(2024, 6, 2);
      // 期間の中
      final inside = DateTime(2024, 6, 2, 10);
      // 期間の終了。end は含まない
      final periodEnd = DateTime(2024, 6, 3);
      await insertAct(memId: memId, start: periodStart);
      await insertAct(
        memId: memId,
        start: inside,
        actKind: 'finished',
      );
      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 2, 15),
        actKind: 'skipped',
      );
      await insertAct(
        memId: memId,
        start: periodStart.subtract(const Duration(hours: 1)),
      );
      await insertAct(memId: memId, start: periodEnd);
      await insertAct(
        memId: otherIncluded,
        start: inside,
        actKind: 'finished',
      );
      await insertAct(
        memId: excludedMem,
        start: inside,
        actKind: 'finished',
      );

      final rows = await query.fetchByMemIds(
        {memId, otherIncluded},
        DateAndTimePeriod(
          start: DateAndTime.from(periodStart),
          end: DateAndTime.from(periodEnd),
        ),
      );

      expect(
        rows.map((row) => (row.memId, row.start)).toSet(),
        {
          (memId, DateAndTime.from(periodStart, timeOfDay: periodStart)),
          (memId, DateAndTime.from(inside, timeOfDay: inside)),
          (
            otherIncluded,
            DateAndTime.from(inside, timeOfDay: inside),
          ),
        },
      );
    });

    test(
        'fetchByMemIds with null period returns non-skipped acts of the given mems regardless of date',
        () async {
      final memId = await insertMem();
      final otherIncluded = await insertMem();
      final excludedMem = await insertMem();
      final early = DateTime(2020, 1, 1, 10);
      final later = DateTime(2026, 12, 31, 10);
      await insertAct(memId: memId, start: early);
      await insertAct(
        memId: otherIncluded,
        start: later,
        actKind: 'finished',
      );
      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 3, 10),
        actKind: 'skipped',
      );
      await insertAct(
        memId: excludedMem,
        start: DateTime(2024, 6, 2, 10),
        actKind: 'finished',
      );

      final rows = await query.fetchByMemIds(
        {memId, otherIncluded},
        null,
      );

      expect(rows.map((row) => row.memId).toSet(), {memId, otherIncluded});
      expect(
        rows.map((row) => row.actKind).toSet(),
        {null, ActKind.finished},
      );
      expect(
        rows.map((row) => row.start?.year).toSet(),
        {early.year, later.year},
      );
    });

    test('fetchByMemIds with no mem ids returns empty', () async {
      final memId = await insertMem();
      await insertAct(memId: memId, start: DateTime(2024, 6, 2, 10));

      final rows = await query.fetchByMemIds(const {}, null);

      expect(rows, isEmpty);
    });

    test('countByMemIdAndPeriod counts non-skipped acts inside the range',
        () async {
      final memId = await insertMem();
      final otherMemId = await insertMem();
      await insertAct(memId: memId, start: DateTime(2024, 6, 2, 10));
      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 2, 12),
        actKind: 'finished',
      );
      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 2, 15),
        actKind: 'skipped',
      );
      await insertAct(memId: memId, start: DateTime(2024, 6, 1, 10));
      await insertAct(memId: otherMemId, start: DateTime(2024, 6, 2, 11));

      final count = await query.countByMemIdAndPeriod(
        memId,
        DateAndTimePeriod(
          start: DateAndTime(2024, 6, 2),
          end: DateAndTime(2024, 6, 3),
        ),
      );

      expect(count, 2);
    });

    test(
        'fetchFinishedStartedAround returns finished non-all-day acts whose start is between since and until',
        () async {
      final memId = await insertMem();
      final otherMemId = await insertMem();
      final since = DateTime(2026, 1, 2);
      final until = DateTime(2026, 1, 30, 14, 30);

      Set<DateTime> startedAt(Iterable<ActEntity> rows) => {
            for (final row in rows)
              DateTime(
                row.start!.year,
                row.start!.month,
                row.start!.day,
                row.start!.hour,
                row.start!.minute,
              ),
          };

      Future<void> finished(int id, DateTime start) => insertAct(
            memId: id,
            start: start,
            actKind: 'finished',
          );

      await finished(memId, until);
      await finished(memId, since);
      await finished(otherMemId, DateTime(2026, 1, 15, 3, 15));
      await finished(memId, DateTime(2026, 1, 20, 23, 59));
      await finished(memId, since.subtract(const Duration(minutes: 1)));
      await finished(memId, until.add(const Duration(minutes: 1)));
      await insertAct(
        memId: memId,
        start: DateTime(2026, 1, 10, 14),
        actKind: 'skipped',
      );
      await insertAct(memId: memId, start: DateTime(2026, 1, 11, 14));
      await db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: DateTime.now(),
              start: Value(DateTime(2026, 1, 12, 14, 30)),
              startIsAllDay: const Value(true),
              end: Value(DateTime(2026, 1, 12, 15, 30)),
              actKind: const Value('finished'),
            ),
          );

      final rows = await query.fetchFinishedStartedAround(
        since: since,
        until: until,
      );

      expect(rows.map((row) => row.memId).toSet(), {memId, otherMemId});
      expect(
        startedAt(rows),
        {
          until,
          since,
          DateTime(2026, 1, 15, 3, 15),
          DateTime(2026, 1, 20, 23, 59),
        },
      );
    });

    test(
        'fetchActiveOrPaused omits finished acts and returns only acts whose getter is true',
        () async {
      final memId = await insertMem();
      final activeStart = DateTime(2024, 6, 2, 11);
      final pausedAt = DateTime(2024, 6, 3, 12);
      final now = DateTime.now();

      await insertAct(
        memId: memId,
        start: DateTime(2024, 6, 1, 10),
        actKind: 'finished',
      );
      await db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: now,
              start: Value(DateTime(2024, 6, 4, 9)),
              end: Value(DateTime(2024, 6, 4, 10)),
              pausedAt: Value(DateTime(2024, 6, 4, 9, 30)),
              actKind: const Value('finished'),
            ),
          );
      await db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: now,
              start: Value(activeStart),
            ),
          );
      await db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: now,
              pausedAt: Value(pausedAt),
            ),
          );

      final rows = await query.fetchActiveOrPaused();

      expect(rows, hasLength(2));
      expect(
        rows.map((row) => row.toDomain().isActiveOrPaused),
        everyElement(isTrue),
      );
      expect(
        rows.map((row) => row.start ?? row.pausedAt).toSet(),
        {activeStart, pausedAt},
      );
    });

    test(
        'listPeriodCountsByMemId counts two mems in different periods, omits out of range, skipped, and other mems, keeps zero, and skips a null period',
        () async {
      final earlyMemId = await insertMem();
      final laterMemId = await insertMem();
      final emptyMemId = await insertMem();
      final nullPeriodMemId = await insertMem();
      final otherMemId = await insertMem();
      // 早い期間の開始。start は含む
      final earlyStart = DateTime(2024, 6, 2);
      // 早い期間の中
      final earlyInside = DateTime(2024, 6, 2, 10);
      // 早い期間の中。skipped なので数えない
      final earlySkipped = DateTime(2024, 6, 2, 15);
      // 早い期間の終了。end は含まない
      final earlyEnd = DateTime(2024, 6, 3);
      // 遅い期間の開始。start は含む
      final laterStart = DateTime(2024, 6, 4);
      // 遅い期間の中
      final laterInside = DateTime(2024, 6, 5, 8);
      // 遅い期間の終了。end は含まない
      final laterEnd = DateTime(2024, 6, 6);
      // 時間。開始の直前なので、その期間には入らない
      const hourBeforeStart = 1;
      // 件。開始とその中。終了、開始前、skipped は含まない
      const earlyCount = 2;
      // 件。遅い期間の中だけ
      const laterCount = 1;
      // 件。act が無い mem もキーは残す
      const emptyCount = 0;

      await insertAct(memId: earlyMemId, start: earlyStart);
      await insertAct(
        memId: earlyMemId,
        start: earlyInside,
        actKind: 'finished',
      );
      await insertAct(
        memId: earlyMemId,
        start: earlySkipped,
        actKind: 'skipped',
      );
      await insertAct(
        memId: earlyMemId,
        start: earlyStart.subtract(const Duration(hours: hourBeforeStart)),
      );
      await insertAct(memId: earlyMemId, start: earlyEnd);
      await insertAct(
        memId: laterMemId,
        start: laterInside,
        actKind: 'finished',
      );
      // 早い期間の中。遅い期間の外なので、遅い mem では数えない
      await insertAct(memId: laterMemId, start: earlyInside);
      await insertAct(
        memId: otherMemId,
        start: earlyInside,
        actKind: 'finished',
      );
      await insertAct(memId: nullPeriodMemId, start: earlyInside);

      DateAndTimePeriod periodOf(DateTime start, DateTime end) =>
          DateAndTimePeriod(
            start: DateAndTime.from(start),
            end: DateAndTime.from(end),
          );

      final counts = await query.listPeriodCountsByMemId(
        mems: [
          (
            id: earlyMemId,
            period: periodOf(earlyStart, earlyEnd),
          ),
          (
            id: laterMemId,
            period: periodOf(laterStart, laterEnd),
          ),
          (
            id: emptyMemId,
            period: periodOf(earlyStart, earlyEnd),
          ),
          (
            id: nullPeriodMemId,
            period: null,
          ),
        ],
      );

      expect(
        counts,
        {
          earlyMemId: earlyCount,
          laterMemId: laterCount,
          emptyMemId: emptyCount,
        },
      );
    });

    test('listPeriodCountsByMemId skips a mem when the period is null',
        () async {
      final memId = await insertMem();

      final counts = await query.listPeriodCountsByMemId(
        mems: [
          (
            id: memId,
            period: null,
          ),
        ],
      );

      expect(counts, isEmpty);
    });

    test('listPeriodCountsByMemId returns an empty map when given no mems',
        () async {
      final counts = await query.listPeriodCountsByMemId(
        mems: const [],
      );

      expect(counts, isEmpty);
    });

    test('listPeriodCountsByMemId counts one mem', () async {
      final memId = await insertMem();
      // 期間の開始。start は含む
      final start = DateTime(2024, 6, 2);
      // 期間の中
      final inside = DateTime(2024, 6, 2, 10);
      // 期間の終了。end は含まない
      final end = DateTime(2024, 6, 3);
      // 件。期間の中の1件
      const oneAct = 1;

      await insertAct(memId: memId, start: inside, actKind: 'finished');

      final counts = await query.listPeriodCountsByMemId(
        mems: [
          (
            id: memId,
            period: DateAndTimePeriod(
              start: DateAndTime.from(start),
              end: DateAndTime.from(end),
            ),
          ),
        ],
      );

      expect(counts, {memId: oneAct});
    });

    test(
        'listPeriodCountsByMemId uses the later period when the same id is repeated',
        () async {
      final memId = await insertMem();
      // 先の期間の開始。start は含む
      final earlyStart = DateTime(2024, 6, 2);
      // 先の期間の中
      final earlyInside = DateTime(2024, 6, 2, 10);
      // 先の期間の終了。end は含まない
      final earlyEnd = DateTime(2024, 6, 3);
      // 後の期間の開始。start は含む
      final laterStart = DateTime(2024, 6, 4);
      // 後の期間の中
      final laterInside = DateTime(2024, 6, 5, 8);
      // 後の期間の終了。end は含まない
      final laterEnd = DateTime(2024, 6, 6);
      // 件。後の期間の中だけ。先の期間の2件にはならない
      const laterCount = 1;

      await insertAct(memId: memId, start: earlyStart);
      await insertAct(memId: memId, start: earlyInside);
      await insertAct(
        memId: memId,
        start: laterInside,
        actKind: 'finished',
      );

      DateAndTimePeriod periodOf(DateTime start, DateTime end) =>
          DateAndTimePeriod(
            start: DateAndTime.from(start),
            end: DateAndTime.from(end),
          );

      final counts = await query.listPeriodCountsByMemId(
        mems: [
          (
            id: memId,
            period: periodOf(earlyStart, earlyEnd),
          ),
          (
            id: memId,
            period: periodOf(laterStart, laterEnd),
          ),
        ],
      );

      expect(counts, {memId: laterCount});
    });
  });
}
