import 'dart:async';

import 'package:material_ui/material_ui.dart';
import '../../entity_factories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/acts_by_mem_id_and_day.dart';
import 'package:mem/framework/date_and_time/duration_ext.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mems/list/item/leading_icon_button.dart';
import 'package:mem/features/mems/list/item/view.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/mems/list/item/subtitle.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_done_checkbox.dart';
import 'package:mem/features/mems/mem_name.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/view/list_value_state_notifier.dart';
import 'package:mem/modules/live_elapsed_time_text.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/values/colors.dart';

// 開始と終了が同じなので、件数だけが増えて時間は 0 のまま
final _countActAt = DateAndTime(2026, 1, 1, 0);

List<Act> _countActs(int memId, int value) => [
      for (var index = 0; index < value; index++)
        FinishedAct(memId, _countActAt, _countActAt),
    ];

List<Act> _recordedActs(int memId, Duration value) {
  // 日付はラベルに出ない。長さだけが記録時間になる
  final start = DateAndTime(2026, 1, 1, 0);
  final end = start.add(value);
  return [
    FinishedAct(memId, start, DateAndTime.from(end, timeOfDay: end)),
  ];
}

class _FakeMemEntities extends MemEntities {
  final Iterable<MemEntity> _state;
  int _doneMemCallCount = 0;
  int _undoneMemCallCount = 0;
  int? _lastDoneMemId;
  int? _lastUndoneMemId;

  _FakeMemEntities(this._state);

  @override
  Iterable<MemEntity> build() => _state;

  @override
  Future<void> doneMem(int memId) async {
    _doneMemCallCount++;
    _lastDoneMemId = memId;
  }

  @override
  Future<void> undoneMem(int memId) async {
    _undoneMemCallCount++;
    _lastUndoneMemId = memId;
  }
}

class _FakeStartOfDay extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) =>
      const TimeOfDay(hour: 0, minute: 0);
}

const _noonHour = 12;
const _actMinutes = 30;

Target _countTarget(
  int memId, {
  int value = 3,
  Period period = Period.aDay,
}) =>
    Target(
      memId: memId,
      targetType: TargetType.equalTo,
      targetUnit: TargetUnit.count,
      value: value,
      period: period,
    );

Mem _memEndedDaysBefore(int memId, int days) {
  final now = DateTime.now();
  final endedAt = DateTime(
    now.year,
    now.month,
    now.day - days,
    _noonHour,
  );
  final end = DateAndTime.from(endedAt, timeOfDay: endedAt);
  return Mem(
    memId,
    'Test Mem',
    null,
    null,
    latestAct: Act.by(
      memId,
      startWhen: end.subtract(const Duration(minutes: _actMinutes)),
      endWhen: end,
    ),
  );
}

MemEntity _memWithNotification(
  Mem mem,
  SavedMemNotificationEntityV1 notification, {
  Target? target,
  Iterable<Rate> rates = const [],
}) {
  final domain = notification.value;
  TimeOfDay? clock;
  if (domain.isRepeated() && domain.time != null) {
    clock = TimeOfDay(
      hour: domain.time! ~/ Duration.secondsPerHour,
      minute:
          (domain.time! % Duration.secondsPerHour) ~/ Duration.secondsPerMinute,
    );
  }
  return savedMemFromDomain(mem).updatedWith(
    repeatedNotifications: () => [notification.toEntity()],
    target: target == null ? null : () => target,
    rates: rates.isEmpty ? null : () => rates,
    routine: () => Routine.of(timeOfDay: clock),
  );
}

Future<void> _pumpMemListCount(
  WidgetTester tester, {
  required int memId,
  required Mem mem,
  required Target target,
  required int todayCount,
  Map<int, int>? periodCounts,
}) async {
  const startOfDay = TimeOfDay(hour: 0, minute: 0);
  final day = DateAndTime.now().logicalDay(startOfDay);
  final periodActCount = periodCounts?[memId] ?? todayCount;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        memNotificationsByMemIdProvider(memId).overrideWith(
          (ref) => ListValueStateNotifier<MemNotificationEntityV1>([]),
        ),
        memEntitiesProvider.overrideWith(
          () => _FakeMemEntities([
            savedMemFromDomain(mem).updatedWith(
              target: () => target,
            ),
          ]),
        ),
        preferenceProvider(startOfDayKey).overrideWith(() => _FakeStartOfDay()),
        listPeriodCountByMemIdProvider.overrideWith(
          (ref) async => periodCounts ?? {memId: todayCount},
        ),
        actsByMemIdAndDayProvider(memId, day).overrideWith(
          (ref) async => _countActs(memId, todayCount),
        ),
        actsByMemIdAndPeriodProvider.overrideWith(
          (ref, args) async => _countActs(args.$1, periodActCount),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: MemListItemView(mem),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeActEntities extends ActEntities {
  int _startActbyCallCount = 0;
  int _resumeActByCallCount = 0;
  int _finishActbyCallCount = 0;
  int _skipActByCallCount = 0;
  int _pauseByMemIdCallCount = 0;
  int _unpauseByMemIdCallCount = 0;
  int? _lastStartActbyMemId;
  int? _lastResumeActByMemId;
  int? _lastFinishActbyMemId;
  int? _lastSkipActByMemId;
  int? _lastPauseByMemId;
  int? _lastUnpauseByMemId;

  @override
  Iterable<SavedActEntityV1> build() => [];

  @override
  Future<void> startActby(int memId) async {
    _startActbyCallCount++;
    _lastStartActbyMemId = memId;
  }

  @override
  Future<void> resumeActBy(int memId) async {
    _resumeActByCallCount++;
    _lastResumeActByMemId = memId;
  }

  @override
  Future<void> finishActby(int memId) async {
    _finishActbyCallCount++;
    _lastFinishActbyMemId = memId;
  }

  @override
  Future<void> skipActBy(int memId) async {
    _skipActByCallCount++;
    _lastSkipActByMemId = memId;
  }

  @override
  Future<void> pauseByMemId(int memId) async {
    _pauseByMemIdCallCount++;
    _lastPauseByMemId = memId;
  }

  @override
  Future<void> unpauseByMemId(int memId) async {
    _unpauseByMemIdCallCount++;
    _lastUnpauseByMemId = memId;
  }
}

void main() {
  group('MemListItemView', () {
    const memId = 1;
    final baseMem = Mem(memId, 'Test Mem', null, null);

    testWidgets(
        'mem name, checkbox, subtitle, and start button are displayed when no act and no notifications',
        (tester) async {
      final fakeActEntities = _FakeActEntities();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
            memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([savedMemFromDomain(baseMem)])),
            actEntitiesProvider.overrideWith(() => fakeActEntities),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(baseMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MemNameText), findsOneWidget);
      expect(find.text('Test Mem'), findsOneWidget);
      expect(find.text(' / '), findsNothing);
      expect(find.byType(MemDoneCheckbox), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.timer), findsNothing);
      expect(find.byIcon(Icons.notifications_active), findsNothing);
      expect(find.byIcon(Icons.pause), findsNothing);
      expect(find.byIcon(Icons.stop), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);

      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();

      expect(fakeActEntities._startActbyCallCount, 1);
      expect(fakeActEntities._lastStartActbyMemId, memId);
    });

    testWidgets(
        'displays timer and finish/pause/close buttons when act is active',
        (tester) async {
      final activeAct = ActiveAct(
          memId,
          DateAndTime.from(
              DateTime.now().subtract(const Duration(minutes: 5))));
      final mem = Mem(memId, 'Test Mem', null, null, latestAct: activeAct);
      final fakeActEntities = _FakeActEntities();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
            memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([savedMemFromDomain(mem)])),
            actEntitiesProvider.overrideWith(() => fakeActEntities),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(mem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LiveElapsedTimeText), findsOneWidget);
      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(find.byIcon(Icons.stop), findsOneWidget);
      expect(find.byType(MemDoneCheckbox), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byIcon(Icons.play_arrow), findsNothing);

      await tester.tap(find.byIcon(Icons.pause));
      await tester.pump();

      expect(fakeActEntities._pauseByMemIdCallCount, 1);
      expect(fakeActEntities._lastPauseByMemId, memId);

      await tester.tap(find.byIcon(Icons.stop));
      await tester.pump();

      expect(fakeActEntities._finishActbyCallCount, 1);
      expect(fakeActEntities._lastFinishActbyMemId, memId);
    });

    testWidgets('displays play/close buttons when act is paused',
        (tester) async {
      final pausedAct =
          PausedAct(memId, DateTime.now().subtract(const Duration(minutes: 5)));
      final mem = Mem(memId, 'Test Mem', null, null, latestAct: pausedAct);
      final fakeActEntities = _FakeActEntities();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
            memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([savedMemFromDomain(mem)])),
            actEntitiesProvider.overrideWith(() => fakeActEntities),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(mem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LiveElapsedTimeText), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byType(MemDoneCheckbox), findsNothing);
      expect(find.byIcon(Icons.timer), findsNothing);
      expect(find.byIcon(Icons.stop), findsNothing);
      expect(find.byIcon(Icons.pause), findsNothing);

      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();

      expect(fakeActEntities._resumeActByCallCount, 1);
      expect(fakeActEntities._lastResumeActByMemId, memId);
      expect(fakeActEntities._startActbyCallCount, 0);
    });

    testWidgets(
        'displays elapsed time from Mem.latestAct when actEntities is empty',
        (tester) async {
      final pausedAct =
          PausedAct(memId, DateTime.now().subtract(const Duration(minutes: 5)));
      final pausedMem =
          Mem(memId, 'Test Mem', null, null, latestAct: pausedAct);
      final now = DateTime.now();
      final notification = savedMemNotification(
          id: 1,
          memId: memId,
          type: MemNotificationType.repeat,
          timeOfDaySeconds: 9 * 60 * 60,
          message: 'Repeat',
          createdAt: now,
          updatedAt: now);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities([
                _memWithNotification(pausedMem, notification),
              ]),
            ),
            actEntitiesProvider.overrideWith(() => _FakeActEntities()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(pausedMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LiveElapsedTimeText), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    });

    group('repeat status', () {
      // 時。Routine の繰り返し時刻
      const routineHour = 9;
      // 回。1 日の回数。all 以外の Rate
      const dailyAmount = 1;
      // 回。一生の目標。全期間の Rate
      const lifetimeAmount = 1;
      // 分。開始後 Reminder の経過。繰り返しではない
      const reminderMinutes = 15;

      Future<void> pumpEntity(
        WidgetTester tester,
        MemEntity entity, {
        Mem? mem,
      }) async {
        final shown = mem ?? entity.toDomain();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([entity]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) async => <int, int>{},
              ),
              actsByMemIdAndPeriodProvider.overrideWith(
                (ref, args) async => const [],
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(shown),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      void expectNotifiedIcons() {
        expect(find.byIcon(Icons.stop), findsOneWidget);
        expect(find.byIcon(Icons.play_arrow), findsOneWidget);
        expect(find.byType(MemDoneCheckbox), findsNothing);
      }

      void expectDoneableIcons() {
        expect(find.byType(MemDoneCheckbox), findsOneWidget);
        expect(find.byIcon(Icons.play_arrow), findsOneWidget);
        expect(find.byIcon(Icons.stop), findsNothing);
      }

      testWidgets('shows skip and start when a routine is present',
          (tester) async {
        await pumpEntity(
          tester,
          savedMemFromDomain(baseMem).updatedWith(
            routine: () => Routine.of(
              timeOfDay: const TimeOfDay(hour: routineHour, minute: 0),
            ),
          ),
        );

        expectNotifiedIcons();
      });

      testWidgets('shows skip and start when a rate other than all is present',
          (tester) async {
        await pumpEntity(
          tester,
          savedMemFromDomain(baseMem).updatedWith(
            rates: () => [
              Rate(
                type: TargetType.equalTo,
                periodUnitCount: dailyAmount,
                unit: TargetUnit.count,
                amount: dailyAmount,
                periodUnit: PeriodUnit.day,
              ),
            ],
          ),
        );

        expectNotifiedIcons();
      });

      testWidgets('keeps the checkbox when only a reminder is present',
          (tester) async {
        await pumpEntity(
          tester,
          savedMemFromDomain(baseMem).updatedWith(
            reminders: () => [
              Reminder.of(
                kind: ReminderKind.afterActStarted,
                elapsed: const Duration(minutes: reminderMinutes),
              )!,
            ],
          ),
        );

        expectDoneableIcons();
      });

      testWidgets('keeps the checkbox when only an all-period rate is present',
          (tester) async {
        await pumpEntity(
          tester,
          savedMemFromDomain(baseMem).updatedWith(
            rates: () => [
              Rate(
                type: TargetType.equalTo,
                periodUnitCount: lifetimeAmount,
                unit: TargetUnit.count,
                amount: null,
                periodUnit: PeriodUnit.all,
              ),
            ],
          ),
        );

        expectDoneableIcons();
      });

      testWidgets('keeps the checkbox when only a period is present',
          (tester) async {
        final memWithPeriod = Mem(
          memId,
          'Mem with Period',
          null,
          DateAndTimePeriod(start: DateAndTime.now()),
        );
        await pumpEntity(
          tester,
          savedMemFromDomain(memWithPeriod),
          mem: memWithPeriod,
        );

        expectDoneableIcons();
      });

      testWidgets(
          'keeps the checkbox when only a notification row is present',
          (tester) async {
        final now = DateTime.now();
        final notification = savedMemNotification(
          id: 1,
          memId: memId,
          type: MemNotificationType.repeat,
          timeOfDaySeconds: routineHour * Duration.secondsPerHour,
          message: 'Repeat',
          createdAt: now,
          updatedAt: now,
        );

        await pumpEntity(
          tester,
          savedMemFromDomain(baseMem).updatedWith(
            repeatedNotifications: () => [notification.toEntity()],
          ),
        );

        expectDoneableIcons();
      });
    });

    testWidgets('displays notification icon when notifications exist',
        (tester) async {
      final now = DateTime.now();
      final notification = savedMemNotification(
          id: 1,
          memId: memId,
          type: MemNotificationType.repeat,
          timeOfDaySeconds: 9 * 60 * 60,
          message: 'Repeat',
          createdAt: now,
          updatedAt: now);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities([
                _memWithNotification(baseMem, notification),
              ]),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(baseMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.stop), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    });

    testWidgets(
        'row status and subtitle use the notification stored on the entity',
        (tester) async {
      // 時。entity に載せる繰り返し時刻
      const entityNotifyHour = 9;
      final now = DateTime.now();
      final notification = savedMemNotification(
        id: 1,
        memId: memId,
        type: MemNotificationType.repeat,
        timeOfDaySeconds: entityNotifyHour * Duration.secondsPerHour,
        message: 'Repeat',
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memNotificationsByMemIdProvider(memId).overrideWith(
              (ref) => throw StateError('memNotificationsByMemIdProvider'),
            ),
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities([
                savedMemFromDomain(baseMem).updatedWith(
                  repeatedNotifications: () => [notification.toEntity()],
                  routine: () => Routine.of(
                    timeOfDay: const TimeOfDay(
                      hour: entityNotifyHour,
                      minute: 0,
                    ),
                  ),
                ),
              ]),
            ),
            preferenceProvider(startOfDayKey)
                .overrideWith(() => _FakeStartOfDay()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(baseMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.stop), findsOneWidget);
      final context = tester.element(find.byType(MemListItemSubtitle));
      expect(
        find.text(
          const TimeOfDay(hour: entityNotifyHour, minute: 0).format(context),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
        'hides weekday and every-n-day labels and shows the repeat clock',
        (tester) async {
      // 時。一覧に出す繰り返し時刻
      const notifyHour = 9;
      // 日。2日ごと
      const everyNDays = 2;
      final now = DateTime.now();

      SavedMemNotificationEntityV1 notification({
        required int id,
        required MemNotificationType type,
        required int time,
      }) =>
          savedMemNotification(
            id: id,
            memId: memId,
            type: type,
            timeOfDaySeconds: time,
            message: type.name,
            createdAt: now,
            updatedAt: now,
          );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memNotificationsByMemIdProvider(memId).overrideWith(
              (ref) => throw StateError('memNotificationsByMemIdProvider'),
            ),
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities([
                savedMemFromDomain(baseMem).updatedWith(
                  repeatedNotifications: () => [
                    notification(
                      id: 1,
                      type: MemNotificationType.repeatByDayOfWeek,
                      time: DateTime.monday,
                    ).toEntity(),
                    notification(
                      id: 2,
                      type: MemNotificationType.repeatByDayOfWeek,
                      time: DateTime.sunday,
                    ).toEntity(),
                    notification(
                      id: 3,
                      type: MemNotificationType.repeatByNDay,
                      time: everyNDays,
                    ).toEntity(),
                    notification(
                      id: 4,
                      type: MemNotificationType.repeat,
                      time: notifyHour * Duration.secondsPerHour,
                    ).toEntity(),
                  ],
                  routine: () => Routine.of(
                    timeOfDay: const TimeOfDay(hour: notifyHour, minute: 0),
                    weekdays: const {DateTime.monday, DateTime.sunday},
                  ),
                ),
              ]),
            ),
            preferenceProvider(startOfDayKey)
                .overrideWith(() => _FakeStartOfDay()),
          ],
          child: MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: MemListItemView(baseMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(MemListItemSubtitle));
      final l10n = buildL10n(context);
      expect(find.text('Sun, Mon'), findsNothing);
      expect(
        find.text(l10n.repeatEveryNDayNotificationText('$everyNDays')),
        findsNothing,
      );
      expect(
        find.text(const TimeOfDay(hour: notifyHour, minute: 0).format(context)),
        findsOneWidget,
      );
    });

    testWidgets('displays checkmark when mem is done', (tester) async {
      final doneMem = Mem(memId, 'Done Mem', DateTime.now(), null);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
            // MemListItemSubtitleが使用するmemByMemIdProviderをモック
            memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([savedMemFromDomain(baseMem)])),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(doneMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
      expect(checkbox.value, isTrue);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
    });

    testWidgets('displays empty checkbox when mem is not done', (tester) async {
      final notDoneMem = Mem(memId, 'Not Done Mem', null, null);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
            // MemListItemSubtitleが使用するmemByMemIdProviderをモック
            memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([savedMemFromDomain(baseMem)])),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(notDoneMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
      expect(checkbox.value, isFalse);
    });

    testWidgets('displays archived mem with grey background', (tester) async {
      final archivedMem = Mem(memId, 'Archived Mem', null, null);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities([
                savedMemFromDomain(
                  archivedMem,
                  archivedAt: DateTime(2024, 1, 1),
                ),
              ]),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(archivedMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final listTile = tester.widget<ListTile>(find.byType(ListTile));
      expect(listTile.tileColor, secondaryGreyColor);
    });

    testWidgets('displays mem with period and notifications enabled',
        (tester) async {
      final memWithPeriod = Mem(memId, 'Mem with Period', null,
          DateAndTimePeriod(start: DateAndTime.now()));
      final now = DateTime.now();
      final notification = savedMemNotification(
          id: 1,
          memId: memId,
          type: MemNotificationType.repeat,
          timeOfDaySeconds: 9 * 60 * 60,
          message: 'Repeat',
          createdAt: now,
          updatedAt: now);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities([
                _memWithNotification(baseMem, notification),
              ]),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(memWithPeriod),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MemListItemSubtitle), findsOneWidget);
    });

    testWidgets('displays mem with notifications but no active act',
        (tester) async {
      final now = DateTime.now();
      final notification = savedMemNotification(
          id: 1,
          memId: memId,
          type: MemNotificationType.repeat,
          timeOfDaySeconds: 9 * 60 * 60,
          message: 'Repeat',
          createdAt: now,
          updatedAt: now);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities([
                _memWithNotification(baseMem, notification),
              ]),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(baseMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.stop), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    });

    testWidgets('displays done mem without trailing button', (tester) async {
      final doneMem = Mem(memId, 'Done Mem', DateTime.now(), null);
      final now = DateTime.now();
      final notification = savedMemNotification(
          id: 1,
          memId: memId,
          type: MemNotificationType.repeat,
          timeOfDaySeconds: 9 * 60 * 60,
          message: 'Repeat',
          createdAt: now,
          updatedAt: now);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities([
                _memWithNotification(baseMem, notification),
              ]),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(doneMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(find.byIcon(Icons.stop), findsOneWidget); // leading に表示される
    });

    testWidgets('displays mem without period and notifications disabled',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
            // MemListItemSubtitleが使用するmemByMemIdProviderをモック
            memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([savedMemFromDomain(baseMem)])),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(baseMem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final listTile = tester.widget<ListTile>(find.byType(ListTile));
      expect(listTile.subtitle, isNull);
    });

    testWidgets(
        'displays active act with timer in title and pause/stop buttons',
        (tester) async {
      final activeAct = ActiveAct(
          memId,
          DateAndTime.from(
              DateTime.now().subtract(const Duration(minutes: 5))));
      final mem = Mem(memId, 'Test Mem', null, null, latestAct: activeAct);
      final now = DateTime.now();
      final notification = savedMemNotification(
          id: 1,
          memId: memId,
          type: MemNotificationType.repeat,
          timeOfDaySeconds: 9 * 60 * 60,
          message: 'Repeat',
          createdAt: now,
          updatedAt: now);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities([
                _memWithNotification(mem, notification),
              ]),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(mem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // アクティブなアクトがある場合、タイトルにLiveElapsedTimeTextが表示される
      expect(find.byType(LiveElapsedTimeText), findsOneWidget);
      // leadingにpauseボタンが表示される
      expect(find.byIcon(Icons.pause), findsOneWidget);
      // trailingにstopボタンが表示される
      expect(find.byIcon(Icons.stop), findsOneWidget);
      // subtitleが表示される
      expect(find.byType(MemListItemSubtitle), findsOneWidget);
    });

    testWidgets(
        'displays paused act with close button in leading and play button in trailing',
        (tester) async {
      final pausedAct =
          PausedAct(memId, DateTime.now().subtract(const Duration(minutes: 5)));
      final mem = Mem(memId, 'Test Mem', null, null, latestAct: pausedAct);
      final now = DateTime.now();
      final notification = savedMemNotification(
          id: 1,
          memId: memId,
          type: MemNotificationType.repeat,
          timeOfDaySeconds: 9 * 60 * 60,
          message: 'Repeat',
          createdAt: now,
          updatedAt: now);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities([
                _memWithNotification(mem, notification),
              ]),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MemListItemView(mem),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // leadingにcloseボタンが表示される
      expect(find.byIcon(Icons.close), findsOneWidget);
      // trailingにplayボタンが表示される
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      // subtitleが表示される
      expect(find.byType(MemListItemSubtitle), findsOneWidget);
    });

    group('callbacks', () {
      testWidgets('calls doneMem when checkbox is checked', (tester) async {
        final fakeMemEntities = _FakeMemEntities([savedMemFromDomain(baseMem)]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                  (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
              memEntitiesProvider.overrideWith(() => fakeMemEntities),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(baseMem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
        checkbox.onChanged!(true);
        await tester.pump();

        expect(fakeMemEntities._doneMemCallCount, 1);
        expect(fakeMemEntities._lastDoneMemId, memId);
      });

      testWidgets('calls undoneMem when checkbox is unchecked', (tester) async {
        final doneMem = Mem(memId, 'Done Mem', DateTime.now(), null);
        final fakeMemEntities = _FakeMemEntities([savedMemFromDomain(doneMem)]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                  (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
              memEntitiesProvider.overrideWith(() => fakeMemEntities),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(doneMem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
        checkbox.onChanged!(false);
        await tester.pump();

        expect(fakeMemEntities._undoneMemCallCount, 1);
        expect(fakeMemEntities._lastUndoneMemId, memId);
      });

      testWidgets('calls startActby when start button is tapped',
          (tester) async {
        final now = DateTime.now();
        final notification = savedMemNotification(
            id: 1,
            memId: memId,
            type: MemNotificationType.repeat,
            timeOfDaySeconds: 9 * 60 * 60,
            message: 'Repeat',
            createdAt: now,
            updatedAt: now);
        final fakeActEntities = _FakeActEntities();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  _memWithNotification(baseMem, notification),
                ]),
              ),
              actEntitiesProvider.overrideWith(() => fakeActEntities),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(baseMem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.play_arrow));
        await tester.pump();

        expect(fakeActEntities._startActbyCallCount, 1);
        expect(fakeActEntities._lastStartActbyMemId, memId);
      });

      testWidgets('calls resumeActBy when play is tapped while paused',
          (tester) async {
        final now = DateTime.now();
        final pausedAct =
            PausedAct(memId, now.subtract(const Duration(minutes: 5)));
        final mem = Mem(memId, 'Test Mem', null, null, latestAct: pausedAct);
        final notification = savedMemNotification(
            id: 1,
            memId: memId,
            type: MemNotificationType.repeat,
            timeOfDaySeconds: 9 * 60 * 60,
            message: 'Repeat',
            createdAt: now,
            updatedAt: now);
        final fakeActEntities = _FakeActEntities();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  _memWithNotification(mem, notification),
                ]),
              ),
              actEntitiesProvider.overrideWith(() => fakeActEntities),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.play_arrow));
        await tester.pump();

        expect(fakeActEntities._resumeActByCallCount, 1);
        expect(fakeActEntities._lastResumeActByMemId, memId);
        expect(fakeActEntities._startActbyCallCount, 0);
      });

      testWidgets('calls finishActby when stop button is tapped',
          (tester) async {
        final activeAct = ActiveAct(
            memId,
            DateAndTime.from(
                DateTime.now().subtract(const Duration(minutes: 5))));
        final mem = Mem(memId, 'Test Mem', null, null, latestAct: activeAct);
        final now = DateTime.now();
        final notification = savedMemNotification(
            id: 1,
            memId: memId,
            type: MemNotificationType.repeat,
            timeOfDaySeconds: 9 * 60 * 60,
            message: 'Repeat',
            createdAt: now,
            updatedAt: now);
        final fakeActEntities = _FakeActEntities();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  _memWithNotification(mem, notification),
                ]),
              ),
              actEntitiesProvider.overrideWith(() => fakeActEntities),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.stop));
        await tester.pump();

        expect(fakeActEntities._finishActbyCallCount, 1);
        expect(fakeActEntities._lastFinishActbyMemId, memId);
      });

      testWidgets(
          'calls skipActBy when skip is chosen from completion dialog after long press on stop',
          (tester) async {
        final now = DateTime.now();
        final notification = savedMemNotification(
            id: 1,
            memId: memId,
            type: MemNotificationType.repeat,
            timeOfDaySeconds: 9 * 60 * 60,
            message: 'Repeat',
            createdAt: now,
            updatedAt: now);
        final fakeActEntities = _FakeActEntities();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  _memWithNotification(baseMem, notification),
                ]),
              ),
              actEntitiesProvider.overrideWith(() => fakeActEntities),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(baseMem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.longPress(find.byIcon(Icons.stop));
        await tester.pumpAndSettle();

        await tester.tap(find.text(buildL10n().memListCompletionDialogSkip));
        await tester.pump();

        expect(fakeActEntities._skipActByCallCount, 1);
        expect(fakeActEntities._lastSkipActByMemId, memId);
        expect(fakeActEntities._finishActbyCallCount, 0);
      });

      testWidgets(
          'does not open skip dialog when stop is long pressed during active act',
          (tester) async {
        final activeAct = ActiveAct(
            memId,
            DateAndTime.from(
                DateTime.now().subtract(const Duration(minutes: 5))));
        final mem = Mem(memId, 'Test Mem', null, null, latestAct: activeAct);
        final now = DateTime.now();
        final notification = savedMemNotification(
            id: 1,
            memId: memId,
            type: MemNotificationType.repeat,
            timeOfDaySeconds: 9 * 60 * 60,
            message: 'Repeat',
            createdAt: now,
            updatedAt: now);
        final fakeActEntities = _FakeActEntities();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  _memWithNotification(mem, notification),
                ]),
              ),
              actEntitiesProvider.overrideWith(() => fakeActEntities),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.longPress(find.byIcon(Icons.stop));
        await tester.pumpAndSettle();

        expect(
            find.text(buildL10n().memListCompletionDialogSkip), findsNothing);
        expect(fakeActEntities._skipActByCallCount, 0);
      });

      testWidgets('calls pauseByMemId when pause button is tapped',
          (tester) async {
        final activeAct = ActiveAct(
            memId,
            DateAndTime.from(
                DateTime.now().subtract(const Duration(minutes: 5))));
        final mem = Mem(memId, 'Test Mem', null, null, latestAct: activeAct);
        final now = DateTime.now();
        final notification = savedMemNotification(
            id: 1,
            memId: memId,
            type: MemNotificationType.repeat,
            timeOfDaySeconds: 9 * 60 * 60,
            message: 'Repeat',
            createdAt: now,
            updatedAt: now);
        final fakeActEntities = _FakeActEntities();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  _memWithNotification(mem, notification),
                ]),
              ),
              actEntitiesProvider.overrideWith(() => fakeActEntities),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.pause));
        await tester.pump();

        expect(fakeActEntities._pauseByMemIdCallCount, 1);
        expect(fakeActEntities._lastPauseByMemId, memId);
      });

      testWidgets('calls unpauseByMemId when unpause button is tapped',
          (tester) async {
        final pausedAct = PausedAct(
            memId, DateTime.now().subtract(const Duration(minutes: 5)));
        final mem = Mem(memId, 'Test Mem', null, null, latestAct: pausedAct);
        final now = DateTime.now();
        final notification = savedMemNotification(
            id: 1,
            memId: memId,
            type: MemNotificationType.repeat,
            timeOfDaySeconds: 9 * 60 * 60,
            message: 'Repeat',
            createdAt: now,
            updatedAt: now);
        final fakeActEntities = _FakeActEntities();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  _memWithNotification(mem, notification),
                ]),
              ),
              actEntitiesProvider.overrideWith(() => fakeActEntities),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.close));
        await tester.pump();

        expect(fakeActEntities._unpauseByMemIdCallCount, 1);
        expect(fakeActEntities._lastUnpauseByMemId, memId);
      });

      testWidgets('calls onTap when ListTile is tapped', (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                  (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
              memEntitiesProvider.overrideWith(
                  () => _FakeMemEntities([savedMemFromDomain(baseMem)])),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(baseMem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final listTile = tester.widget<ListTile>(find.byType(ListTile));
        expect(listTile.onTap, isNotNull);
        listTile.onTap?.call();
      });

      testWidgets('shows today count and target', (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                  (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  savedMemFromDomain(baseMem).updatedWith(
                    target: () => _countTarget(memId),
                  ),
                ]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) async => {memId: 2},
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(baseMem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Test Mem'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text(' / '), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
      });

      testWidgets('keeps state time when the target is a count',
          (tester) async {
        final mem = Mem(
          memId,
          'Test Mem',
          null,
          null,
          latestAct: ActiveAct(
            memId,
            DateAndTime.from(
              DateTime.now().subtract(const Duration(minutes: 5)),
            ),
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                  (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  savedMemFromDomain(mem).updatedWith(
                    target: () => _countTarget(memId),
                  ),
                ]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) async => {memId: 2},
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LiveElapsedTimeText), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        final row = tester.getRect(
          find
              .ancestor(
                of: find.byType(LiveElapsedTimeText),
                matching: find.byType(Row),
              )
              .first,
        );
        expect(
          tester.getCenter(find.byType(LiveElapsedTimeText)).dx,
          closeTo(row.center.dx, 1),
        );
        expect(
          tester.getTopRight(find.text('3')).dx,
          closeTo(row.right, 1),
        );
        expect(
          tester.getTopLeft(find.byType(LiveElapsedTimeText)).dx,
          lessThan(tester.getTopLeft(find.text('2')).dx),
        );
      });

      testWidgets('shows 0 and the target once the daily count is reached',
          (tester) async {
        const targetValue = 3;
        await _pumpMemListCount(
          tester,
          memId: memId,
          mem: baseMem,
          target: _countTarget(memId, value: targetValue),
          todayCount: targetValue,
        );

        expect(find.text('0'), findsOneWidget);
        expect(find.text('$targetValue'), findsOneWidget);
      });

      testWidgets('shows 0 for a count target when the viewed day has no acts',
          (tester) async {
        const targetValue = 2;
        await _pumpMemListCount(
          tester,
          memId: memId,
          mem: _memEndedDaysBefore(memId, DateTime.daysPerWeek - 1),
          target: _countTarget(
            memId,
            value: targetValue,
            period: Period.aWeek,
          ),
          todayCount: 0,
          periodCounts: {memId: 0},
        );

        expect(find.text('0'), findsOneWidget);
        expect(find.text(' / '), findsNWidgets(2));
        expect(find.text('$targetValue'), findsOneWidget);
        expect(find.text('w'), findsOneWidget);
      });

      testWidgets('shows period count while the weekly target is unmet',
          (tester) async {
        const todayCount = 9;
        const weekCount = 1;
        const targetValue = 2;
        await _pumpMemListCount(
          tester,
          memId: memId,
          mem: _memEndedDaysBefore(memId, DateTime.daysPerWeek - 1),
          target: _countTarget(
            memId,
            value: targetValue,
            period: Period.aWeek,
          ),
          todayCount: todayCount,
          periodCounts: {memId: weekCount},
        );

        expect(find.text('$weekCount'), findsOneWidget);
        expect(find.text(' / '), findsNWidgets(2));
        expect(find.text('$targetValue'), findsOneWidget);
        expect(find.text('w'), findsOneWidget);
        expect(find.text('0~'), findsNothing);
        expect(find.text('$todayCount'), findsNothing);
      });

      testWidgets('shows period count once the weekly count is reached',
          (tester) async {
        const todayCount = 9;
        const targetValue = 2;
        await _pumpMemListCount(
          tester,
          memId: memId,
          mem: _memEndedDaysBefore(memId, 0),
          target: _countTarget(
            memId,
            value: targetValue,
            period: Period.aWeek,
          ),
          todayCount: todayCount,
          periodCounts: {memId: targetValue},
        );

        // 分子・分母とも達成件数
        expect(find.text('$targetValue'), findsNWidgets(2));
        expect(find.text(' / '), findsNWidgets(2));
        expect(find.text('w'), findsOneWidget);
        expect(find.text('0~'), findsNothing);
        expect(find.text('0'), findsNothing);
        expect(find.text('$todayCount'), findsNothing);
      });

      testWidgets(
          'shows period count when a week has passed since the last act',
          (tester) async {
        const todayCount = 9;
        const weekCount = 1;
        const targetValue = 2;
        await _pumpMemListCount(
          tester,
          memId: memId,
          mem: _memEndedDaysBefore(memId, DateTime.daysPerWeek),
          target: _countTarget(
            memId,
            value: targetValue,
            period: Period.aWeek,
          ),
          todayCount: todayCount,
          periodCounts: {memId: weekCount},
        );

        expect(find.text('$weekCount'), findsOneWidget);
        expect(find.text(' / '), findsNWidgets(2));
        expect(find.text('$targetValue'), findsOneWidget);
        expect(find.text('w'), findsOneWidget);
        expect(find.text('0~'), findsNothing);
        expect(find.text('0'), findsNothing);
        expect(find.text('$todayCount'), findsNothing);
      });

      testWidgets(
          'shows period count for a count target that is not a day or a week',
          (tester) async {
        const dayCount = 4;
        const periodCount = 7;
        const targetValue = 3;
        await _pumpMemListCount(
          tester,
          memId: memId,
          mem: baseMem,
          target: _countTarget(
            memId,
            value: targetValue,
            period: Period.aMonth,
          ),
          todayCount: dayCount,
          periodCounts: {memId: periodCount},
        );

        expect(find.text('$periodCount'), findsOneWidget);
        expect(find.text('$dayCount'), findsNothing);
        expect(find.text(' / '), findsNWidgets(2));
        expect(find.text('$targetValue'), findsOneWidget);
        expect(find.text('m'), findsOneWidget);
        expect(find.text('0~'), findsNothing);
        expect(find.text('0'), findsNothing);
      });

      testWidgets('shows each rate and the lifetime amount', (tester) async {
        // 日。1 日の行では換算しないので 2d
        const twoDays = 2;
        // 月。3 か月は 3m
        const threeMonths = 3;
        const once = 1;
        const lifetimeCount = 5;
        const todayCount = 4;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([]),
              ),
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  savedMemFromDomain(baseMem).updatedWith(
                    rates: () => [
                      Rate(
                        type: TargetType.equalTo,
                        periodUnitCount: twoDays,
                        unit: TargetUnit.count,
                        amount: once,
                        periodUnit: PeriodUnit.day,
                      ),
                      Rate(
                        type: TargetType.equalTo,
                        periodUnitCount: threeMonths,
                        unit: TargetUnit.count,
                        amount: once,
                        periodUnit: PeriodUnit.month,
                      ),
                      Rate(
                        type: TargetType.equalTo,
                        periodUnitCount: lifetimeCount,
                        unit: TargetUnit.count,
                        amount: null,
                        periodUnit: PeriodUnit.all,
                      ),
                    ],
                  ),
                ]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) async => <int, int>{},
              ),
              actsByMemIdAndDayProvider(
                memId,
                DateAndTime.now().logicalDay(
                  const TimeOfDay(hour: 0, minute: 0),
                ),
              ).overrideWith(
                (ref) async => _countActs(memId, todayCount),
              ),
              actsByMemIdAndPeriodProvider.overrideWith(
                (ref, args) async => _countActs(args.$1, todayCount),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(baseMem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('$todayCount'), findsNWidgets(3));
        expect(find.text('$once'), findsNWidgets(2));
        expect(find.text('$lifetimeCount'), findsOneWidget);
        expect(find.text('2d'), findsOneWidget);
        expect(find.text('3m'), findsOneWidget);
        expect(find.text('all'), findsOneWidget);
        expect(find.text('d'), findsNothing);
        expect(find.text('m'), findsNothing);
      });

      testWidgets('hides the count while the period count is still loading',
          (tester) async {
        final pending = Completer<Map<int, int>>();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([]),
              ),
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  savedMemFromDomain(baseMem).updatedWith(
                    target: () => _countTarget(memId),
                  ),
                ]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) => pending.future,
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(baseMem),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Test Mem'), findsOneWidget);
        expect(find.text('3'), findsNothing);
        expect(
          tester.widget<ListTile>(find.byType(ListTile)).subtitle,
          isNotNull,
        );

        pending.complete({memId: 2});
        await tester.pumpAndSettle();

        expect(find.text('2'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
      });

      testWidgets(
          'shows the unshifted due time while the period count is still loading',
          (tester) async {
        // 時。繰り返し通知。回数取得前に nextNotifyAt へ落ちるとこの時刻が出る
        const notifyHour = 1;
        // 時。通知より遅い期間の終わり。回数で翌日へずらす前の due はこの時刻
        const periodEndHour = 15;
        // 回。週の回数目標。取得前は達成して翌日へずらさない
        const weeklyTarget = 3;
        final pending = Completer<Map<int, int>>();
        final now = DateTime.now();
        final end = DateAndTime(now.year, now.month, now.day, periodEndHour);
        final mem = Mem(
          memId,
          'Test Mem',
          null,
          DateAndTimePeriod(
            start: DateAndTime(now.year, now.month, now.day - 1),
            end: end,
          ),
        );
        final notification = savedMemNotification(
          id: 1,
          memId: memId,
          type: MemNotificationType.repeat,
          timeOfDaySeconds: notifyHour * Duration.secondsPerHour,
          message: 'Repeat',
          createdAt: now,
          updatedAt: now,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  _memWithNotification(
                    mem,
                    notification,
                    target: _countTarget(
                      memId,
                      value: weeklyTarget,
                      period: Period.aWeek,
                    ),
                  ),
                ]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) => pending.future,
              ),
              actsByMemIdAndPeriodProvider.overrideWith(
                (ref, args) => Completer<List<Act>>().future,
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pump();

        final context = tester.element(find.byType(MemListItemSubtitle));
        final notifyTime =
            const TimeOfDay(hour: notifyHour, minute: 0).format(context);
        final periodTime =
            const TimeOfDay(hour: periodEndHour, minute: 0).format(context);
        final dueTexts = tester.widgetList<Text>(find.text(periodTime));

        expect(find.text(notifyTime), findsNothing);
        expect(dueTexts, hasLength(2));
        expect(
          dueTexts.where((text) => text.style?.color == warningColor),
          DateTime.now().isAfter(end) ? hasLength(1) : isEmpty,
        );
      });

      testWidgets('shows recorded time and the time target', (tester) async {
        const targetSeconds = 2 * Duration.secondsPerHour;
        const recorded = Duration(hours: 1, minutes: 30);
        final day = DateAndTime.now().logicalDay(
          const TimeOfDay(hour: 0, minute: 0),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([]),
              ),
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  savedMemFromDomain(baseMem).updatedWith(
                    target: () => Target(
                      memId: memId,
                      targetType: TargetType.equalTo,
                      targetUnit: TargetUnit.time,
                      value: targetSeconds,
                      period: Period.aDay,
                    ),
                  ),
                ]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) async => <int, int>{},
              ),
              actsByMemIdAndDayProvider(memId, day).overrideWith(
                (ref) async => _recordedActs(memId, recorded),
              ),
              actsByMemIdAndPeriodProvider.overrideWith(
                (ref, args) async => _recordedActs(args.$1, recorded),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(baseMem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(recorded.format()), findsOneWidget);
        expect(
          find.text(const Duration(seconds: targetSeconds).format()),
          findsOneWidget,
        );
      });

      testWidgets('shows period recorded time over a weekly time target',
          (tester) async {
        const targetSeconds = 3 * Duration.secondsPerHour;
        const weekRecorded = Duration(hours: 1, minutes: 30);
        const todayRecorded = Duration(minutes: 10);
        const startOfDay = TimeOfDay(hour: 0, minute: 0);
        final day = DateAndTime.now().logicalDay(startOfDay);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([]),
              ),
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  savedMemFromDomain(baseMem).updatedWith(
                    target: () => Target(
                      memId: memId,
                      targetType: TargetType.equalTo,
                      targetUnit: TargetUnit.time,
                      value: targetSeconds,
                      period: Period.aWeek,
                    ),
                  ),
                ]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) async => <int, int>{},
              ),
              actsByMemIdAndDayProvider(memId, day).overrideWith(
                (ref) async => _recordedActs(memId, todayRecorded),
              ),
              actsByMemIdAndPeriodProvider.overrideWith(
                (ref, args) async => _recordedActs(args.$1, weekRecorded),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(baseMem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(weekRecorded.format()), findsOneWidget);
        expect(find.text(todayRecorded.format()), findsNothing);
        expect(
          find.text(const Duration(seconds: targetSeconds).format()),
          findsOneWidget,
        );
        expect(find.text(' / '), findsNWidgets(2));
        expect(find.text('w'), findsOneWidget);
        expect(find.text('25 m 43 s~'), findsNothing);
      });
    });

    group('next time after last act', () {
      const interval = Duration(hours: 2);

      // 間隔が日付をまたぐと一覧はその時刻を出さない
      bool intervalStaysOnActDay(DateTime end) {
        final next = end.add(interval);
        return end.year == next.year &&
            end.month == next.month &&
            end.day == next.day;
      }

      DateTime endWhoseIntervalStaysOnItsDay(
        DateTime end, {
        required bool nextIsAhead,
      }) {
        if (intervalStaysOnActDay(end)) return end;
        final now = DateTime.now();
        final startOfToday = DateTime(now.year, now.month, now.day);
        final day = nextIsAhead
            ? startOfToday.add(const Duration(days: 1))
            : startOfToday.subtract(const Duration(days: 1));
        final atNoon = DateTime(day.year, day.month, day.day, _noonHour);
        return nextIsAhead ? atNoon.subtract(interval) : atNoon;
      }

      Target intervalTarget() => Target(
            memId: memId,
            targetType: TargetType.equalTo,
            targetUnit: TargetUnit.count,
            value: 4,
            period: Period.aDay,
            secondsAfterLastAct: interval.inSeconds,
          );

      const endedHoursAgo = 3;
      const minutesAgoWhileNextIsAhead = 30;
      const notifyMinutesAgo = 90;
      const belowTargetCount = 1;

      // 開始が前日だと、回数達成後の通知日が今日の過去時刻になり赤くなる
      DateTime endWhoseStartStaysOnToday(DateTime now) {
        final end = now.subtract(const Duration(hours: endedHoursAgo));
        final start = end.subtract(const Duration(minutes: _actMinutes));
        final startIsToday = start.year == now.year &&
            start.month == now.month &&
            start.day == now.day;
        if (startIsToday) return end;
        return DateTime(now.year, now.month, now.day).add(
          const Duration(minutes: _actMinutes),
        );
      }

      TimeOfDay notifyAlreadyPassedToday(DateTime now) {
        final startOfToday = DateTime(now.year, now.month, now.day);
        final passed = now.subtract(const Duration(minutes: notifyMinutesAgo));
        return TimeOfDay.fromDateTime(
          passed.isBefore(startOfToday) ? startOfToday : passed,
        );
      }

      Mem memEndedAt(DateTime endedAt) {
        final end = DateAndTime.from(endedAt, timeOfDay: endedAt);
        return Mem(
          memId,
          'Test Mem',
          null,
          null,
          latestAct: Act.by(
            memId,
            startWhen: end.subtract(const Duration(minutes: _actMinutes)),
            endWhen: end,
          ),
        );
      }

      Rate everyInterval() => Rate(
            type: TargetType.equalTo,
            periodUnitCount: interval.inHours,
            unit: TargetUnit.count,
            amount: 1,
            periodUnit: PeriodUnit.hour,
          );

      List<Act> actsOf(Mem mem, int count) {
        final latest = mem.latestAct;
        if (latest == null) return const [];
        return [
          for (var i = 0; i < count; i++) latest,
        ];
      }

      Future<void> pump(WidgetTester tester, Mem mem) async {
        final now = DateTime.now();
        final day = DateAndTime.from(now, timeOfDay: now)
            .logicalDay(const TimeOfDay(hour: 0, minute: 0));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                  (ref) => ListValueStateNotifier<MemNotificationEntityV1>([])),
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  savedMemFromDomain(mem).updatedWith(
                    target: () => intervalTarget(),
                    rates: () => [
                      Rate.ofTarget(intervalTarget())!,
                      everyInterval(),
                    ],
                  ),
                ]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) async => {memId: belowTargetCount},
              ),
              actsByMemIdAndPeriodProvider.overrideWith(
                (ref, args) async => actsOf(mem, belowTargetCount),
              ),
              actsByMemIdAndDayProvider(
                memId,
                DateTime(day.year, day.month, day.day),
              ).overrideWith((ref) async => actsOf(mem, belowTargetCount)),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> expectClock(
        WidgetTester tester,
        DateTime endedAt,
        Matcher color,
      ) async {
        final mem = memEndedAt(endedAt);
        await pump(tester, mem);
        final due = mem.dueAt(
          DateTimeExt.startOfToday(const TimeOfDay(hour: 0, minute: 0)),
          rates: [
            Rate.ofTarget(intervalTarget())!,
            everyInterval(),
          ],
          acts: actsOf(mem, belowTargetCount),
        )!;
        final formatted = TimeOfDay.fromDateTime(due.at).format(
          tester.element(find.byType(MemListItemSubtitle)),
        );

        expect(find.byType(MemListItemSubtitle), findsOneWidget);
        expect(find.text(formatted), findsOneWidget);
        expect(
          tester.widget<Text>(find.text(formatted)).style?.color,
          color,
        );
        expect(
          tester.widget<ListTile>(find.byType(ListTile)).subtitle,
          isNotNull,
        );
      }

      testWidgets('shows the clock in red when the next time has passed',
          (tester) async {
        await expectClock(
          tester,
          endWhoseIntervalStaysOnItsDay(
            DateTime.now().subtract(const Duration(hours: endedHoursAgo)),
            nextIsAhead: false,
          ),
          equals(warningColor),
        );
      });

      testWidgets('shows the clock without red when the next time is ahead',
          (tester) async {
        await expectClock(
          tester,
          endWhoseIntervalStaysOnItsDay(
            DateTime.now().subtract(
              const Duration(minutes: minutesAgoWhileNextIsAhead),
            ),
            nextIsAhead: true,
          ),
          isNot(equals(warningColor)),
        );
      });

      Future<void> pumpWithNotify(
        WidgetTester tester, {
        required Mem mem,
        required TimeOfDay notify,
        required int todayCount,
      }) async {
        final now = DateTime.now();
        final notification = savedMemNotification(
          id: 1,
          memId: memId,
          type: MemNotificationType.repeat,
          timeOfDaySeconds: notify.hour * Duration.secondsPerHour +
              notify.minute * Duration.secondsPerMinute,
          message: 'Repeat',
          createdAt: now,
          updatedAt: now,
        );
        final day = DateAndTime.from(now, timeOfDay: now)
            .logicalDay(const TimeOfDay(hour: 0, minute: 0));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  _memWithNotification(
                    mem,
                    notification,
                    target: intervalTarget(),
                    rates: [
                      Rate.ofTarget(intervalTarget())!,
                      everyInterval(),
                    ],
                  ),
                ]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) async => {memId: todayCount},
              ),
              actsByMemIdAndPeriodProvider.overrideWith(
                (ref, args) async => actsOf(mem, todayCount),
              ),
              actsByMemIdAndDayProvider(
                memId,
                DateTime(day.year, day.month, day.day),
              ).overrideWith((ref) async => actsOf(mem, todayCount)),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      testWidgets(
          'shows one clock with the time after the last act when a notification time is also set',
          (tester) async {
        final now = DateTime.now();
        final endedAt = endWhoseIntervalStaysOnItsDay(
          now.subtract(const Duration(hours: endedHoursAgo)),
          nextIsAhead: false,
        );
        final notify = TimeOfDay.fromDateTime(
          now.subtract(const Duration(minutes: notifyMinutesAgo)),
        );
        await pumpWithNotify(
          tester,
          mem: memEndedAt(endedAt),
          notify: notify,
          todayCount: belowTargetCount,
        );

        final context = tester.element(find.byType(MemListItemSubtitle));
        final mem = memEndedAt(endedAt);
        final due = mem.dueAt(
          DateTimeExt.startOfToday(const TimeOfDay(hour: 0, minute: 0)),
          rates: [
            Rate.ofTarget(intervalTarget())!,
            everyInterval(),
          ],
          acts: actsOf(mem, belowTargetCount),
          routine: Routine.of(timeOfDay: notify),
        )!;
        expect(
          find.text(TimeOfDay.fromDateTime(due.at).format(context)),
          findsOneWidget,
        );
      });

      testWidgets(
          'shows the next day notification time once the daily count is reached',
          (tester) async {
        final now = DateTime.now();
        final endedAt = endWhoseStartStaysOnToday(now);
        final notify = notifyAlreadyPassedToday(now);
        await pumpWithNotify(
          tester,
          mem: memEndedAt(endedAt),
          notify: notify,
          todayCount: intervalTarget().value,
        );

        final context = tester.element(find.byType(MemListItemSubtitle));
        final next =
            DateAndTime.from(endedAt, timeOfDay: endedAt).add(interval);
        final notifyText = find.text(notify.format(context));
        expect(notifyText, findsOneWidget);
        expect(
          find.text(TimeOfDay.fromDateTime(next).format(context)),
          findsNothing,
        );
        expect(
          tester.widget<Text>(notifyText).style?.color,
          isNot(equals(warningColor)),
        );
      });

      testWidgets(
          'hides the interval clock once the daily count is reached and there is no notification',
          (tester) async {
        final endedAt = DateTime.now().subtract(
          const Duration(hours: endedHoursAgo),
        );
        final mem = memEndedAt(endedAt);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memNotificationsByMemIdProvider(memId).overrideWith(
                (ref) => ListValueStateNotifier<MemNotificationEntityV1>([]),
              ),
              memEntitiesProvider.overrideWith(
                () => _FakeMemEntities([
                  savedMemFromDomain(mem).updatedWith(
                    target: () => intervalTarget(),
                    rates: () => [
                      Rate.ofTarget(intervalTarget())!,
                      everyInterval(),
                    ],
                  ),
                ]),
              ),
              preferenceProvider(startOfDayKey)
                  .overrideWith(() => _FakeStartOfDay()),
              listPeriodCountByMemIdProvider.overrideWith(
                (ref) async => {memId: intervalTarget().value},
              ),
              actsByMemIdAndPeriodProvider.overrideWith(
                (ref, args) async => actsOf(mem, intervalTarget().value),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final due = mem.dueAt(
          DateTimeExt.startOfToday(const TimeOfDay(hour: 0, minute: 0)),
          rates: [
            Rate.ofTarget(intervalTarget())!,
            everyInterval(),
          ],
          acts: actsOf(mem, intervalTarget().value),
        )!;
        final context = tester.element(find.byType(MemListItemSubtitle));
        final intervalClock = TimeOfDay.fromDateTime(
          DateAndTime.from(endedAt, timeOfDay: endedAt).add(interval),
        ).format(context);

        expect(find.byType(MemListItemSubtitle), findsOneWidget);
        expect(
          find.text(TimeOfDay.fromDateTime(due.at).format(context)),
          findsOneWidget,
        );
        expect(find.text(intervalClock), findsNothing);
      });
    });

    group('undone children', () {
      const repeatNotifyHour = 9;

      Future<void> pump(
        WidgetTester tester, {
        required Mem mem,
        bool withNotification = false,
        Set<int>? parentIds,
        _FakeMemEntities? memEntities,
        _FakeActEntities? actEntities,
      }) async {
        final now = DateTime.now();
        final notification = withNotification
            ? savedMemNotification(
                id: 1,
                memId: memId,
                type: MemNotificationType.repeat,
                timeOfDaySeconds: repeatNotifyHour * Duration.secondsPerHour,
                message: 'Repeat',
                createdAt: now,
                updatedAt: now,
              )
            : null;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              memEntitiesProvider.overrideWith(
                () =>
                    memEntities ??
                    _FakeMemEntities([
                      notification == null
                          ? savedMemFromDomain(mem)
                          : _memWithNotification(mem, notification),
                    ]),
              ),
              parentMemIdsWithUndoneChildrenProvider.overrideWithValue(
                parentIds ?? {memId},
              ),
              if (actEntities != null)
                actEntitiesProvider.overrideWith(() => actEntities),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MemListItemView(mem),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      void expectParentIconLeading(WidgetTester tester) {
        final leading = tester.widget<ListTile>(find.byType(ListTile)).leading;
        expect(leading, isA<LeadingIconButton>());
        expect(
          find.descendant(
            of: find.byWidget(leading!),
            matching: find.byIcon(Icons.account_tree),
          ),
          findsOneWidget,
        );
      }

      testWidgets(
          'shows a parent icon instead of the checkbox when the id is in the set',
          (tester) async {
        await pump(tester, mem: baseMem);

        expectParentIconLeading(tester);
        expect(find.byType(MemDoneCheckbox), findsNothing);
        expect(find.byType(Checkbox), findsNothing);
        expect(find.byIcon(Icons.stop), findsNothing);
        expect(find.byIcon(Icons.play_arrow), findsNothing);
        expect(
          find.ancestor(
            of: find.byIcon(Icons.account_tree),
            matching: find.byType(IconButton),
          ),
          findsNothing,
        );
        expect(
          tester.widget<ListTile>(find.byType(ListTile)).onTap,
          isNotNull,
        );
      });

      testWidgets(
          'keeps stop and play when the id is in the set and a notification is enabled',
          (tester) async {
        final actEntities = _FakeActEntities();
        await pump(
          tester,
          mem: baseMem,
          withNotification: true,
          actEntities: actEntities,
        );

        expect(find.byIcon(Icons.stop), findsOneWidget);
        expect(find.byIcon(Icons.play_arrow), findsOneWidget);
        expect(find.byIcon(Icons.account_tree), findsNothing);
        expect(find.byType(MemDoneCheckbox), findsNothing);

        await tester.tap(find.byIcon(Icons.play_arrow));
        await tester.pump();

        expect(actEntities._startActbyCallCount, 1);
        expect(actEntities._lastStartActbyMemId, memId);

        await tester.tap(find.byIcon(Icons.stop));
        await tester.pump();

        expect(actEntities._finishActbyCallCount, 1);
        expect(actEntities._lastFinishActbyMemId, memId);
      });

      testWidgets(
          'keeps the checkbox when the mem is done even if the id is in the set',
          (tester) async {
        final doneMem = Mem(memId, 'Done Mem', DateTime.now(), null);
        final memEntities = _FakeMemEntities([savedMemFromDomain(doneMem)]);
        await pump(tester, mem: doneMem, memEntities: memEntities);

        expect(find.byIcon(Icons.account_tree), findsNothing);
        final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
        expect(checkbox.value, isTrue);

        checkbox.onChanged!(false);
        await tester.pump();

        expect(memEntities._undoneMemCallCount, 1);
        expect(memEntities._lastUndoneMemId, memId);
      });

      testWidgets(
          'keeps pause and stop while an act is active and the id is in the set',
          (tester) async {
        final mem = Mem(
          memId,
          'Test Mem',
          null,
          null,
          latestAct: ActiveAct(
            memId,
            DateAndTime.from(
              DateTime.now().subtract(const Duration(minutes: 5)),
            ),
          ),
        );
        await pump(tester, mem: mem, withNotification: true);

        expect(find.byIcon(Icons.pause), findsOneWidget);
        expect(find.byIcon(Icons.stop), findsOneWidget);
        expect(find.byIcon(Icons.account_tree), findsNothing);
        expect(find.byIcon(Icons.play_arrow), findsNothing);
      });

      testWidgets(
          'hides pause and stop while an act is active and the id is in the set without a notification',
          (tester) async {
        final mem = Mem(
          memId,
          'Test Mem',
          null,
          null,
          latestAct: ActiveAct(
            memId,
            DateAndTime.from(
              DateTime.now().subtract(const Duration(minutes: 5)),
            ),
          ),
        );
        await pump(tester, mem: mem);

        expectParentIconLeading(tester);
        expect(find.byIcon(Icons.pause), findsNothing);
        expect(find.byIcon(Icons.stop), findsNothing);
        expect(find.byIcon(Icons.play_arrow), findsNothing);
      });

      testWidgets(
          'keeps close and play while an act is paused and the id is in the set',
          (tester) async {
        final mem = Mem(
          memId,
          'Test Mem',
          null,
          null,
          latestAct: PausedAct(
            memId,
            DateTime.now().subtract(const Duration(minutes: 5)),
          ),
        );
        await pump(tester, mem: mem, withNotification: true);

        expect(find.byIcon(Icons.close), findsOneWidget);
        expect(find.byIcon(Icons.play_arrow), findsOneWidget);
        expect(find.byIcon(Icons.account_tree), findsNothing);
        expect(find.byIcon(Icons.stop), findsNothing);
      });

      testWidgets('keeps the checkbox when the id is not in the set',
          (tester) async {
        await pump(tester, mem: baseMem, parentIds: {memId + 1});

        expect(find.byType(MemDoneCheckbox), findsOneWidget);
        expect(find.byIcon(Icons.play_arrow), findsOneWidget);
        expect(find.byIcon(Icons.account_tree), findsNothing);
        expect(find.byIcon(Icons.stop), findsNothing);
      });

      testWidgets('keeps stop and play when the id is not in the set',
          (tester) async {
        await pump(
          tester,
          mem: baseMem,
          withNotification: true,
          parentIds: {memId + 1},
        );

        expect(find.byIcon(Icons.stop), findsOneWidget);
        expect(find.byIcon(Icons.play_arrow), findsOneWidget);
        expect(find.byIcon(Icons.account_tree), findsNothing);
        expect(find.byType(MemDoneCheckbox), findsNothing);
      });
    });
  });
}
