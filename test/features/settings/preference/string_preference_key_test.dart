import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/settings/preference/preference_key.dart';

void main() {
  final key = StringPreferenceKey('home_act_counter_mem_ids');

  test('serializes and deserializes a string', () {
    expect(key.serialize('1,2'), '1,2');
    expect(key.deserialize('1,2'), '1,2');
  });

  test('serializes and deserializes null', () {
    expect(key.serialize(null), isNull);
    expect(key.deserialize(null), isNull);
  });
}
