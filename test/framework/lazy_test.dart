import 'package:flutter_test/flutter_test.dart';
import 'package:mem/framework/lazy.dart';

void main() {
  group('Lazy', () {
    test('uncomputed is not a result, of keeps null and a value', () {
      expect(Lazy<String?>.uncomputed(), isA<Uncomputed<String?>>());
      expect(Lazy<String?>.uncomputed().isComputed, isFalse);
      expect(Lazy<String?>.uncomputed(), Lazy<String?>.uncomputed());
      expect(Lazy<String?>.of(null), isNot(Lazy<String?>.uncomputed()));
      expect(Lazy<String?>.of(null).isComputed, isTrue);

      final none = Lazy<String?>.of(null);
      expect(none, isA<Computed<String?>>());
      expect((none as Computed<String?>).value, isNull);

      final ready = Lazy<String>.of('a');
      expect(ready.isComputed, isTrue);
      expect(ready, Lazy<String>.of('a'));
      expect((ready as Computed<String>).value, 'a');
    });
  });
}
