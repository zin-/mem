import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';

void main() {
  group('MemNotification', () {
    test(
      'repeat by day of week.',
      () {
        const memId = 1;
        const time = 2;

        final repeatByDayOfWeek = MemNotification.by(memId,
            MemNotificationType.repeatByDayOfWeek, time, "repeatByDayOfWeek");

        expect(repeatByDayOfWeek.isRepeatByDayOfWeek(), isTrue);
        expect(repeatByDayOfWeek.isRepeatByNDay(), isFalse);
        expect(repeatByDayOfWeek.isAfterActStarted(), isFalse);
        expect(repeatByDayOfWeek.memId, equals(memId));
        expect(repeatByDayOfWeek.time, equals(time));
      },
    );

    test('repeat by n day and after act started.', () {
      const memId = 1;
      const time = 2;

      final repeatByNDay = MemNotification.by(
        memId,
        MemNotificationType.repeatByNDay,
        time,
        'repeatByNDay',
      );
      final afterActStarted = MemNotification.by(
        memId,
        MemNotificationType.afterActStarted,
        time,
        'afterActStarted',
      );
      final withoutTime = RepeatMemNotification(memId, null, null);
      final withTime = RepeatMemNotification(memId, time, null);

      expect(repeatByNDay.isRepeatByNDay(), isTrue);
      expect(afterActStarted.isAfterActStarted(), isTrue);
      expect(withoutTime.timeOfDay, isNull);
      expect(withTime.timeOfDay, isNotNull);
      expect(repeatByNDay.toString(), contains('repeatByNDay'));
    });
  });

  test('MemNotificationType from unexpected name throw.', () {
    const name = 'unexpected name';

    expect(() => MemNotificationType.fromName(name), throwsA((e) {
      expect(e.message, 'Unexpected name: "$name".');
      return true;
    }));
  });
}
