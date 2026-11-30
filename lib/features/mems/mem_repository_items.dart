part of 'mem_repository.dart';

mixin MemRepositoryItems on DriftRepository {
  Future<void> archiveItems(
    int memId, {
    DateTime? archivedAt,
  }) =>
      v(
        () async {
          final time = archivedAt ?? DateTime.now();
          await (driftDb.update(driftDb.memItems)
                ..where((t) => t.memId.equals(memId)))
              .write(
            drift_schema.MemItemsCompanion(
              updatedAt: drift.Value(time),
              archivedAt: drift.Value(time),
            ),
          );
        },
        {
          'memId': memId,
          'archivedAt': archivedAt,
        },
      );

  Future<void> unarchiveItems(int memId) => v(
        () async {
          await (driftDb.update(driftDb.memItems)
                ..where((t) => t.memId.equals(memId)))
              .write(
            drift_schema.MemItemsCompanion(
              updatedAt: drift.Value(DateTime.now()),
              archivedAt: const drift.Value(null),
            ),
          );
        },
        {'memId': memId},
      );

  Future<Map<int, List<MemItemEntity>>> _itemsByMemId(
    Iterable<int> memIds,
  ) async {
    final list = memIds.toSet().toList();
    final out = <int, List<MemItemEntity>>{};
    for (var i = 0; i < list.length; i += _latestActPerMemChunkSize) {
      final end = math.min(i + _latestActPerMemChunkSize, list.length);
      final chunk = list.sublist(i, end);
      final rows = await (driftDb.select(driftDb.memItems)
            ..where((t) => t.memId.isIn(chunk)))
          .get();
      for (final row in rows) {
        (out[row.memId] ??= []).add(MemItemEntity.fromTuple(row));
      }
    }
    return out;
  }

  Future<List<MemItemEntity>> _updateItems(
    int memId,
    List<MemItemEntity> items,
  ) {
    if (items.isEmpty) return Future.value(const []);
    return Future.wait(
      items.map((item) async {
        final updated = await (driftDb.update(driftDb.memItems)
              ..where((t) => t.id.equals(item.id)))
            .writeReturning(
          convertIntoMemItemsUpdateable(
            MemItemEntity(
              memId,
              item.type,
              item.value,
              item.id,
              item.createdAt,
              item.updatedAt,
              item.archivedAt,
            ),
          ),
        );
        return MemItemEntity.fromTuple(updated.single);
      }),
    );
  }

  Future<List<MemItemEntity>> _insertItems(int memId, List<MemItem> items) {
    if (items.isEmpty) return Future.value(const []);
    return Future.wait(
      items.map((item) async {
        final inserted = await driftDb.into(driftDb.memItems).insertReturning(
              convertIntoMemItemsInsertable(
                MemItem(memId, item.type, item.value),
                DateTime.now(),
              ),
            );
        return MemItemEntity.fromTuple(inserted);
      }),
    );
  }
}
