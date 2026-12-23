import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/mems/mem_name_matches.dart';

import '../../entity_factories.dart';

void main() {
  final walk = savedMem(id: 1, name: 'walk');
  final walking = savedMem(id: 2, name: 'walking');
  final run = savedMem(id: 3, name: 'run');
  final archivedWalk = savedMem(
    id: 4,
    name: 'walk archive',
    archivedAt: DateTime(2024, 1, 1),
  );
  final doneWalk = savedMem(
    id: 5,
    name: 'walk done',
    doneAt: DateTime(2024, 1, 2),
  );

  group('MemNameMatches', () {
    test('is empty when the query is empty', () {
      final matches = MemNameMatches.of(
        query: '',
        mems: [walk, walking],
      );

      expect(matches.mems, isEmpty);
    });

    test('keeps mems whose name contains the query', () {
      final matches = MemNameMatches.of(
        query: 'walk',
        mems: [walk, walking, run],
      );

      expect(matches.mems, [walk, walking]);
    });

    test('excludes the mem being edited', () {
      final matches = MemNameMatches.of(
        query: 'walk',
        mems: [walk, walking],
        excludingId: walk.id,
      );

      expect(matches.mems, [walking]);
    });

    test('includes archived and done mems', () {
      final matches = MemNameMatches.of(
        query: 'walk',
        mems: [walk, archivedWalk, doneWalk],
      );

      expect(matches.mems, [walk, archivedWalk, doneWalk]);
    });
  });
}
