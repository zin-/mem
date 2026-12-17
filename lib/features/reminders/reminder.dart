enum ReminderKind {
  afterActStarted;

  // 開始後の既定。終わったかと聞く
  String get _defaultMessage => switch (this) {
        afterActStarted => "Finish?",
      };
}

class Reminder {
  final ReminderKind kind;
  final Duration elapsed;
  final String message;

  Reminder._(this.kind, this.elapsed, this.message);

  static Reminder? of({
    required ReminderKind kind,
    Duration? elapsed,
    String? message,
  }) {
    if (elapsed == null) return null;
    return Reminder._(kind, elapsed, message ?? kind._defaultMessage);
  }
}
