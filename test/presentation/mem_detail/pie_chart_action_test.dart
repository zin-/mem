import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mem/features/acts/mem_act_breakdown.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart_provider.dart';
import 'package:mem/features/acts/pie_chart/pie_chart_page.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';
import 'package:mem/features/mem_preposts/mem_prepost_state.dart';
import 'package:mem/features/mems/detail/page.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/features/mems/home/habitual_mems.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/settings/constants.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/target_states.dart';
import 'package:mem/framework/view/list_value_state_notifier.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/router.dart';

import '../../entity_factories.dart';

// 保存済みの親。詳細ルートの id
const _parentMemId = 1;

// 直下の子。childMemIds にあるときだけ円を出す
const _childMemId = 2;

class _FakeMemEntities extends MemEntities {
  final Iterable<MemEntity> _initial;

  _FakeMemEntities(this._initial);

  @override
  Iterable<MemEntity> build() => _initial;

  // 詳細の下にホームが積まれる。一覧の再読込は実 DB を叩く
  @override
  Future<void> loadMemList({bool? archived, bool? done}) async {}
}

class _FakeTargetState extends TargetState {
  @override
  Future<RateEditing> build(int? memId) async => RateEditing.initial();
}

class _FakeMemPrePostEntitiesByMemId extends MemPrePostEntitiesByMemId {
  @override
  Future<Iterable<MemPrePostEntityV1>> build(int? memId) async => [];
}

class _FakeStartOfDay extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) => defaultStartOfDay;
}

class _FakeHabitualCount extends Preference<int> {
  @override
  int build(PreferenceKey<int> key) => defaultHabitualMemsCount;
}

MemEntity _parent({required List<int> childMemIds}) =>
    savedMem(id: _parentMemId, name: 'clothes').updatedWith(
      parentsLoaded: () => true,
      childMemIds: () => childMemIds,
    );

List<Override> _overrides(List<int> childMemIds) => [
      memEntitiesProvider.overrideWith(
        () => _FakeMemEntities([_parent(childMemIds: childMemIds)]),
      ),
      targetStateProvider(_parentMemId).overrideWith(() => _FakeTargetState()),
      memPrePostEntitiesByMemIdProvider(_parentMemId).overrideWith(
        () => _FakeMemPrePostEntitiesByMemId(),
      ),
      memNotificationsByMemIdProvider(_parentMemId).overrideWith(
        (ref) => ListValueStateNotifier<MemNotificationEntityV1>([]),
      ),
      preferenceProvider(startOfDayKey).overrideWith(() => _FakeStartOfDay()),
      preferenceProvider(habitualMemsCountKey).overrideWith(
        () => _FakeHabitualCount(),
      ),
      habitualMemsProvider.overrideWith((ref) async => <HabitualMem>[]),
      // 円を開いても実 DB を辿らない。読み込み中の表示が終わらない
      actPieChartProvider.overrideWith((ref, query) {
        final breakdown = MemActBreakdown.of(
          memId: query.memId,
          childIdsByParentId: const {},
          counts: const [],
          durations: const [],
        );
        if (breakdown == null) {
          throw StateError('act amounts repeat a mem id');
        }
        return ActPieChartLoad.of(
          breakdown: breakdown,
          nameByMemId: const {},
        );
      }),
    ];

Future<GoRouter> _pumpDetail(
  WidgetTester tester, {
  required List<int> childMemIds,
}) async {
  final router = buildRouter(buildMemDetailPath(_parentMemId));
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(childMemIds),
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

List<IconData?> _actionIcons(WidgetTester tester) {
  final appBar = tester.widget<AppBar>(find.byType(AppBar));
  return [
    for (final action in appBar.actions!)
      if (action is IconButton) (action.icon as Icon).icon,
  ];
}

void main() {
  testWidgets(
    'saved mem with children shows a pie icon beside the chart and opens the pie route',
    (tester) async {
      final router = await _pumpDetail(
        tester,
        childMemIds: const [_childMemId],
      );

      expect(
        find.byType(MemDetailPage),
        findsOneWidget,
      );
      expect(
        _actionIcons(tester),
        [Icons.show_chart, Icons.pie_chart],
      );
      final pieButton = find.widgetWithIcon(IconButton, Icons.pie_chart);
      expect(
        tester.widget<IconButton>(pieButton).tooltip,
        buildL10n().actPieChartPageTitle,
      );

      await tester.tap(pieButton);
      await tester.pumpAndSettle();

      expect(router.state.uri.path, buildMemPiePath(_parentMemId));
      expect(find.byType(PieChartPage), findsOneWidget);
    },
  );

  testWidgets(
    'saved mem without children has no pie icon',
    (tester) async {
      await _pumpDetail(tester, childMemIds: const []);

      expect(find.byIcon(Icons.pie_chart), findsNothing);
      expect(_actionIcons(tester).first, Icons.show_chart);
    },
  );
}
