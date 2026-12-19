import '../../../entity_factories.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/time_of_day.dart';

class FakeStartOfDayPreference extends Preference<TimeOfDay> {
  FakeStartOfDayPreference([
    this.startOfDay = const TimeOfDay(hour: 9, minute: 0),
  ]);

  final TimeOfDay startOfDay;

  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) => startOfDay;
}

class FakeMemEntities extends MemEntities {
  FakeMemEntities([this._initialState = const []]);

  final Iterable<MemEntity> _initialState;

  @override
  Iterable<MemEntity> build() => _initialState;
}

SavedMemNotificationEntityV1 savedRepeatAtHourNotification({
  required int id,
  required int memId,
  required int hour,
  DateTime? fixedDate,
}) {
  final date = fixedDate ?? DateTime(2024, 10, 1);
  return savedMemNotification(
    id: id,
    memId: memId,
    type: MemNotificationType.repeat,
    timeOfDaySeconds: hour * 60 * 60,
    message: 'repeat at $hour:00',
    createdAt: date,
    updatedAt: date,
  );
}

MemNotificationEntity repeatAtHourNotificationEntity({
  required int id,
  required int memId,
  required int hour,
  DateTime? fixedDate,
}) =>
    savedRepeatAtHourNotification(
      id: id,
      memId: memId,
      hour: hour,
      fixedDate: fixedDate,
    ).toEntity();

MemNotification repeatAtHourMemNotification(int memId, int hour) =>
    MemNotification.by(
      memId,
      MemNotificationType.repeat,
      hour * 60 * 60,
      'repeat at $hour:00',
    );

MemEntity withSavedNotifications(
  MemEntity mem,
  Iterable<SavedMemNotificationEntityV1> notifications,
) {
  final own = [
    for (final notification in notifications)
      if (notification.value.memId == mem.id) notification.toEntity(),
  ];
  if (own.isEmpty) return mem;
  final next = mem.updatedWith(repeatedNotifications: () => own);
  if (next.routine != null) return next;
  TimeOfDay? clock;
  final weekdays = <int>{};
  for (final notification in own) {
    final domain = notification.toDomain();
    if (!domain.isEnabled()) continue;
    if (domain.isRepeated() && domain.time != null) {
      clock = TimeOfDayExt.fromSeconds(domain.time!);
    }
    if (domain.isRepeatByDayOfWeek() && domain.time != null) {
      weekdays.add(domain.time!);
    }
  }
  final routine = Routine.of(timeOfDay: clock, weekdays: weekdays);
  if (routine == null) return next;
  return next.updatedWith(routine: () => routine);
}

SavedMemNotificationEntityV1 savedAfterActStartedNotification({
  required int id,
  required int memId,
  DateTime? fixedDate,
}) {
  final date = fixedDate ?? DateTime(2024, 10, 1);
  return savedMemNotification(
    id: id,
    memId: memId,
    type: MemNotificationType.afterActStarted,
    message: 'after act started',
    createdAt: date,
    updatedAt: date,
  );
}

ProviderContainer loadMemListTestContainer({
  TimeOfDay startOfDay = const TimeOfDay(hour: 9, minute: 0),
}) {
  return ProviderContainer(
    overrides: [
      memEntitiesProvider.overrideWith(() => FakeMemEntities()),
      preferenceProvider(startOfDayKey)
          .overrideWith(() => FakeStartOfDayPreference(startOfDay)),
      loadMemListProvider.overrideWith((ref) => Future<void>.value()),
    ],
  );
}

ProviderContainer memListTestContainer(
  Iterable<MemEntity> mems, {
  Iterable<SavedMemNotificationEntityV1> notifications = const [],
  TimeOfDay startOfDay = const TimeOfDay(hour: 9, minute: 0),
}) {
  return ProviderContainer(
    overrides: [
      preferenceProvider(startOfDayKey)
          .overrideWith(() => FakeStartOfDayPreference(startOfDay)),
      memEntitiesProvider.overrideWith(
        () => FakeMemEntities([
          for (final mem in mems) withSavedNotifications(mem, notifications),
        ]),
      ),
      loadMemListProvider.overrideWith((ref) => Future<void>.value()),
    ],
  );
}

List<int> sortedMemIds(ProviderContainer container) =>
    container.read(memListProvider).map((mem) => mem.id).toList();
