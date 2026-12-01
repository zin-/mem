part of 'mem_repository.dart';

mixin MemRepositoryActs on DriftRepository {
  Future<List<MemEntity>> _attachLatestActs(List<MemEntity> mems) async {
    final latestByMemId = await _latestActRowsByMemId(mems.map((m) => m.id));
    final withLatest = mems.map((m) {
      final row = latestByMemId[m.id];
      if (row == null) return m;
      return m.updatedWith(
        latestAct: () => ActEntity.fromTuple(row).toDomain(),
      );
    }).toList();
    return _attachScheduleAnchorsForSkippedOnly(withLatest);
  }

  Future<List<MemEntity>> _attachScheduleAnchorsForSkippedOnly(
    List<MemEntity> mems,
  ) async {
    final skippedMemIds = mems
        .where((m) => m.latestAct?.isSkipped == true)
        .map((m) => m.id)
        .toList();
    if (skippedMemIds.isEmpty) return mems;

    final anchorsByMemId =
        await ActQueryService().fetchScheduleAnchorsByMemIds(skippedMemIds);

    return mems.map((m) {
      if (m.latestAct?.isSkipped != true) return m;
      final anchor = anchorsByMemId[m.id];
      if (anchor == null) return m;
      return m.updatedWith(
        scheduleAnchorAct: () => anchor.toDomain(),
      );
    }).toList();
  }

  Future<Map<int, drift_schema.Act>> _latestActRowsByMemId(
    Iterable<int> memIds,
  ) async {
    final list = memIds.toSet().toList();
    final out = <int, drift_schema.Act>{};
    for (var i = 0; i < list.length; i += _latestActPerMemChunkSize) {
      final end = math.min(i + _latestActPerMemChunkSize, list.length);
      final chunk = list.sublist(i, end);
      for (final entry in (await _selectLatestActsChunk(chunk)).entries) {
        out[entry.key] = entry.value;
      }
    }
    return out;
  }

  Future<Map<int, drift_schema.Act>> _selectLatestActsChunk(
    List<int> memIdsChunk,
  ) async {
    final placeholders = List.filled(memIdsChunk.length, '?').join(',');
    final vars = <drift.Variable<Object>>[
      ...memIdsChunk.map((id) => drift.Variable<int>(id)),
    ];

    final sql = '''
WITH ranked AS (
  SELECT
    id AS id,
    mem_id AS mem_id,
    ROW_NUMBER() OVER (
      PARTITION BY mem_id
      ORDER BY COALESCE(start, created_at) DESC, id DESC
    ) AS _rn
  FROM acts
  WHERE mem_id IN ($placeholders)
)
SELECT id
FROM ranked r
WHERE r._rn = 1
''';

    final rawRows = await driftDb.customSelect(sql, variables: vars).get();
    final ids = rawRows.map((row) => row.read<int>('id')).toList();
    if (ids.isEmpty) return {};

    final acts = await (driftDb.select(driftDb.acts)
          ..where((t) => t.id.isIn(ids)))
        .get();
    return {for (final a in acts) a.memId: a};
  }
}
