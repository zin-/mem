import 'package:material_ui/material_ui.dart';
import '../../entity_factories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/mem_notifications/mem_repeated_notification_view.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/routines/routine_edits.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/time_of_day_view.dart';
import 'package:mem/framework/view/value_state_notifier.dart';

class _FakePreference extends Preference<TimeOfDay> {
  _FakePreference();

  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) =>
      const TimeOfDay(hour: _defaultHour, minute: _defaultMinute);
}

// 時と分。未設定のとき出す一日の始まり。9:30 とは違う
const _defaultHour = 9;
const _defaultMinute = 0;

// 時と分。9:30 は時も分も 0 ではない
const _morningHour = 9;
const _morningMinute = 30;
const _morning = TimeOfDay(hour: _morningHour, minute: _morningMinute);

// 時と分。10:30 は表示していた 9:30 と違う
const _changedHour = 10;
const _changedMinute = 30;
const _changed = TimeOfDay(hour: _changedHour, minute: _changedMinute);

Widget _buildTestApp(Widget child, {List<Override>? overrides}) {
  return ProviderScope(
    overrides: overrides ?? [],
    child: MaterialApp(
      home: Scaffold(
        body: child,
      ),
    ),
  );
}

MemEntity _mem(int id, {Routine? routine}) =>
    savedMem(id: id, name: 'm').updatedWith(routine: () => routine);

void main() {
  group('MemRepeatedNotificationView', () {
    testWidgets('displays TimeOfDayTextFormField with time when time is set',
        (tester) async {
      const memId = 1;

      await tester.pumpWidget(
        _buildTestApp(
          const MemRepeatedNotificationView(memId),
          overrides: [
            memByMemIdProvider(memId).overrideWith(
              (ref) => ValueStateNotifier<MemEntity?>(
                _mem(memId, routine: Routine.of(timeOfDay: _morning)),
              ),
            ),
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
          ],
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(keyMemRepeatedNotification), findsOneWidget);
      expect(
        tester
            .widget<TimeOfDayTextFormField>(find.byType(TimeOfDayTextFormField))
            .timeOfDay,
        _morning,
      );
      expect(find.byIcon(Icons.clear), findsOneWidget);
    });

    testWidgets(
        'displays TimeOfDayTextFormField with defaultTime when time is null',
        (tester) async {
      const memId = 1;

      await tester.pumpWidget(
        _buildTestApp(
          const MemRepeatedNotificationView(memId),
          overrides: [
            memByMemIdProvider(memId).overrideWith(
              (ref) => ValueStateNotifier<MemEntity?>(_mem(memId)),
            ),
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
          ],
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(keyMemRepeatedNotification), findsOneWidget);
      expect(
        tester
            .widget<TimeOfDayTextFormField>(find.byType(TimeOfDayTextFormField))
            .timeOfDay,
        const TimeOfDay(hour: _defaultHour, minute: _defaultMinute),
      );
      expect(find.byIcon(Icons.clear), findsNothing);
    });

    testWidgets('calls onTimeChanged when time is changed', (tester) async {
      const memId = 1;

      await tester.pumpWidget(
        _buildTestApp(
          const MemRepeatedNotificationView(memId),
          overrides: [
            memByMemIdProvider(memId).overrideWith(
              (ref) => ValueStateNotifier<MemEntity?>(
                _mem(memId, routine: Routine.of(timeOfDay: _morning)),
              ),
            ),
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
          ],
        ),
      );

      await tester.pumpAndSettle();

      tester
          .widget<TimeOfDayTextFormField>(find.byType(TimeOfDayTextFormField))
          .onChanged(_changed);
      await tester.pump();

      final edits = ProviderScope.containerOf(
        tester.element(find.byType(MemRepeatedNotificationView)),
      ).read(routineEditsProvider);
      expect(edits[memId]?.timeOfDay, _changed);
    });

    testWidgets('calls onTimeChanged with null when clear button is pressed',
        (tester) async {
      const memId = 1;

      await tester.pumpWidget(
        _buildTestApp(
          const MemRepeatedNotificationView(memId),
          overrides: [
            memByMemIdProvider(memId).overrideWith(
              (ref) => ValueStateNotifier<MemEntity?>(
                _mem(memId, routine: Routine.of(timeOfDay: _morning)),
              ),
            ),
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
          ],
        ),
      );

      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.clear));
      await tester.pump();

      final edits = ProviderScope.containerOf(
        tester.element(find.byType(MemRepeatedNotificationView)),
      ).read(routineEditsProvider);
      expect(edits.containsKey(memId), isTrue);
      expect(edits[memId], isNull);
    });

    testWidgets(
        'calls onTimeChanged with null when TimeOfDayTextFormField returns null',
        (tester) async {
      const memId = 1;

      await tester.pumpWidget(
        _buildTestApp(
          const MemRepeatedNotificationView(memId),
          overrides: [
            memByMemIdProvider(memId).overrideWith(
              (ref) => ValueStateNotifier<MemEntity?>(
                _mem(memId, routine: Routine.of(timeOfDay: _morning)),
              ),
            ),
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
          ],
        ),
      );

      await tester.pumpAndSettle();

      tester
          .widget<TimeOfDayTextFormField>(find.byType(TimeOfDayTextFormField))
          .onChanged(null);
      await tester.pump();

      final edits = ProviderScope.containerOf(
        tester.element(find.byType(MemRepeatedNotificationView)),
      ).read(routineEditsProvider);
      expect(edits.containsKey(memId), isTrue);
      expect(edits[memId], isNull);
    });

    testWidgets('handles memId null', (tester) async {
      await tester.pumpWidget(
        _buildTestApp(
          const MemRepeatedNotificationView(null),
          overrides: [
            memByMemIdProvider(null).overrideWith(
              (ref) => ValueStateNotifier<MemEntity?>(null),
            ),
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
          ],
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(keyMemRepeatedNotification), findsOneWidget);
      expect(find.byType(TimeOfDayTextFormField), findsOneWidget);
    });
  });
}
