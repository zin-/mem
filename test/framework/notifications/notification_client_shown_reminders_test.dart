import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/framework/notifications/notification_ids.dart';
import 'package:mem/framework/notifications/notification_repository.dart';

// 通知プラグインはテストで初期化されない。消した id だけ記録する
class _ShownNotifications extends NotificationRepository {
  final List<int> discarded = [];

  @override
  Future<void> discard(int key) async {
    discarded.add(key);
  }
}

void main() {
  // 保存済み mem の id。表示中リマインダーの破棄はこの id に向く
  const memId = 7;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    setOnTest(true);
    NotificationClient.resetSingleton();
  });

  tearDown(() {
    NotificationClient.resetSingleton();
    setOnTest(false);
  });

  test('discards shown start, end, and repeat reminders', () async {
    final shown = _ShownNotifications();
    final client = NotificationClient(null, shown);

    await client.discardShownReminders(memId);

    expect(shown.discarded, [
      memStartNotificationId(memId),
      memEndNotificationId(memId),
      memRepeatedNotificationId(memId),
    ]);
  });
}
