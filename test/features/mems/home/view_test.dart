import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/home/habitual_mems.dart';
import 'package:mem/features/mems/list/item/view.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/framework/date_and_time/weekday.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/home_screen.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/values/colors.dart';
import 'package:mem/values/dimens.dart';

import '../../../entity_factories.dart';

// 表示時は一覧の watch と ReloadWhenShown で 2 回載る。3 回目が引き下げ
const _reloadLoadCount = 3;
const _reloadedNameSuffix = ' reloaded';

class _FakeMemEntities extends MemEntities {
  final Iterable<MemEntity> _state;
  final void Function()? _onLoad;
  final bool _renameOnReload;
  var _loadCount = 0;

  _FakeMemEntities(
    this._state, {
    void Function()? onLoad,
    bool renameOnReload = false,
  })  : _onLoad = onLoad,
        _renameOnReload = renameOnReload;

  @override
  Iterable<MemEntity> build() => _state;

  @override
  Future<void> loadMemList({bool? archived, bool? done}) async {
    _onLoad?.call();
    if (!_renameOnReload) return;

    _loadCount += 1;
    if (_loadCount < _reloadLoadCount) return;

    // loadMemListProvider の build 中に state を更新すると Riverpod が拒否する
    await Future<void>.value();
    state = [
      for (final mem in state)
        mem.updatedWith(
          update: (current) => Mem(
            current.id,
            '${current.name}$_reloadedNameSuffix',
            current.doneAt,
            current.period,
            latestAct: current.latestAct,
            scheduleAnchorAct: current.scheduleAnchorAct,
          ),
        ),
    ];
  }
}

class _FakePreference extends Preference<TimeOfDay> {
  _FakePreference();

  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) =>
      const TimeOfDay(hour: 9, minute: 0);
}

Future<void> _pumpHome(WidgetTester tester, List<MemEntity> mems) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        preferenceProvider(startOfDayKey).overrideWith(
          () => _FakePreference(),
        ),
        memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
        habitualMemsProvider.overrideWith((ref) async => <HabitualMem>[]),
      ],
      child: MaterialApp(
        home: HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

bool _insideIconButton(Element element) {
  var inside = false;
  element.visitAncestorElements((ancestor) {
    if (ancestor.widget is IconButton) {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}

List<Object> _cardMarkers(Finder card) {
  final result = <Object>[];
  void visit(Element element) {
    final widget = element.widget;
    if (widget is Icon && !_insideIconButton(element)) {
      final icon = widget.icon;
      if (icon == Icons.play_arrow || icon == Icons.pause) {
        result.add(icon as IconData);
      }
    } else if (widget is Text && widget.data?.startsWith('Mem ') == true) {
      result.add(widget.data!);
    }
    element.visitChildren(visit);
  }

  for (final element in card.evaluate()) {
    visit(element);
  }
  return result;
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  final createdAt = DateTime(2024, 6, 1);
  // 一日の開始。開始だけがある期間の期限は、この日付に依存しない
  final dueAtStartOfToday = DateTime(2024, 6, 1, 9);
  MemEntity withHeldDueAt(MemEntity mem) => mem.withDueAt(dueAtStartOfToday);

  MemEntity at(int id, DateTime when) => withHeldDueAt(
        savedMem(
          id: id,
          name: 'Mem $id',
          createdAt: createdAt,
          updatedAt: createdAt,
          notifyOn: when,
          notifyAt: when,
        ),
      );

  MemEntity acting(
    int id,
    Act latestAct, {
    DateTime? notifyOn,
  }) =>
      withHeldDueAt(
        savedMem(
          id: id,
          name: 'Mem $id',
          createdAt: createdAt,
          updatedAt: createdAt,
          latestAct: latestAct,
          notifyOn: notifyOn,
          notifyAt: notifyOn,
        ),
      );

  HabitualMem habitualMem(
    MemEntity mem, {
    Duration sameWeekdayTime = const Duration(minutes: 1),
    int sameWeekdayCount = 1,
    Duration totalTime = const Duration(minutes: 1),
    int totalCount = 1,
  }) =>
      HabitualMem.of(
        mem,
        HabitualRank.of(
          sameWeekdayTime: sameWeekdayTime,
          sameWeekdayCount: sameWeekdayCount,
          totalTime: totalTime,
          totalCount: totalCount,
        ),
      );

  testWidgets(
    'Home is selected first and shows at most three upcoming mems',
    (tester) async {
      final mems = [
        at(1, DateTime(2099, 1, 3, 10)),
        at(2, DateTime(2099, 1, 1, 10)),
        at(3, DateTime(2099, 1, 4, 10)),
        at(4, DateTime(2099, 1, 2, 10)),
      ];
      var loadCount = 0;
      final memEntities = _FakeMemEntities(
        mems,
        onLoad: () => loadCount += 1,
      );
      final l10n = buildL10n();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
            memEntitiesProvider.overrideWith(() => memEntities),
            habitualMemsProvider.overrideWith((ref) async => <HabitualMem>[]),
          ],
          child: MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(loadCount, greaterThan(0));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(find.byIcon(Icons.home), findsOneWidget);
      expect(find.text(l10n.homeDestinationLabel), findsOneWidget);
      expect(find.text(l10n.memListDestinationLabel), findsOneWidget);
      expect(find.text(l10n.actListDestinationLabel), findsOneWidget);
      expect(find.byIcon(Icons.add), findsNothing);
      expect(
        tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .whereType<String>()
            .where((data) => data.startsWith('Mem '))
            .toList(),
        ['Mem 2', 'Mem 4', 'Mem 1'],
      );
      expect(find.byType(Card), findsOneWidget);
      for (final name in ['Mem 2', 'Mem 4', 'Mem 1']) {
        expect(
          find.descendant(of: find.byType(Card), matching: find.text(name)),
          findsOneWidget,
        );
      }

      await tester.tap(find.text(l10n.memListDestinationLabel));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(find.text('Mem 3'), findsOneWidget);
    },
  );

  testWidgets(
    'shows overdue mems above at most three upcoming mems',
    (tester) async {
      final mems = [
        at(1, DateTime(2099, 1, 3, 10)),
        at(2, DateTime(2099, 1, 1, 10)),
        at(3, DateTime(2099, 1, 4, 10)),
        at(4, DateTime(2099, 1, 2, 10)),
        at(20, DateTime(2020, 1, 1, 10)),
        at(21, DateTime(2020, 1, 2, 10)),
        at(22, DateTime(2020, 1, 3, 10)),
        at(23, DateTime(2020, 1, 4, 10)),
      ];
      final memEntities = _FakeMemEntities(mems);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
            memEntitiesProvider.overrideWith(() => memEntities),
            habitualMemsProvider.overrideWith((ref) async => <HabitualMem>[]),
          ],
          child: MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .whereType<String>()
            .where((data) => data.startsWith('Mem '))
            .toList(),
        [
          'Mem 20',
          'Mem 21',
          'Mem 22',
          'Mem 23',
          'Mem 2',
          'Mem 4',
          'Mem 1',
        ],
      );

      expect(find.byType(Card), findsNWidgets(2));

      Card cardOf(String name) => tester.widget<Card>(
            find.ancestor(
              of: find.text(name),
              matching: find.byType(Card),
            ),
          );

      final overdueCard = cardOf('Mem 20');
      expect(
        overdueCard.color,
        warningSurfaceOn(
          Theme.of(tester.element(find.byWidget(overdueCard)))
              .colorScheme
              .surface,
        ),
      );
      final upcomingCard = cardOf('Mem 2');
      expect(upcomingCard, isNot(same(overdueCard)));
      expect(upcomingCard.color, isNull);

      EdgeInsets resolved(EdgeInsetsGeometry insets) =>
          insets.resolve(TextDirection.ltr);

      final listPadding = resolved(
        tester
                .widget<ListView>(
                  find.ancestor(
                    of: find.byWidget(overdueCard),
                    matching: find.byType(ListView),
                  ),
                )
                .padding ??
            EdgeInsets.zero,
      );
      final overdueMargin = resolved(overdueCard.margin!);
      final upcomingMargin = resolved(upcomingCard.margin!);

      void expectPageEdgeMargin(EdgeInsets margin) {
        expect(margin.left, 16);
        expect(margin.right, 16);
      }

      expect(overdueMargin.bottom + upcomingMargin.top, 8);
      expectPageEdgeMargin(overdueMargin);
      expectPageEdgeMargin(upcomingMargin);
      expect(listPadding.top + overdueMargin.top, 16);
      expect(listPadding.bottom + upcomingMargin.bottom, 16);

      ListTile tileOf(String name) => tester.widget<ListTile>(
            find.ancestor(
              of: find.text(name),
              matching: find.byType(ListTile),
            ),
          );

      for (final name in ['Mem 20', 'Mem 21', 'Mem 22', 'Mem 23']) {
        expect(cardOf(name), same(overdueCard));
        expect(tileOf(name).tileColor, isNull);
      }
      for (final name in ['Mem 2', 'Mem 4', 'Mem 1']) {
        expect(cardOf(name), same(upcomingCard));
        expect(tileOf(name).tileColor, isNull);
      }
    },
  );

  testWidgets(
    'shows every active mem then every paused mem in one card above overdue',
    (tester) async {
      // 件。Upcoming は先の 3 件だけ出す。それより多いと、このカードは件数で切らない
      const shownInProgressCount = 4;
      final pastNotify = DateTime(2020, 1, 1, 10);
      final active = [
        acting(3, ActiveAct(3, DateAndTime(2024, 10, 12, 13))),
        acting(
          1,
          ActiveAct(1, DateAndTime(2024, 10, 12, 15)),
          notifyOn: pastNotify,
        ),
        acting(4, ActiveAct(4, DateAndTime(2024, 10, 12, 12))),
        acting(2, ActiveAct(2, DateAndTime(2024, 10, 12, 14))),
      ];
      final paused = [
        acting(7, PausedAct(7, DateTime(2024, 10, 12, 9))),
        acting(5, PausedAct(5, DateTime(2024, 10, 12, 11))),
        acting(8, PausedAct(8, DateTime(2024, 10, 12, 8))),
        acting(6, PausedAct(6, DateTime(2024, 10, 12, 10))),
      ];
      expect(active.length, shownInProgressCount);
      expect(paused.length, shownInProgressCount);
      final overdue = at(20, DateTime(2020, 1, 2, 10));
      final upcoming = at(30, DateTime(2099, 1, 1, 10));
      final mems = [...active, ...paused, overdue, upcoming];
      // px。既定の高さ 600 だと進行中の 8 件で画面が埋まり、後ろのカードが作られない
      const homeSurfaceWidth = 800.0;
      const homeSurfaceHeight = 1600.0;
      tester.view.physicalSize = const Size(
        homeSurfaceWidth,
        homeSurfaceHeight,
      );
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await _pumpHome(tester, mems);

      final cards = find.byType(Card);
      expect(cards, findsNWidgets(3));
      expect(
        _cardMarkers(cards.at(0)),
        [
          'Mem 1',
          'Mem 2',
          'Mem 3',
          'Mem 4',
          'Mem 5',
          'Mem 6',
          'Mem 7',
          'Mem 8',
        ],
      );

      final inProgressCard = tester.widget<Card>(cards.at(0));
      expect(inProgressCard.margin, cardMargin);
      expect(inProgressCard.color, isNull);

      final overdueCard = tester.widget<Card>(cards.at(1));
      expect(
        overdueCard.color,
        warningSurfaceOn(
          Theme.of(tester.element(cards.at(1))).colorScheme.surface,
        ),
      );
      expect(_cardMarkers(cards.at(1)), ['Mem 20']);
      expect(_cardMarkers(cards.at(2)), ['Mem 30']);
      expect(find.text('Mem 1'), findsOneWidget);
    },
  );

  testWidgets(
    'hides the paused side when there is no paused mem',
    (tester) async {
      await _pumpHome(tester, [
        acting(1, ActiveAct(1, DateAndTime(2024, 10, 12, 8))),
      ]);

      final card = find.byType(Card);
      expect(card, findsOneWidget);
      expect(_cardMarkers(card), ['Mem 1']);
    },
  );

  testWidgets(
    'hides a done paused mem that has a period',
    (tester) async {
      // 期間があると MemPeriodTexts が一覧を引く。完了は既定フィルタで一覧に無い
      final notifyOn = DateTime(2024, 10, 12, 9);
      await _pumpHome(tester, [
        withHeldDueAt(
          savedMem(
            id: 2,
            name: 'Mem 2',
            createdAt: createdAt,
            updatedAt: createdAt,
            doneAt: DateTime(2024, 6, 3),
            latestAct: PausedAct(2, notifyOn),
            notifyOn: notifyOn,
            notifyAt: notifyOn,
          ),
        ),
      ]);

      expect(find.text('Mem 2'), findsNothing);
      expect(find.byType(ErrorWidget), findsNothing);
    },
  );

  testWidgets(
    'shows a paused mem in the in-progress card when there is no active mem',
    (tester) async {
      await _pumpHome(tester, [
        acting(2, PausedAct(2, DateTime(2024, 10, 12, 9))),
      ]);

      final card = find.byType(Card);
      expect(card, findsOneWidget);
      expect(_cardMarkers(card), ['Mem 2']);
    },
  );

  testWidgets(
    'shows no in-progress card when there is no active or paused mem',
    (tester) async {
      await _pumpHome(tester, [
        at(2, DateTime(2099, 1, 1, 10)),
      ]);

      final cards = find.byType(Card);
      expect(cards, findsOneWidget);
      expect(_cardMarkers(cards), ['Mem 2']);
    },
  );

  testWidgets(
    'habitual takes mems before the next day and titles the remaining day with its date and weekday',
    (tester) async {
      final startOfToday = DateTimeExt.startOfToday(
        const TimeOfDay(hour: 9, minute: 0),
      );
      final tomorrow = DateAndTime.from(startOfToday).shiftCalendarDays(1);
      // 明日の Mem 2 は習慣が取る。翌日カードの見出しは、残った最初の Mem 4 の日
      final dayAfterTomorrow = tomorrow.shiftCalendarDays(1);
      DateTime onLaterDay(int daysAfterTomorrow) {
        final day = tomorrow.shiftCalendarDays(daysAfterTomorrow);
        // 時。一日の開始 9 時より後なので、この暦日が section になる
        const afterStartHour = 10;
        return DateTime(day.year, day.month, day.day, afterStartHour);
      }

      final overdueEarly = at(20, DateTime(2020, 1, 1, 10));
      final overdueLate = at(21, DateTime(2020, 1, 2, 10));
      final upcomingFirst = at(2, onLaterDay(0));
      final upcomingSecond = at(4, onLaterDay(1));
      final upcomingThird = at(1, onLaterDay(2));
      final upcomingFourth = at(3, onLaterDay(3));
      // 日。明日から数えて、習慣に入る Mem 3（3日後）の次の日。翌日の空いた枠に入る
      const dayAfterShownHabitual = 4;
      // 他の Mem の id と重ならない
      const beyondHabitualMemId = 5;
      final beyondHabitual = at(
        beyondHabitualMemId,
        onLaterDay(dayAfterShownHabitual),
      );
      final onlyHabitual = savedMem(
        id: 30,
        name: 'Mem 30',
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final mems = [
        upcomingThird,
        upcomingFirst,
        upcomingFourth,
        upcomingSecond,
        beyondHabitual,
        overdueEarly,
        overdueLate,
        onlyHabitual,
      ];
      // px。既定の高さ 600 だと後ろのカードが画面外で作られない
      const homeSurfaceWidth = 800.0;
      const homeSurfaceHeight = 1600.0;
      tester.view.physicalSize = const Size(
        homeSurfaceWidth,
        homeSurfaceHeight,
      );
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
            memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
            habitualMemsProvider.overrideWith(
              (ref) async => [
                habitualMem(overdueEarly),
                habitualMem(upcomingFirst),
                habitualMem(onlyHabitual),
                habitualMem(upcomingFourth),
              ],
            ),
          ],
          child: MaterialApp(
            locale: const Locale('ja'),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final localizations = MaterialLocalizations.of(
        tester.element(find.byType(NavigationBar)),
      );
      final dayTitle = localizations.formatMediumDate(
        DateTime(
          dayAfterTomorrow.year,
          dayAfterTomorrow.month,
          dayAfterTomorrow.day,
        ),
      );
      expect(
        dayTitle,
        contains(
          weekdayLabel(
            localizations,
            const Locale('ja'),
            dayAfterTomorrow.weekday,
          ),
        ),
      );
      expect(find.text('完了しましたか'), findsNothing);
      expect(find.text('Are you done?'), findsNothing);
      expect(
        tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .whereType<String>()
            .where((data) => data.startsWith('Mem ') || data == dayTitle)
            .toList(),
        [
          'Mem 20',
          'Mem 21',
          'Mem 2',
          'Mem 30',
          'Mem 3',
          dayTitle,
          'Mem 4',
          'Mem 1',
          'Mem 5',
        ],
      );
      expect(find.byType(Card), findsNWidgets(3));
      expect(find.byIcon(Icons.schedule), findsOneWidget);

      final title = find.text(dayTitle);
      final titleText = tester.widget<Text>(title);
      final theme = Theme.of(tester.element(title));
      expect(titleText.style, theme.textTheme.titleMedium);
      expect(
        tester.element(title).findAncestorWidgetOfExactType<Padding>()?.padding,
        defaultPadding,
      );

      final habitualCard = find.ancestor(
        of: find.byIcon(Icons.schedule),
        matching: find.byType(Card),
      );
      final questionCard = find.ancestor(
        of: title,
        matching: find.byType(Card),
      );
      expect(tester.widget<Card>(questionCard).color, isNull);
      expect(
        find.descendant(of: questionCard, matching: find.text('Mem 4')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: questionCard, matching: find.text('Mem 1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: questionCard, matching: find.text('Mem 5')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: questionCard, matching: find.text('Mem 2')),
        findsNothing,
      );
      expect(
        find.descendant(of: questionCard, matching: find.text('Mem 3')),
        findsNothing,
      );
      expect(
        find.descendant(of: habitualCard, matching: find.text('Mem 2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: habitualCard, matching: find.text('Mem 30')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: habitualCard, matching: find.text('Mem 3')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: habitualCard, matching: find.text(dayTitle)),
        findsNothing,
      );
      expect(
        find.descendant(of: habitualCard, matching: find.text('Mem 20')),
        findsNothing,
      );
      expect(
        find.descendant(of: habitualCard, matching: find.text('Mem 5')),
        findsNothing,
      );
      expect(find.text('Mem 20'), findsOneWidget);
      expect(find.text('Mem 2'), findsOneWidget);
      expect(find.text('Mem 5'), findsOneWidget);
    },
  );

  testWidgets(
    'shows only the next three habitual mems after excluding the overdue one',
    (tester) async {
      final overdue = at(20, DateTime(2020, 1, 1, 10));
      MemEntity habitualOnly(int id) => savedMem(
            id: id,
            name: 'Mem $id',
            createdAt: createdAt,
            updatedAt: createdAt,
          );
      final second = habitualOnly(31);
      final third = habitualOnly(32);
      final fourth = habitualOnly(33);
      final fifth = habitualOnly(34);
      final mems = [overdue, second, third, fourth, fifth];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
            memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
            habitualMemsProvider.overrideWith(
              (ref) async => [
                habitualMem(overdue),
                habitualMem(second),
                habitualMem(third),
                habitualMem(fourth),
                habitualMem(fifth),
              ],
            ),
          ],
          child: MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .whereType<String>()
            .where((data) => data.startsWith('Mem '))
            .toList(),
        ['Mem 20', 'Mem 31', 'Mem 32', 'Mem 33'],
      );

      final habitualCard = find.ancestor(
        of: find.byIcon(Icons.schedule),
        matching: find.byType(Card),
      );
      for (final name in ['Mem 31', 'Mem 32', 'Mem 33']) {
        expect(
          find.descendant(of: habitualCard, matching: find.text(name)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(of: habitualCard, matching: find.text('Mem 20')),
        findsNothing,
      );
      expect(
        find.descendant(of: habitualCard, matching: find.text('Mem 34')),
        findsNothing,
      );
      expect(find.text('Mem 34'), findsNothing);
      expect(find.text('Mem 20'), findsOneWidget);
      expect(find.text('完了しましたか'), findsNothing);
      expect(find.text('Are you done?'), findsNothing);
    },
  );

  testWidgets(
    'shows only the next two habitual mems after excluding the overdue one when the count setting is 2',
    (tester) async {
      final overdue = at(20, DateTime(2020, 1, 1, 10));
      MemEntity habitualOnly(int id) => savedMem(
            id: id,
            name: 'Mem $id',
            createdAt: createdAt,
            updatedAt: createdAt,
          );
      final second = habitualOnly(31);
      final third = habitualOnly(32);
      final fourth = habitualOnly(33);
      final fifth = habitualOnly(34);
      final mems = [overdue, second, third, fourth, fifth];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
            preferenceProvider(habitualMemsCountKey).overrideWithValue(2),
            memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
            habitualMemsProvider.overrideWith(
              (ref) async => [
                habitualMem(overdue),
                habitualMem(second),
                habitualMem(third),
                habitualMem(fourth),
                habitualMem(fifth),
              ],
            ),
          ],
          child: MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .whereType<String>()
            .where((data) => data.startsWith('Mem '))
            .toList(),
        ['Mem 20', 'Mem 31', 'Mem 32'],
      );

      final habitualCard = find.ancestor(
        of: find.byIcon(Icons.schedule),
        matching: find.byType(Card),
      );
      for (final name in ['Mem 31', 'Mem 32']) {
        expect(
          find.descendant(of: habitualCard, matching: find.text(name)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(of: habitualCard, matching: find.text('Mem 20')),
        findsNothing,
      );
      expect(
        find.descendant(of: habitualCard, matching: find.text('Mem 33')),
        findsNothing,
      );
      expect(
        find.descendant(of: habitualCard, matching: find.text('Mem 34')),
        findsNothing,
      );
      expect(find.text('Mem 33'), findsNothing);
      expect(find.text('Mem 34'), findsNothing);
      expect(find.text('Mem 20'), findsOneWidget);
    },
  );

  testWidgets(
    'shows same-weekday time, count / total time, total count on the habitual card only',
    (tester) async {
      final overdue = at(20, DateTime(2020, 1, 1, 10));
      final upcoming = at(2, DateTime(2099, 1, 1, 10));
      final habitual = savedMem(
        id: 30,
        name: 'Mem 30',
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final mems = [upcoming, overdue, habitual];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
            memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
            habitualMemsProvider.overrideWith(
              (ref) async => [
                habitualMem(
                  overdue,
                  sameWeekdayTime: const Duration(hours: 5),
                  sameWeekdayCount: 6,
                  totalTime: const Duration(hours: 7),
                  totalCount: 8,
                ),
                habitualMem(
                  upcoming,
                  sameWeekdayTime: const Duration(hours: 8),
                  sameWeekdayCount: 9,
                  totalTime: const Duration(hours: 9),
                  totalCount: 10,
                ),
                habitualMem(
                  habitual,
                  sameWeekdayTime: const Duration(hours: 1),
                  sameWeekdayCount: 2,
                  totalTime: const Duration(hours: 3),
                  totalCount: 4,
                ),
              ],
            ),
          ],
          child: MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      List<String> textsIn(Finder card) => tester
          .widgetList<Text>(
            find.descendant(of: card, matching: find.byType(Text)),
          )
          .map((text) => text.data)
          .whereType<String>()
          .toList();

      final habitualCard = find.ancestor(
        of: find.byIcon(Icons.schedule),
        matching: find.byType(Card),
      );
      expect(
        textsIn(habitualCard),
        containsAllInOrder([
          'Mem 2',
          '08 h 00 m, 9',
          ' / ',
          '09 h 00 m, 10',
          'Mem 30',
          '01 h 00 m, 2',
          ' / ',
          '03 h 00 m, 4',
        ]),
      );

      final overdueTexts = textsIn(
        find.ancestor(
          of: find.text('Mem 20'),
          matching: find.byType(Card),
        ),
      );
      expect(overdueTexts, isNot(contains('01 h 00 m, 2')));
      expect(overdueTexts, isNot(contains('03 h 00 m, 4')));
      expect(overdueTexts, isNot(contains('08 h 00 m, 9')));
      expect(overdueTexts, isNot(contains('09 h 00 m, 10')));
      expect(overdueTexts, isNot(contains(' / ')));
      expect(find.text('05 h 00 m, 6'), findsNothing);
      expect(find.text('07 h 00 m, 8'), findsNothing);
      expect(find.text('08 h 00 m, 9'), findsOneWidget);
      expect(find.text('09 h 00 m, 10'), findsOneWidget);
    },
  );

  testWidgets(
    'pull to refresh reloads mem names, period counts, and habitual mems',
    (tester) async {
      // px。中身が短くても overscroll して RefreshIndicator が走る
      const reloadFlingDistance = 300.0;
      // px/秒。引き下げとして扱われる速度
      const reloadFlingSpeed = 1000.0;
      // RefreshIndicator が閉じるまで。pumpAndSettle はインジケータが残ると終わらない
      const refreshIndicatorSettle = Duration(seconds: 1);
      // 1日5回。未達なので表示回数は期間回数のまま `n / 5` になる
      const dayTargetCount = 5;
      const periodCountBeforeReload = 1;
      const periodCountAfterReload = 4;
      const countedMemId = 2;
      const oftenMemId = 30;
      const laterMemId = 31;
      const beforeName = 'Before';
      const oftenName = 'Often';
      const laterName = 'Later';

      final counted = withHeldDueAt(
        savedMem(
          id: countedMemId,
          name: beforeName,
          createdAt: createdAt,
          updatedAt: createdAt,
          notifyOn: DateTime(2099, 1, 1, 10),
          notifyAt: DateTime(2099, 1, 1, 10),
          target: Target(
            memId: countedMemId,
            targetType: TargetType.equalTo,
            targetUnit: TargetUnit.count,
            value: dayTargetCount,
            period: Period.aDay,
          ),
        ),
      );
      final often = savedMem(
        id: oftenMemId,
        name: oftenName,
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final later = savedMem(
        id: laterMemId,
        name: laterName,
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final mems = [counted, often, later];
      var periodCountBuilds = 0;
      var habitualBuilds = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferenceProvider(startOfDayKey).overrideWith(
              () => _FakePreference(),
            ),
            memEntitiesProvider.overrideWith(
              () => _FakeMemEntities(mems, renameOnReload: true),
            ),
            listPeriodCountByMemIdProvider.overrideWith((ref) async {
              periodCountBuilds += 1;
              final count = periodCountBuilds == 1
                  ? periodCountBeforeReload
                  : periodCountAfterReload;
              return {countedMemId: count};
            }),
            habitualMemsProvider.overrideWith((ref) async {
              habitualBuilds += 1;
              final mem = habitualBuilds == 1 ? often : later;
              return [habitualMem(mem)];
            }),
          ],
          child: MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(beforeName), findsOneWidget);
      expect(find.text('$periodCountBeforeReload'), findsOneWidget);
      expect(find.text(oftenName), findsOneWidget);
      expect(find.text(laterName), findsNothing);

      await tester.fling(
        find.byType(ListView),
        const Offset(0, reloadFlingDistance),
        reloadFlingSpeed,
      );
      await tester.pump();
      await tester.pump(refreshIndicatorSettle);
      await tester.pump(refreshIndicatorSettle);

      expect(find.text('$beforeName$_reloadedNameSuffix'), findsOneWidget);
      expect(find.text('$periodCountAfterReload'), findsOneWidget);
      expect(find.text('$periodCountBeforeReload'), findsNothing);

      final habitualCard = find.ancestor(
        of: find.byIcon(Icons.schedule),
        matching: find.byType(Card),
      );
      expect(
        find.descendant(
          of: habitualCard,
          matching: find.text('$laterName$_reloadedNameSuffix'),
        ),
        findsOneWidget,
      );
      expect(find.text(oftenName), findsNothing);
      expect(find.text('$oftenName$_reloadedNameSuffix'), findsNothing);
    },
  );

  testWidgets(
    'keeps mem list items when scroll direction changes and hides the bottom navigation',
    (tester) async {
      // 件。既定の画面高 600 より一覧が長く、下へスクロールできる
      const scrollableMemCount = 20;
      // px。tester.drag と同じく、先にこれだけ動かしてドラッグ認識を始める
      const dragTouchSlop = 20.0;
      // px。方向が reverse になる程度。先頭の MemListItemView は画面に残る
      const reverseDragDistance = 80.0;

      final mems = [
        for (var id = 1; id <= scrollableMemCount; id++)
          savedMem(
            id: id,
            name: 'Mem $id',
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
      ];
      final l10n = buildL10n();

      await _pumpHome(tester, mems);

      await tester.tap(find.text(l10n.memListDestinationLabel));
      await tester.pumpAndSettle();

      final firstItem = find.ancestor(
        of: find.text('Mem 1'),
        matching: find.byType(MemListItemView),
      );
      expect(firstItem, findsOneWidget);
      final itemBefore = tester.widget<MemListItemView>(firstItem);
      final navigationBar = find.ancestor(
        of: find.byType(NavigationBar),
        matching: find.byType(AnimatedContainer),
      );
      expect(
        tester.widget<AnimatedContainer>(navigationBar).constraints?.maxHeight,
        defaultNavigationBarHeight,
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(CustomScrollView)),
      );
      await gesture.moveBy(const Offset(0, -dragTouchSlop));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -reverseDragDistance));
      await tester.pump();

      expect(
        identical(tester.widget<MemListItemView>(firstItem), itemBefore),
        isTrue,
      );
      expect(
        tester.widget<AnimatedContainer>(navigationBar).constraints?.maxHeight,
        zeroHeight,
      );

      await gesture.up();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'keeps the new mem fab when scrolling further in the same direction',
    (tester) async {
      // 件。既定の画面高 600 より一覧が長く、下へスクロールできる
      const scrollableMemCount = 20;
      // px。tester.drag と同じく、先にこれだけ動かしてドラッグ認識を始める
      const dragTouchSlop = 20.0;
      // px。方向が reverse になる程度
      const reverseDragDistance = 80.0;
      // 一覧のこの割合を超えても、方向が同じなら FAB は組み直さない
      const farScrollRatio = 0.8;
      // px。同じ reverse のまま、farScrollRatio を超えるまで進める
      const continueDragDistance = 80.0;
      // 回。farScrollRatio に届かないまま回り続けない
      const maxContinueDragCount = 40;

      final mems = [
        for (var id = 1; id <= scrollableMemCount; id++)
          savedMem(
            id: id,
            name: 'Mem $id',
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
      ];
      final l10n = buildL10n();

      await _pumpHome(tester, mems);

      await tester.tap(find.text(l10n.memListDestinationLabel));
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(CustomScrollView)),
      );
      await gesture.moveBy(const Offset(0, -dragTouchSlop));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -reverseDragDistance));
      await tester.pump();

      final fabSlide = tester.widget<AnimatedSlide>(find.byType(AnimatedSlide));
      final scrollPosition = tester
          .widget<HomeScreen>(find.byType(HomeScreen))
          .scrollController
          .position;

      var continueDragCount = 0;
      while (scrollPosition.pixels <=
              scrollPosition.maxScrollExtent * farScrollRatio &&
          continueDragCount < maxContinueDragCount) {
        await gesture.moveBy(const Offset(0, -continueDragDistance));
        await tester.pump();
        continueDragCount += 1;
      }

      expect(
        scrollPosition.pixels,
        greaterThan(scrollPosition.maxScrollExtent * farScrollRatio),
      );
      expect(
        identical(
          tester.widget<AnimatedSlide>(find.byType(AnimatedSlide)),
          fabSlide,
        ),
        isTrue,
      );

      await gesture.up();
      await tester.pumpAndSettle();
    },
  );
}
