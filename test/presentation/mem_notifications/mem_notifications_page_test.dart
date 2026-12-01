import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/mem_notifications/after_act_started_notification_view.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mem_notifications/mem_notifications_page.dart';
import 'package:mem/features/mem_notifications/mem_repeat_by_day_of_week_notification_view.dart';
import 'package:mem/features/mem_notifications/mem_repeated_notification_view.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/view/list_value_state_notifier.dart';
import 'package:mem/framework/view/value_state_notifier.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';

class _FakePreference extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) =>
      const TimeOfDay(hour: 0, minute: 0);
}

void main() {
  testWidgets('keeps the time and weekday inputs and omits n-day',
      (tester) async {
    // 日。通知の N日ごとは Rate の行へ移すので、この画面には出さない
    const nDays = 2;
    const memId = 1;

    tester.view.physicalSize = const Size(800, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferenceProvider(startOfDayKey).overrideWith(
            () => _FakePreference(),
          ),
          memByMemIdProvider(memId).overrideWith(
            (ref) => ValueStateNotifier<MemEntity?>(null),
          ),
          memNotificationsByMemIdProvider(memId).overrideWith(
            (ref) => ListValueStateNotifier<MemNotificationEntityV1>([
              MemNotificationEntityV1(
                MemNotification.by(
                    memId, MemNotificationType.repeat, null, null),
              ),
              MemNotificationEntityV1(
                MemNotification.by(
                  memId,
                  MemNotificationType.repeatByNDay,
                  nDays,
                  null,
                ),
              ),
              MemNotificationEntityV1(
                MemNotification.by(
                  memId,
                  MemNotificationType.afterActStarted,
                  null,
                  null,
                ),
              ),
            ]),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const MemNotificationsPage(memId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(keyMemRepeatedNotification), findsOneWidget);
    expect(find.byType(MemRepeatByDaysOfWeekNotificationView), findsOneWidget);
    expect(find.byKey(keyMemAfterActStartedNotification), findsOneWidget);
    expect(
      find.byKey(const Key('mem-repeat-by-n-day-notification')),
      findsNothing,
    );
  });
}
