import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/databases/database.dart' hide Mem, MemParent;
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/act_repository.dart';
import 'package:mem/features/acts/period_menu_item.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart.dart';
import 'package:mem/features/acts/pie_chart/pie_chart_page.dart';
import 'package:mem/features/mem_parents/mem_parent.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/settings/constants.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period_view.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/values/dimens.dart';

const _clothesName = '服';
const _bottomsName = 'ボトムス';
const _jeansName = 'デニム';

// 回。2の冪なので、どの部分集合の和も別の値になる
const _clothesCount = 1;
const _bottomsCount = 2;
const _jeansCount = 4;

// 回。今の週の終了以降。週の和に入ると、週の中の服の回数と重ならない
const _outsideCount = 8;

// 時間。1件あたりこの長さ。回数の内外は開始時刻で決まり、長さは扇に使わない
const _actDuration = Duration(hours: 1);

// 論理px。既定のテスト画面と同じ幅。高さだけを変える
const _screenWidth = 800.0;

// physicalSize を論理pxとして使う
const _devicePixelRatio = 1.0;

// 論理px。画面高さを1期間の最大高さと同じにすると、AppBar と本文の余白を引いた本文はそれ以下。
// 期間は1枚。その1ページはフリック距離より高い
const _oneSlotScreen = Size(_screenWidth, lineChartPeriodMaxHeight);

// px/秒。ページ送りの速度閾値より大きいので、離したページの隣へスナップする
const _flingSpeed = 1000.0;

// px。1枚の画面でも2枚の画面でも、1ページより短い。超えると2ページ進む
const _pageFlingDistance = 300.0;

// 論理px。AppBar と本文の余白を引いた本文が最大高さを超え、その2倍以下。
// 週は2枚で、1枚はフリック距離より高い。全期間は上限が無ければこの本文いっぱいまで伸びる
const _tallScreenHeight = 800.0;
const _tallScreen = Size(_screenWidth, _tallScreenHeight);

// Y が負だと指は上へ動く。上へ払うと過去の期間へ進む
const _towardPast = Offset(0, -_pageFlingDistance);

// 今の期間
const _currentOffset = 0;

// 1期間過去
const _previousOffset = -1;

// 2期間過去。2枚見えるときは、払うまで画面の外
const _twoPeriodsAgoOffset = _previousOffset - 1;

void main() {
  setUp(() {
    DriftDatabaseAccessor.reset();
    Singleton.reset<MemRepository>();
    Singleton.reset<ActRepository>();
    Singleton.reset<ActQueryService>();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(AppDatabase.memory()),
    );
  });

  tearDown(() async {
    await DriftRepository.close();
    Singleton.reset<MemRepository>();
    Singleton.reset<ActRepository>();
    Singleton.reset<ActQueryService>();
  });

  testWidgets(
    'selecting a week shows that range and drops acts outside it',
    (tester) async {
      final clothesId = await _seed();
      await _pumpPage(tester, clothesId);

      expect(
        _sections(tester).map((section) => section.value),
        [
          (_bottomsCount + _jeansCount).toDouble(),
          (_clothesCount + _outsideCount).toDouble(),
        ],
      );
      expect(find.byType(PageView), findsNothing);
      expect(find.text(_jeansName), findsNothing);

      final localizations = _localizations(tester);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<PeriodMenuItem>(
              find.widgetWithText(PeriodMenuItem, Period.all.name),
            )
            .enabled,
        isFalse,
      );
      await tester.tap(find.text(Period.aWeek.name));
      await tester.pumpAndSettle();

      expect(
        _visibleRange(localizations),
        findsOneWidget,
      );
      expect(
        _visibleRange(localizations, offset: _previousOffset),
        findsNothing,
      );
      expect(
        _sections(tester).map((section) => section.value),
        [
          (_bottomsCount + _jeansCount).toDouble(),
          _clothesCount.toDouble(),
        ],
      );
      expect(find.text('${_clothesCount + _outsideCount}'), findsNothing);
      expect(find.text(_jeansName), findsNothing);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<PeriodMenuItem>(
              find.widgetWithText(PeriodMenuItem, Period.aWeek.name),
            )
            .enabled,
        isFalse,
      );
      await tester.tap(find.text(Period.all.name));
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);
      expect(
        find.text(
          _rangeLabel(localizations),
        ),
        findsNothing,
      );
      expect(
        _sections(tester).map((section) => section.value),
        [
          (_bottomsCount + _jeansCount).toDouble(),
          (_clothesCount + _outsideCount).toDouble(),
        ],
      );
    },
  );

  testWidgets(
    'shows the previous week below when the body is taller than one period',
    (tester) async {
      final clothesId = await _seed();
      await _pumpPage(tester, clothesId, screen: _tallScreen);
      await _selectPeriod(tester, Period.aWeek);

      final localizations = _localizations(tester);

      expect(_visibleRange(localizations), findsOneWidget);
      expect(
        _visibleRange(localizations, offset: _previousOffset),
        findsOneWidget,
      );
      expect(
        _visibleRange(localizations, offset: _twoPeriodsAgoOffset),
        findsNothing,
      );
      expect(
        tester.getSize(find.byType(PieChart).hitTestable()).height,
        lessThanOrEqualTo(lineChartPeriodMaxHeight),
      );
    },
  );

  testWidgets(
    'shows only the current week when the body fits in one period',
    (tester) async {
      final clothesId = await _seed();
      await _pumpPage(tester, clothesId);
      await _selectPeriod(tester, Period.aWeek);

      final localizations = _localizations(tester);

      expect(_visibleRange(localizations), findsOneWidget);
      expect(
        _visibleRange(localizations, offset: _previousOffset),
        findsNothing,
      );
    },
  );

  testWidgets(
    'advances one week when flung upward',
    (tester) async {
      final clothesId = await _seed();
      await _pumpPage(tester, clothesId, screen: _tallScreen);
      await _selectPeriod(tester, Period.aWeek);

      final localizations = _localizations(tester);

      await _flingChart(tester, _towardPast);

      expect(_visibleRange(localizations), findsNothing);
      expect(
        _visibleRange(localizations, offset: _previousOffset),
        findsOneWidget,
      );
      expect(
        _visibleRange(localizations, offset: _twoPeriodsAgoOffset),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'returns to one page without a window',
    (tester) async {
      final clothesId = await _seed();
      await _pumpPage(tester, clothesId, screen: _tallScreen);
      await _selectPeriod(tester, Period.aWeek);
      await _selectPeriod(tester, Period.all);

      final localizations = _localizations(tester);

      expect(find.byType(PageView), findsNothing);
      expect(find.text(_rangeLabel(localizations)), findsNothing);
      expect(
        _periodBlockHeight(tester),
        lessThanOrEqualTo(lineChartPeriodMaxHeight),
      );
      expect(
        _sections(tester).map((section) => section.value),
        [
          (_bottomsCount + _jeansCount).toDouble(),
          (_clothesCount + _outsideCount).toDouble(),
        ],
      );
    },
  );
}

Future<int> _seed() async {
  final clothes =
      await MemRepository().receive(Mem(null, _clothesName, null, null));
  final bottoms =
      await MemRepository().receive(Mem(null, _bottomsName, null, null));
  final jeans =
      await MemRepository().receive(Mem(null, _jeansName, null, null));
  await MemRepository().receiveParent(
    MemParent(memId: bottoms.id, parentMemId: clothes.id),
  );
  await MemRepository().receiveParent(
    MemParent(memId: jeans.id, parentMemId: bottoms.id),
  );

  final week = Period.aWeek.toPeriod(
    DateAndTime.now(),
    defaultStartOfDay,
  )!;

  Future<void> finished(int memId, int count, DateAndTime start) async {
    for (var index = 0; index < count; index++) {
      final end = start.add(_actDuration);
      await ActRepository().receive(
        FinishedAct(
          memId,
          start,
          DateAndTime.from(end, timeOfDay: end),
        ),
      );
    }
  }

  await finished(clothes.id, _clothesCount, week.start);
  await finished(bottoms.id, _bottomsCount, week.start);
  await finished(jeans.id, _jeansCount, week.start);
  // end は含まない。ここから先は今の週の外
  await finished(clothes.id, _outsideCount, week.end);
  return clothes.id;
}

Future<void> _pumpPage(
  WidgetTester tester,
  int memId, {
  Size screen = _oneSlotScreen,
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = _devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        preferenceProvider(startOfDayKey).overrideWith(() => _FakeStartOfDay()),
      ],
      child: MaterialApp(
        home: PieChartPage(memId: memId),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _selectPeriod(WidgetTester tester, Period period) async {
  await tester.tap(find.byIcon(Icons.more_vert));
  await tester.pumpAndSettle();
  await tester.tap(find.text(period.name));
  await tester.pumpAndSettle();
}

Future<void> _flingChart(WidgetTester tester, Offset offset) async {
  await tester.fling(
    find.byType(PieChart).hitTestable().first,
    offset,
    _flingSpeed,
  );
  await tester.pumpAndSettle();
}

double _periodBlockHeight(WidgetTester tester) {
  final block = find.ancestor(
    of: find.byType(ActPieChart),
    matching: find.byWidgetPredicate(
      (widget) => widget is Flex && widget.direction == Axis.vertical,
    ),
  );
  expect(block, findsOneWidget);
  return tester.getSize(block).height;
}

List<PieChartSectionData> _sections(WidgetTester tester) =>
    tester.widget<PieChart>(find.byType(PieChart)).data.sections;

MaterialLocalizations _localizations(WidgetTester tester) =>
    MaterialLocalizations.of(tester.element(find.byType(PieChartPage)));

String _rangeLabel(
  MaterialLocalizations localizations, {
  Period period = Period.aWeek,
  int offset = _currentOffset,
}) =>
    period
        .toPeriod(DateAndTime.now(), defaultStartOfDay, offset: offset)!
        .formatCompactRange(localizations);

Finder _visibleRange(
  MaterialLocalizations localizations, {
  Period period = Period.aWeek,
  int offset = _currentOffset,
}) =>
    find
        .text(_rangeLabel(localizations, period: period, offset: offset))
        .hitTestable();

class _FakeStartOfDay extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) => defaultStartOfDay;
}
