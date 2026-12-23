import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/mem_notifications/after_act_started_notification_view.dart';
import 'package:mem/features/mem_notifications/mem_notifications_page.dart';
import 'package:mem/features/mem_notifications/weekday_schedule_view.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/targets/target_states.dart';
import 'package:mem/features/targets/target_view.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/view/value_state_notifier.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';

class _FakePreference extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) =>
      const TimeOfDay(hour: 0, minute: 0);
}

class _FakeTargetState extends TargetState {
  @override
  Future<RateEditing> build(int? memId) async => RateEditing.initial();
}

void main() {
  testWidgets('keeps the time and weekday inputs and omits n-day',
      (tester) async {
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
          targetStateProvider(memId).overrideWith(() => _FakeTargetState()),
        ],
        child: MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const MemNotificationsPage(memId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WeekdayScheduleView), findsOneWidget);
    expect(find.byType(WeekdayScheduleRow), findsNothing);
    expect(find.byKey(keyAddWeekday), findsOneWidget);
    expect(find.byType(TargetText), findsOneWidget);
    expect(find.byKey(keyRateRow(0)), findsNothing);
    expect(find.byKey(keyMemAfterActStartedNotification), findsOneWidget);
    expect(
      find.byKey(const Key('mem-repeat-by-n-day-notification')),
      findsNothing,
    );
  });
}
