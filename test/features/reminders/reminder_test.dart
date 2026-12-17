import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/reminders/reminder.dart';

void main() {
  // 分。開始から 15 分経ったら知らせる
  const elapsedMinutes = 15;
  const elapsed = Duration(minutes: elapsedMinutes);
  // 開始後の既定。終わったかと聞く
  const finishMessage = "Finish?";
  // 既定とは別の文言。渡した文がそのまま残る
  const customMessage = "Still going?";

  group('Reminder', () {
    test('is absent when elapsed is absent', () {
      expect(
        Reminder.of(kind: ReminderKind.afterActStarted),
        isNull,
      );
    });

    test('holds a kind, an elapsed duration, and a message', () {
      final reminder = Reminder.of(
        kind: ReminderKind.afterActStarted,
        elapsed: elapsed,
        message: customMessage,
      );

      expect(reminder?.kind, ReminderKind.afterActStarted);
      expect(reminder?.elapsed, elapsed);
      expect(reminder?.message, customMessage);
    });

    test('uses the kind default when message is absent', () {
      final reminder = Reminder.of(
        kind: ReminderKind.afterActStarted,
        elapsed: elapsed,
      );

      expect(reminder?.message, finishMessage);
    });
  });
}
