import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/acts_by_mem_id_and_day.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mem_notifications/mem_notifications_text.dart';
import 'package:mem/features/mems/list/list_acts_period.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/framework/date_and_time/weekday.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/values/colors.dart';

import '../../entity_factories.dart';

const _memId = 1;
const _startOfDay = TimeOfDay(hour: 0, minute: 0);
// 秒。act 開始の 1 時間後。due の時刻とは別
const _oneHourAfterStart = 60 * 60;
// 日。時刻の後ろに並ぶ n 日ごと
const _everyTwoDays = 2;
// 日。1 日ごとだけ「毎日」になる
const _everyDay = 1;
// 回。週の目標。達成すると due は翌日になる
const _weeklyTarget = 3;
// 回。1日の目標。一覧の期間取得ではなく、その日の Act で数える
const _dailyTarget = 2;
// 回。日の目標未満。間隔の時刻を出す
const _belowDailyTarget = 1;
// 時。繰り返し通知。間隔の時刻と被らない
const _notifyHour = 1;
// 時。前回の終了からこの時間後が due になる
const _intervalHours = 2;
// 分。終了より前の開始。終了と同じ日に収める
const _actMinutes = 30;
// 分。今日の通知時刻が過ぎているようにする
const _minutesAgo = 90;

class _FakePreference extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) => _startOfDay;
}

SavedMemNotificationEntityV1 _notification({
  required int id,
  required MemNotificationType type,
  required int time,
}) {
  final now = DateTime.now();
  return savedMemNotification(
    id: id,
    memId: _memId,
    type: type,
    timeOfDaySeconds: time,
    message: type.name,
    createdAt: now,
    updatedAt: now,
  );
}

Routine? _routineOf(List<SavedMemNotificationEntityV1> notifications) {
  TimeOfDay? clock;
  final weekdays = <int>{};
  for (final notification in notifications) {
    final domain = notification.value;
    if (!domain.isEnabled()) continue;
    if (domain.isRepeated() && domain.time != null) {
      clock = TimeOfDay(
        hour: domain.time! ~/ Duration.secondsPerHour,
        minute: (domain.time! % Duration.secondsPerHour) ~/
            Duration.secondsPerMinute,
      );
    }
    if (domain.isRepeatByDayOfWeek() && domain.time != null) {
      weekdays.add(domain.time!);
    }
  }
  return Routine.of(timeOfDay: clock, weekdays: weekdays);
}

MemEntity _mem({
  List<SavedMemNotificationEntityV1> notifications = const [],
  Iterable<Reminder> reminders = const [],
  Target? target,
  Iterable<Rate> rates = const [],
  Act? latestAct,
  DateAndTimePeriod? period,
}) =>
    savedMem(
      id: _memId,
      name: 'mem',
      latestAct: latestAct,
    ).updatedWith(
      update: period == null ? null : (mem) => mem.withPeriod(period),
      repeatedNotifications: () => [
        for (final notification in notifications) notification.toEntity(),
      ],
      reminders: () => reminders,
      target: target == null ? null : () => target,
      rates: rates.isEmpty ? null : () => rates,
      routine: () => _routineOf(notifications),
    );

MemDueAt? _dueAt(MemEntity mem, {Iterable<Act> acts = const []}) =>
    mem.dueAtFor(
      DateTimeExt.startOfToday(_startOfDay),
      acts: acts,
    );

String _everyNDay(AppLocalizations l10n, int nDay) {
  // 1 日ごとだけ「毎日」。それ以外は日数を入れる
  const everyDay = 1;
  if (nDay == everyDay) return l10n.repeatEverydayNotificationText;
  return l10n.repeatEveryNDayNotificationText('$nDay');
}

String _line(WidgetTester tester, MemEntity mem, MemDueAt dueAt) {
  final context = tester.element(find.byType(MemNotificationText));
  final l10n = buildL10n(context);
  final localizations = MaterialLocalizations.of(context);
  final locale = Localizations.localeOf(context);
  return dueAt.text(
    mem.repeatedNotifications!.map((notification) => notification.toDomain()),
    (time) => time.format(context),
    (nDay) => _everyNDay(l10n, nDay),
    (weekday) => weekdayLabel(localizations, locale, weekday),
    weekdaysInLocalizedOrder(localizations),
    l10n.afterActStartedNotificationText,
    reminders: mem.reminders,
  );
}

Future<void> _pump(
  WidgetTester tester,
  MemEntity mem, {
  List<Act> acts = const [],
  Future<List<Act>>? pendingActs,
  bool settle = true,
}) async {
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
        if (period?.start != null && period?.end != null)
          actsByMemIdAndPeriodProvider(mem.id, period!.start!, period.end!)
              .overrideWith((ref) => pendingActs ?? Future.value(acts)),
        actsByMemIdAndDayProvider(
          mem.id,
          DateTime(day.year, day.month, day.day),
        ).overrideWith((ref) => pendingActs ?? Future.value(acts)),
      ],
      child: MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        onGenerateTitle: (context) => buildL10n(context).test,
        home: const Scaffold(
          body: MemNotificationText(_memId),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void _expectLine(WidgetTester tester, String line, DateTime at) {
  expect(find.text(line), findsOneWidget);
  expect(
    tester.widget<Text>(find.text(line)).style?.color,
    DateTime.now().isAfter(at) ? warningColor : null,
  );
}

Target _weeklyCount() => Target(
      memId: _memId,
      targetType: TargetType.equalTo,
      targetUnit: TargetUnit.count,
      value: _weeklyTarget,
      period: Period.aWeek,
    );

Target _dailyCountWithInterval() => Target(
      memId: _memId,
      targetType: TargetType.equalTo,
      targetUnit: TargetUnit.count,
      value: _belowDailyTarget + 1,
      period: Period.aDay,
      secondsAfterLastAct: _intervalHours * Duration.secondsPerHour,
    );

SavedMemNotificationEntityV1 _repeatAt(TimeOfDay time) => _notification(
      id: 1,
      type: MemNotificationType.repeat,
      time: time.hour * Duration.secondsPerHour +
          time.minute * Duration.secondsPerMinute,
    );

SavedMemNotificationEntityV1 _everyNDays() => _notification(
      id: 2,
      type: MemNotificationType.repeatByNDay,
      time: _everyTwoDays,
    );

TimeOfDay _passedToday(DateTime now) {
  final start = DateTime(now.year, now.month, now.day);
  final passed = now.subtract(const Duration(minutes: _minutesAgo));
  return TimeOfDay.fromDateTime(passed.isBefore(start) ? start : passed);
}

DateTime _endWhoseIntervalStaysToday(DateTime now) {
  final start = DateTime(now.year, now.month, now.day);
  final end = now.subtract(const Duration(hours: _intervalHours + 1));
  if (!end.isBefore(start)) return end;
  // 0 時台でも間隔の 2 時間後が今日に残り、通知の 1:00 とは被らない
  return DateTime(now.year, now.month, now.day, 0, _actMinutes);
}

void main() {
  group('MemNotificationText', () {
    testWidgets('formats weekdays and after-act time from the due time',
        (tester) async {
      final mem = _mem(
        notifications: [
          _notification(
            id: 1,
            type: MemNotificationType.repeatByDayOfWeek,
            time: DateTime.monday,
          ),
          _notification(
            id: 2,
            type: MemNotificationType.repeatByDayOfWeek,
            time: DateTime.sunday,
          ),
        ],
        reminders: [
          Reminder.of(
            kind: ReminderKind.afterActStarted,
            elapsed: const Duration(seconds: _oneHourAfterStart),
          )!,
        ],
      );
      await _pump(tester, mem);

      final dueAt = _dueAt(mem)!;
      final context = tester.element(find.byType(MemNotificationText));
      final dueTime = TimeOfDay.fromDateTime(dueAt.at).format(context);
      final afterAct = const TimeOfDay(hour: 1, minute: 0).format(context);
      final line = _line(tester, mem, dueAt);
      final afterActText =
          buildL10n(context).afterActStartedNotificationText(afterAct);

      expect(dueTime, isNot(afterAct));
      expect(line, startsWith(dueTime));
      expect(line, contains(afterActText));
      _expectLine(tester, line, dueAt.at);
    });

    testWidgets(
        'shows the interval due time and n-day in one line, warning when that time has passed',
        (tester) async {
      final now = DateTime.now();
      final end = _endWhoseIntervalStaysToday(now);
      final endAt = DateAndTime.from(end, timeOfDay: end);
      final next = endAt.add(const Duration(hours: _intervalHours));
      final mem = _mem(
        notifications: [
          _repeatAt(const TimeOfDay(hour: _notifyHour, minute: 0)),
          _everyNDays(),
        ],
        target: _dailyCountWithInterval(),
        rates: [
          Rate.ofTarget(_dailyCountWithInterval())!,
          Rate(
            type: TargetType.equalTo,
            periodUnitCount: _intervalHours,
            unit: TargetUnit.count,
            amount: 1,
            periodUnit: PeriodUnit.hour,
          ),
        ],
        latestAct: Act.by(
          _memId,
          startWhen: endAt.subtract(const Duration(minutes: _actMinutes)),
          endWhen: endAt,
        ),
      );
      final acts = [mem.latestAct!];
      await _pump(tester, mem, acts: acts);

      final dueAt = _dueAt(mem, acts: acts)!;
      final context = tester.element(find.byType(MemNotificationText));
      final intervalTime = TimeOfDay.fromDateTime(next).format(context);
      final notifyTime =
          const TimeOfDay(hour: _notifyHour, minute: 0).format(context);
      final line = _line(tester, mem, dueAt);

      expect(TimeOfDay.fromDateTime(dueAt.at).format(context), intervalTime);
      expect(intervalTime, isNot(notifyTime));
      _expectLine(tester, line, dueAt.at);
      expect(find.text(notifyTime), findsNothing);
    });

    testWidgets('shows every day when the repeat interval is one day',
        (tester) async {
      final mem = _mem(
        notifications: [
          _repeatAt(const TimeOfDay(hour: _notifyHour, minute: 0)),
          _notification(
            id: 2,
            type: MemNotificationType.repeatByNDay,
            time: _everyDay,
          ),
        ],
      );
      await _pump(tester, mem);

      final dueAt = _dueAt(mem)!;
      final context = tester.element(find.byType(MemNotificationText));
      final line = _line(tester, mem, dueAt);
      final everyday = buildL10n(context).repeatEverydayNotificationText;

      expect(line, contains(everyday));
      expect(
        line,
        isNot(
          contains(
            buildL10n(context).repeatEveryNDayNotificationText('$_everyDay'),
          ),
        ),
      );
      _expectLine(tester, line, dueAt.at);
    });

    testWidgets(
        'shows the next day due time from day acts once the daily count is met',
        (tester) async {
      final now = DateTime.now();
      final notify = _passedToday(now);
      final todayAt = DateTime(
        now.year,
        now.month,
        now.day,
        notify.hour,
        notify.minute,
      );
      final ended = DateAndTime.from(now, timeOfDay: now);
      final acts = [
        for (var i = 0; i < _dailyTarget; i++)
          Act.by(
            _memId,
            startWhen: ended.subtract(Duration(minutes: _actMinutes + i)),
            endWhen: ended,
          ),
      ];
      final mem = _mem(
        notifications: [
          _repeatAt(notify),
          _everyNDays(),
        ],
        rates: [
          Rate(
            type: TargetType.equalTo,
            periodUnitCount: minimumNaturalAmount,
            unit: TargetUnit.count,
            amount: _dailyTarget,
            periodUnit: PeriodUnit.day,
          ),
        ],
        latestAct: acts.last,
      );
      await _pump(tester, mem, acts: acts);

      final dueAt = _dueAt(mem, acts: acts)!;
      final context = tester.element(find.byType(MemNotificationText));

      expect(DateTime.now().isAfter(todayAt), isTrue);
      expect(DateTime.now().isAfter(dueAt.at), isFalse);
      expect(
        TimeOfDay.fromDateTime(dueAt.at).format(context),
        notify.format(context),
      );
      _expectLine(tester, _line(tester, mem, dueAt), dueAt.at);
    });

    testWidgets(
        'shows the next window due time without warning once the weekly count is met',
        (tester) async {
      final now = DateTime.now();
      final notify = _passedToday(now);
      final todayAt = DateTime(
        now.year,
        now.month,
        now.day,
        notify.hour,
        notify.minute,
      );
      final ended = DateAndTime.from(now, timeOfDay: now);
      final acts = [
        for (var i = 0; i < _weeklyTarget; i++)
          Act.by(
            _memId,
            startWhen: ended.subtract(Duration(minutes: _actMinutes + i)),
            endWhen: ended,
          ),
      ];
      final mem = _mem(
        notifications: [
          _repeatAt(notify),
          _everyNDays(),
        ],
        target: _weeklyCount(),
        latestAct: acts.last,
      );
      await _pump(tester, mem, acts: acts);

      final dueAt = _dueAt(mem, acts: acts)!;
      final context = tester.element(find.byType(MemNotificationText));

      expect(DateTime.now().isAfter(todayAt), isTrue);
      expect(DateTime.now().isAfter(dueAt.at), isFalse);
      expect(
        TimeOfDay.fromDateTime(dueAt.at).format(context),
        notify.format(context),
      );
      _expectLine(tester, _line(tester, mem, dueAt), dueAt.at);
    });

    testWidgets(
        'shows the interval due time from the latest act while acts are loading',
        (tester) async {
      final now = DateTime.now();
      final end = _endWhoseIntervalStaysToday(now);
      final endAt = DateAndTime.from(end, timeOfDay: end);
      final next = endAt.add(const Duration(hours: _intervalHours));
      final notify = const TimeOfDay(hour: _notifyHour, minute: 0);
      final mem = _mem(
        notifications: [
          _repeatAt(notify),
          _everyNDays(),
        ],
        target: _dailyCountWithInterval(),
        rates: [
          Rate.ofTarget(_dailyCountWithInterval())!,
          Rate(
            type: TargetType.equalTo,
            periodUnitCount: _intervalHours,
            unit: TargetUnit.count,
            amount: 1,
            periodUnit: PeriodUnit.hour,
          ),
        ],
        latestAct: Act.by(
          _memId,
          startWhen: endAt.subtract(const Duration(minutes: _actMinutes)),
          endWhen: endAt,
        ),
      );
      await _pump(
        tester,
        mem,
        pendingActs: Completer<List<Act>>().future,
        settle: false,
      );

      final dueAt = _dueAt(mem)!;
      final context = tester.element(find.byType(MemNotificationText));
      final notifyTime = notify.format(context);
      final intervalTime = TimeOfDay.fromDateTime(next).format(context);

      expect(TimeOfDay.fromDateTime(dueAt.at).format(context), intervalTime);
      expect(intervalTime, isNot(notifyTime));
      _expectLine(tester, _line(tester, mem, dueAt), dueAt.at);
      expect(find.text(notifyTime), findsNothing);
    });

    testWidgets('shows no notifications in grey when nothing is due',
        (tester) async {
      await _pump(tester, _mem());

      final context = tester.element(find.byType(MemNotificationText));
      final label = buildL10n(context).noNotifications;
      final text = tester.widget<Text>(find.text(label));

      expect(text.style?.color, secondaryGreyColor);
    });

    testWidgets('shows no notifications when only an after-act time is set',
        (tester) async {
      await _pump(
        tester,
        _mem(
          reminders: [
            Reminder.of(
              kind: ReminderKind.afterActStarted,
              elapsed: const Duration(seconds: _oneHourAfterStart),
            )!,
          ],
        ),
      );

      final context = tester.element(find.byType(MemNotificationText));
      expect(
        find.text(buildL10n(context).noNotifications),
        findsOneWidget,
      );
    });
  });
}
