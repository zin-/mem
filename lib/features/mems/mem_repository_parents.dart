part of 'mem_repository.dart';

mixin MemRepositoryParents on DriftRepository {
  Future<MemParent> receiveParent(MemParent domain) => v(
        () async {
          await _rejectParentCycle(domain.memId, domain.parentMemId);
          return _insertParent(domain);
        },
        {'domain': domain},
      );

  Future<MemParent?> shipParentByMemId(int memId) => v(
        () async {
          final row = await (driftDb.select(driftDb.memParents)
                ..where((t) => t.memId.equals(memId)))
              .getSingleOrNull();
          return row == null ? null : _memParentFrom(row);
        },
        {'memId': memId},
      );

  Future<List<MemParent>> shipChildrenByParentMemId(int parentMemId) => v(
        () async {
          final rows = await (driftDb.select(driftDb.memParents)
                ..where((t) => t.parentMemId.equals(parentMemId)))
              .get();
          return rows.map(_memParentFrom).toList();
        },
        {'parentMemId': parentMemId},
      );

  Future<Set<int>> shipParentMemIdsWithUndoneChildren() => v(
        () async {
          final parentMemId = driftDb.memParents.parentMemId;
          final rows = await (driftDb.selectOnly(driftDb.memParents)
                ..addColumns([parentMemId])
                ..join([
                  drift.innerJoin(
                    driftDb.mems,
                    driftDb.mems.id.equalsExp(driftDb.memParents.memId),
                  ),
                ])
                ..where(
                  driftDb.mems.doneAt.isNull() &
                      driftDb.mems.archivedAt.isNull(),
                ))
              .get();
          return rows.map((row) => row.read(parentMemId)!).toSet();
        },
      );

  Future<List<MemParent>> wasteParents({int? memId}) => v(
        () async {
          var query = driftDb.delete(driftDb.memParents);
          if (memId != null) {
            query = query..where((t) => t.memId.equals(memId));
          }
          final deleted = await query.goAndReturn();
          return deleted.map(_memParentFrom).toList();
        },
        {'memId': memId},
      );

  Future<MemParent> replaceParent(MemParent domain) => v(
        () async {
          await _rejectParentCycle(domain.memId, domain.parentMemId);
          await wasteParents(memId: domain.memId);
          return _insertParent(domain);
        },
        {'domain': domain},
      );

  Future<MemParent> _insertParent(MemParent parent) async {
    final inserted = await driftDb.into(driftDb.memParents).insertReturning(
          drift_schema.MemParentsCompanion(
            memId: drift.Value(parent.memId),
            parentMemId: drift.Value(parent.parentMemId),
            createdAt: drift.Value(DateTime.now()),
          ),
        );
    return _memParentFrom(inserted);
  }

  MemParent _memParentFrom(drift_schema.MemParent row) => MemParent(
        memId: row.memId,
        parentMemId: row.parentMemId,
      );

  Future<void> _rejectParentCycle(int memId, int parentMemId) async {
    if (memId == parentMemId) {
      throw ArgumentError('mem cannot be its own parent');
    }
    var cursor = parentMemId;
    final seen = <int>{memId, parentMemId};
    while (true) {
      final parent = await shipParentByMemId(cursor);
      if (parent == null) return;
      cursor = parent.parentMemId;
      if (!seen.add(cursor)) {
        throw ArgumentError('parent cycle');
      }
    }
  }
}
