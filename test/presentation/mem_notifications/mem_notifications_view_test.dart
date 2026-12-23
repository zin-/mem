import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/acts_by_mem_id_and_day.dart';
import 'package:mem/features/mem_notifications/mem_notifications_page.dart';
import 'package:mem/features/mem_notifications/mem_notifications_view.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/framework/view/value_state_notifier.dart';
import 'package:mem/features/mems/list/list_acts_period.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_states.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/values/colors.dart';

import '../../entity_factories.dart';

const _memId = 1;
const _startOfDay = TimeOfDay(hour: 0, minute: 0);
// 時。Routine の繰り返し時刻
const _routineHour = 9;
// 回。1 日の回数。all 以外の Rate
const _dailyAmount = 1;
// 回。一生の目標。全期間の Rate
const _lifetimeAmount = 1;
// 分。開始後 Reminder の経過
const _reminderMinutes = 15;

class _FakePreference extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) => _startOfDay;
}

class _FakeTargetState extends TargetState {
  @override
  Future<RateEditing> build(int? memId) async => RateEditing.initial();
}

MemEntity _mem({
  Iterable<Reminder> reminders = const [],
  Iterable<Rate> rates = const [],
  Routine? routine,
  DateAndTimePeriod? period,
}) =>
    savedMem(
      id: _memId,
      name: 'mem',
    ).updatedWith(
      update: period == null ? null : (mem) => mem.withPeriod(period),
      reminders: () => reminders,
      rates: () => rates,
      routine: () => routine,
    );

Future<void> _pump(WidgetTester tester, MemEntity mem) async {
  final now = DateTime.now();
  final period = ListActsPeriod.of(
    target: mem.target,
    rates: mem.progressRates,
    latestAct: mem.latestAct,
    scheduleAnchorAct: mem.scheduleAnchorAct,
    startOfDay: _startOfDay,
    now: now,
  )?.period;
  final day = DateAndTime.from(now, timeOfDay: now).logicalDay(_startOfDay);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        preferenceProvider(startOfDayKey).overrideWith(
          () => _FakePreference(),
        ),
        memEntitiesProvider.overrideWithValue([mem]),
        memByMemIdProvider(_memId).overrideWith(
          (ref) => ValueStateNotifier<MemEntity?>(mem),
        ),
        targetStateProvider(_memId).overrideWith(() => _FakeTargetState()),
        if (period?.start != null && period?.end != null)
          actsByMemIdAndPeriodProvider(mem.id, period!.start!, period.end!)
              .overrideWith((ref) => Future.value(const <Act>[])),
        actsByMemIdAndDayProvider(
          mem.id,
          DateTime(day.year, day.month, day.day),
        ).overrideWith((ref) => Future.value(const <Act>[])),
      ],
      child: MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        onGenerateTitle: (context) => buildL10n(context).test,
        home: const Scaffold(
          body: MemNotificationsView(_memId),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _expectAdd(WidgetTester tester) {
  final l10n = buildL10n(tester.element(find.byType(MemNotificationsView)));
  expect(find.byIcon(Icons.notification_add), findsOneWidget);
  expect(find.byIcon(Icons.edit), findsNothing);
  expect(find.byTooltip(l10n.addNotification), findsOneWidget);
  expect(
    tester.widget<Icon>(find.byIcon(Icons.notifications)).color,
    secondaryGreyColor,
  );
}

void _expectEdit(WidgetTester tester) {
  final l10n = buildL10n(tester.element(find.byType(MemNotificationsView)));
  expect(find.byIcon(Icons.edit), findsOneWidget);
  expect(find.byIcon(Icons.notification_add), findsNothing);
  expect(find.byTooltip(l10n.editNotification), findsOneWidget);
  expect(
    tester.widget<Icon>(find.byIcon(Icons.notifications)).color,
    isNull,
  );
}

void main() {
  group('MemNotificationsView', () {
    testWidgets('shows add when routine, rate, and reminder are absent',
        (tester) async {
      await _pump(tester, _mem());

      _expectAdd(tester);
    });

    testWidgets('shows edit when a routine is present', (tester) async {
      await _pump(
        tester,
        _mem(
          routine: Routine.of(
            timeOfDay: const TimeOfDay(hour: _routineHour, minute: 0),
          ),
        ),
      );

      _expectEdit(tester);
    });

    testWidgets('shows edit when a rate other than all is present',
        (tester) async {
      await _pump(
        tester,
        _mem(
          rates: [
            Rate(
              type: TargetType.equalTo,
              periodUnitCount: _dailyAmount,
              unit: TargetUnit.count,
              amount: _dailyAmount,
              periodUnit: PeriodUnit.day,
            ),
          ],
        ),
      );

      _expectEdit(tester);
    });

    testWidgets('shows edit when a reminder is present', (tester) async {
      await _pump(
        tester,
        _mem(
          reminders: [
            Reminder.of(
              kind: ReminderKind.afterActStarted,
              elapsed: const Duration(minutes: _reminderMinutes),
            )!,
          ],
        ),
      );

      _expectEdit(tester);
    });

    testWidgets('shows add when only an all-period rate is present',
        (tester) async {
      await _pump(
        tester,
        _mem(
          rates: [
            Rate(
              type: TargetType.equalTo,
              periodUnitCount: _lifetimeAmount,
              unit: TargetUnit.count,
              amount: null,
              periodUnit: PeriodUnit.all,
            ),
          ],
        ),
      );

      _expectAdd(tester);
    });

    testWidgets('shows add when only a period is present', (tester) async {
      await _pump(
        tester,
        _mem(
          period: DateAndTimePeriod(start: DateAndTime.now()),
        ),
      );

      _expectAdd(tester);
    });

    testWidgets('opens the notifications page from the trailing button',
        (tester) async {
      await _pump(tester, _mem());

      await tester.tap(find.byIcon(Icons.notification_add));
      await tester.pumpAndSettle();

      expect(find.byType(MemNotificationsPage), findsOneWidget);
    });
  });
}
