import 'package:flutter_test/flutter_test.dart';
import 'package:mem/framework/notifications/notification/type.dart';

void main() {
  test('start, end, and repeat reminders stay after a tap', () {
    const types = [
      NotificationType.startMem,
      NotificationType.endMem,
      NotificationType.repeat,
    ];

    expect(
      {
        for (final type in types)
          type: type.buildNotificationChannel().autoCancel,
      },
      {for (final type in types) type: false},
    );
  });
}
