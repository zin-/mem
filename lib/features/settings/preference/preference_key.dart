import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';

abstract class PreferenceKey<T> {
  final String value;

  PreferenceKey(this.value);

  T? deserialize(dynamic serialized);

  dynamic serialize(T? deserialized);

  @override
  String toString() => value;
}

class IntPreferenceKey extends PreferenceKey<int> {
  IntPreferenceKey(super.value);

  @override
  int? deserialize(dynamic serialized) => serialized;

  @override
  int? serialize(int? deserialized) => deserialized;
}

class StringPreferenceKey extends PreferenceKey<String> {
  StringPreferenceKey(super.value);

  @override
  String? deserialize(dynamic serialized) => serialized;

  @override
  String? serialize(String? deserialized) => deserialized;
}

class TimeOfDayPreferenceKey extends PreferenceKey<TimeOfDay> {
  TimeOfDayPreferenceKey(super.value);

  @override
  TimeOfDay? deserialize(dynamic serialized) => v(
        () {
          if (serialized == null) {
            return null;
          } else {
            final hourAndMinute =
                serialized.split(":").map((e) => int.parse(e)).toList();
            return TimeOfDay(
              hour: hourAndMinute[0],
              minute: hourAndMinute[1],
            );
          }
        },
        {"serialized": serialized},
      );

  @override
  String? serialize(TimeOfDay? deserialized) => v(
        () => deserialized == null
            ? null
            : "${deserialized.hour}:${deserialized.minute}",
        {"deserialized": deserialized},
      );
}
