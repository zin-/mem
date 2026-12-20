import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/mems/mem_status.dart';

void main() {
  group('MemStatus', () {
    test('is notified when the mem repeats', () {
      expect(
        MemStatus.of(
          isDone: false,
          hasRepeat: true,
          hasUndoneChildren: true,
        ),
        MemStatus.notified,
      );
    });

    test('stays notified when the mem is already done', () {
      expect(
        MemStatus.of(
          isDone: true,
          hasRepeat: true,
          hasUndoneChildren: false,
        ),
        MemStatus.notified,
      );
    });

    test('is an undone parent while undone children remain', () {
      expect(
        MemStatus.of(
          isDone: false,
          hasRepeat: false,
          hasUndoneChildren: true,
        ),
        MemStatus.undoneParent,
      );
    });

    test('is doneable once that parent is done', () {
      expect(
        MemStatus.of(
          isDone: true,
          hasRepeat: false,
          hasUndoneChildren: true,
        ),
        MemStatus.doneable,
      );
    });

    test('is doneable when the mem does not repeat and has no undone children',
        () {
      expect(
        MemStatus.of(
          isDone: false,
          hasRepeat: false,
          hasUndoneChildren: false,
        ),
        MemStatus.doneable,
      );
    });
  });
}
