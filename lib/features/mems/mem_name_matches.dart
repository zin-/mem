import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_search.dart';

class MemNameMatches {
  final List<MemEntity> mems;

  MemNameMatches._(this.mems);

  static MemNameMatches of({
    required String query,
    required Iterable<MemEntity> mems,
    int? excludingId,
  }) {
    if (query.isEmpty) {
      return MemNameMatches._(const []);
    }
    return MemNameMatches._(
      cachedMemsMatching(
        mems,
        (mem) => mem.id != excludingId && mem.name.contains(query),
      ),
    );
  }
}
