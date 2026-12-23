import 'package:mem/features/mems/mem_entity.dart';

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
    return MemNameMatches._([
      for (final mem in mems)
        if (mem.id != excludingId && mem.name.contains(query)) mem,
    ]);
  }
}
