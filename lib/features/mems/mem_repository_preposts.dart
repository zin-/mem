part of 'mem_repository.dart';

mixin MemRepositoryPrePosts on DriftRepository {
  Future<List<MemPrePostEntity>> shipPrePostsBySourceMemId(
    int? sourceMemId,
  ) =>
      v(
        () async {
          if (sourceMemId == null) return [];
          final bySource = await _prePostsBySourceMemId([sourceMemId]);
          return bySource[sourceMemId] ?? const <MemPrePostEntity>[];
        },
        {'sourceMemId': sourceMemId},
      );

  Future<MemPrePostEntity> receivePrePost(MemPrePost domain) => v(
        () async {
          final inserted =
              await driftDb.into(driftDb.memPrePosts).insertReturning(
                    convertIntoMemPrePostsInsertable(domain),
                  );
          return MemPrePostEntity.fromTuple(inserted);
        },
        {'domain': domain},
      );

  Future<MemPrePostEntity> replacePrePost(MemPrePostEntity entity) => v(
        () async {
          final updated = await (driftDb.update(driftDb.memPrePosts)
                ..where((t) => t.id.equals(entity.id)))
              .writeReturning(convertIntoMemPrePostsUpdateable(entity));
          return MemPrePostEntity.fromTuple(updated.single);
        },
        {'entity': entity},
      );

  Future<List<MemPrePostEntity>> wastePrePosts({int? sourceMemId}) => v(
        () async {
          var query = driftDb.delete(driftDb.memPrePosts);
          if (sourceMemId != null) {
            query = query..where((t) => t.sourceMemId.equals(sourceMemId));
          }
          final deleted = await query.goAndReturn();
          return deleted.map(MemPrePostEntity.fromTuple).toList();
        },
        {'sourceMemId': sourceMemId},
      );

  Future<Iterable<MemPrePostEntity>> archivePrePosts({
    int? relatedMemId,
    DateTime? archivedAt,
  }) =>
      v(
        () async {
          var query = driftDb.select(driftDb.memPrePosts);
          if (relatedMemId != null) {
            query = query
              ..where(
                (t) =>
                    t.sourceMemId.equals(relatedMemId) |
                    t.targetMemId.equals(relatedMemId),
              );
          }
          final entities =
              (await query.get()).map(MemPrePostEntity.fromTuple).toList();
          return Future.wait(
            entities.map(
              (e) => replacePrePost(
                MemPrePostEntity(
                  e.sourceMemId,
                  e.targetMemId,
                  e.minutes,
                  e.id,
                  e.createdAt,
                  e.updatedAt ?? DateTime.now(),
                  archivedAt ?? DateTime.now(),
                ),
              ),
            ),
          );
        },
        {
          'relatedMemId': relatedMemId,
          'archivedAt': archivedAt,
        },
      );

  Future<Iterable<MemPrePostEntity>> unarchivePrePosts({
    int? sourceMemId,
    int? targetMemId,
    int? relatedMemId,
  }) =>
      v(
        () async {
          var query = driftDb.select(driftDb.memPrePosts);
          if (relatedMemId != null) {
            query = query
              ..where(
                (t) =>
                    t.sourceMemId.equals(relatedMemId) |
                    t.targetMemId.equals(relatedMemId),
              );
          } else {
            if (sourceMemId != null) {
              query = query..where((t) => t.sourceMemId.equals(sourceMemId));
            }
            if (targetMemId != null) {
              query = query..where((t) => t.targetMemId.equals(targetMemId));
            }
          }
          final entities =
              (await query.get()).map(MemPrePostEntity.fromTuple).toList();
          return Future.wait(
            entities.map(
              (e) => replacePrePost(
                MemPrePostEntity(
                  e.sourceMemId,
                  e.targetMemId,
                  e.minutes,
                  e.id,
                  e.createdAt,
                  DateTime.now(),
                  null,
                ),
              ),
            ),
          );
        },
        {
          'sourceMemId': sourceMemId,
          'targetMemId': targetMemId,
          'relatedMemId': relatedMemId,
        },
      );

  Future<Map<int, List<MemPrePostEntity>>> _prePostsBySourceMemId(
    Iterable<int> memIds,
  ) async {
    final list = memIds.toSet().toList();
    final out = <int, List<MemPrePostEntity>>{};
    for (var i = 0; i < list.length; i += _latestActPerMemChunkSize) {
      final end = math.min(i + _latestActPerMemChunkSize, list.length);
      final chunk = list.sublist(i, end);
      final rows = await (driftDb.select(driftDb.memPrePosts)
            ..where((t) => t.sourceMemId.isIn(chunk)))
          .get();
      for (final row in rows) {
        (out[row.sourceMemId] ??= []).add(MemPrePostEntity.fromTuple(row));
      }
    }
    return out;
  }
}
