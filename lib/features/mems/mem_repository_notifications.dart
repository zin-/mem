part of 'mem_repository.dart';

mixin MemRepositoryNotifications on DriftRepository {
  Future<MemNotificationEntity> receiveRepeatedNotification(
    MemNotification domain,
  ) =>
      v(
        () async {
          final inserted = await driftDb
              .into(driftDb.memRepeatedNotifications)
              .insertReturning(
                convertIntoMemRepeatedNotificationsInsertable(
                  domain,
                  createdAt: DateTime.now(),
                ),
              );
          return MemNotificationEntity.fromTuple(inserted);
        },
        {'domain': domain},
      );

  Future<MemNotificationEntity> replaceRepeatedNotification(
    MemNotificationEntity entity,
  ) =>
      v(
        () async {
          final updated =
              await (driftDb.update(driftDb.memRepeatedNotifications)
                    ..where((t) => t.id.equals(entity.id)))
                  .writeReturning(
            convertIntoMemRepeatedNotificationsUpdateable(entity),
          );
          return MemNotificationEntity.fromTuple(updated.single);
        },
        {'entity': entity},
      );

  Future<List<MemNotificationEntity>> wasteRepeatedNotifications({
    int? memId,
    MemNotificationType? type,
  }) =>
      v(
        () async {
          var query = driftDb.delete(driftDb.memRepeatedNotifications);
          if (memId != null) {
            query = query..where((t) => t.memId.equals(memId));
          }
          if (type != null) {
            query = query..where((t) => t.type.equals(type.name));
          }
          final deleted = await query.goAndReturn();
          return deleted.map(MemNotificationEntity.fromTuple).toList();
        },
        {
          'memId': memId,
          'type': type,
        },
      );

  Future<Map<int, List<MemNotificationEntity>>> _repeatedNotificationsByMemId(
    Iterable<int> memIds,
  ) async {
    final list = memIds.toSet().toList();
    final out = <int, List<MemNotificationEntity>>{};
    for (var i = 0; i < list.length; i += _latestActPerMemChunkSize) {
      final end = math.min(i + _latestActPerMemChunkSize, list.length);
      final chunk = list.sublist(i, end);
      final rows = await (driftDb.select(driftDb.memRepeatedNotifications)
            ..where((t) => t.memId.isIn(chunk)))
          .get();
      for (final row in rows) {
        (out[row.memId] ??= []).add(MemNotificationEntity.fromTuple(row));
      }
    }
    return out;
  }
}
