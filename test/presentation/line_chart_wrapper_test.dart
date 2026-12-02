import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/acts_summary.dart';
import 'package:mem/features/acts/line_chart/line_chart_wrapper.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/generated/l10n/app_localizations.dart';
import 'package:mem/l10n/l10n.dart';

void main() {
  Future<void> pumpChart(
    WidgetTester tester,
    ActsSummary summary,
    String Function(double value) formatValue,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        onGenerateTitle: (context) => buildL10n(context).test,
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 400,
            child: LineChartWrapper(summary, formatValue),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'formats inner axis dates with month-day and day-of-month',
    (tester) async {
      final acts = List.generate(
        27,
        (index) {
          final date = DateAndTime.from(
            DateTime(2024, 12, 25).add(Duration(days: index)),
          );
          return FinishedAct(1, date, date);
        },
      );

      await pumpChart(
        tester,
        ActsSummary(acts, AggregationType.count),
        (value) => value.toInt().toString(),
      );

      final localizations = MaterialLocalizations.of(
        tester.element(find.byType(LineChartWrapper)),
      );

      expect(
        find.text(localizations.formatShortMonthDay(DateTime(2025, 1, 1))),
        findsOneWidget,
      );
      expect(find.text('10'), findsOneWidget);
    },
  );

  testWidgets(
    'weekly axis labels the first week of each month',
    (tester) async {
      await pumpChart(
        tester,
        ActsSummary(
          [
            FinishedAct(
              1,
              DateAndTime(2026, 7, 14, 10),
              DateAndTime(2026, 7, 14, 11),
            ),
          ],
          AggregationType.count,
          period: DateAndTimePeriod(
            start: DateAndTime(2026, 7, 14, 5),
            end: DateAndTime(2026, 10, 14, 5),
          ),
        ),
        (value) => value.toInt().toString(),
      );

      final localizations = MaterialLocalizations.of(
        tester.element(find.byType(LineChartWrapper)),
      );

      expect(
        find.text(localizations.formatShortMonthDay(DateTime(2026, 9, 7))),
        findsOneWidget,
      );
      expect(find.text('10'), findsNothing);
    },
  );

  testWidgets(
    'year axis labels the first week of each quarter',
    (tester) async {
      await pumpChart(
        tester,
        ActsSummary(
          [
            FinishedAct(
              1,
              DateAndTime(2026, 4, 6, 10),
              DateAndTime(2026, 4, 6, 11),
            ),
          ],
          AggregationType.count,
          period: DateAndTimePeriod(
            start: DateAndTime(2025, 10, 14, 5),
            end: DateAndTime(2026, 10, 14, 5),
          ),
        ),
        (value) => value.toInt().toString(),
      );

      final localizations = MaterialLocalizations.of(
        tester.element(find.byType(LineChartWrapper)),
      );

      expect(
        find.text(localizations.formatShortMonthDay(DateTime(2026, 4, 6))),
        findsOneWidget,
      );
      expect(
        find.text(localizations.formatShortMonthDay(DateTime(2026, 7, 6))),
        findsOneWidget,
      );
      expect(
        find.text(localizations.formatShortMonthDay(DateTime(2026, 5, 4))),
        findsNothing,
      );
      expect(
        find.text(localizations.formatShortMonthDay(DateTime(2026, 6, 1))),
        findsNothing,
      );
      expect(
        find.text(localizations.formatShortMonthDay(DateTime(2025, 10, 13))),
        findsOneWidget,
      );
      expect(
        find.text(localizations.formatShortMonthDay(DateTime(2026, 10, 12))),
        findsOneWidget,
      );
      expect(
        find.text(localizations.formatCompactDate(DateTime(2025, 10, 13))),
        findsNothing,
      );
      expect(
        find.text(localizations.formatCompactDate(DateTime(2026, 10, 12))),
        findsNothing,
      );
    },
  );

  testWidgets(
    'empty summary has no baseline and zero-length series',
    (tester) async {
      await pumpChart(
        tester,
        ActsSummary(<Act>[], AggregationType.count),
        (value) => value.toInt().toString(),
      );

      final data = tester.widget<LineChart>(find.byType(LineChart)).data;

      // fl_chart は baseline の null を 0 にする。空の max も min も 0
      const emptyValue = 0.0;
      // maxY は max + 1
      const emptyMaxY = emptyValue + 1;
      // max == min のとき目盛り間隔は 1
      const flatInterval = 1.0;

      expect(data.baselineX, emptyValue);
      expect(data.minY, emptyValue);
      expect(data.maxY, emptyMaxY);
      expect(data.gridData.horizontalInterval, flatInterval);
      expect(
        data.lineBarsData.map((bar) => bar.spots),
        everyElement(isEmpty),
      );
    },
  );

  testWidgets(
    'daily axis labels the 20th with the day number',
    (tester) async {
      await pumpChart(
        tester,
        ActsSummary(
          [
            FinishedAct(
              1,
              DateAndTime(2025, 1, 1, 0),
              DateAndTime(2025, 1, 1, 1),
            ),
          ],
          AggregationType.count,
        ),
        (value) => value.toInt().toString(),
      );

      final getTitlesWidget = tester
          .widget<LineChart>(find.byType(LineChart))
          .data
          .titlesData
          .bottomTitles
          .sideTitles
          .getTitlesWidget;

      final day20 = DateTime(2025, 1, 20);
      final value = day20.millisecondsSinceEpoch.toDouble();
      // ms。値そのものではないので、端の月日表示にならない
      const offsetFromValue = 1.0;
      // px。中央が端の 10% より内側に入る幅
      const axisSize = 100.0;
      // px。幅の中央。端から 10% の空文字には入らない
      const middle = axisSize / 2;
      // TitleMeta の必須項目。下軸の文字列は interval も回転も見ない
      const appliedInterval = 1.0;
      const quarterTurns = 0;

      final label = getTitlesWidget(
        value,
        TitleMeta(
          min: value - offsetFromValue,
          max: value + offsetFromValue,
          parentAxisSize: axisSize,
          axisPosition: middle,
          appliedInterval: appliedInterval,
          sideTitles: const SideTitles(),
          formattedValue: '',
          axisSide: AxisSide.bottom,
          rotationQuarterTurns: quarterTurns,
        ),
      ) as Text;

      expect(label.data, '20');
    },
  );

  testWidgets(
    'tooltip text is the formatted spot y',
    (tester) async {
      await pumpChart(
        tester,
        ActsSummary(
          [
            FinishedAct(
              1,
              DateAndTime(2024, 1, 1, 0),
              DateAndTime(2024, 1, 1, 1),
            ),
          ],
          AggregationType.count,
        ),
        (value) => '${value.toInt()} items',
      );

      const spot = FlSpot(1, 4);
      final getTooltipItems = tester
          .widget<LineChart>(find.byType(LineChart))
          .data
          .lineTouchData
          .touchTooltipData
          .getTooltipItems;

      final items = getTooltipItems([
        LineBarSpot(
          LineChartBarData(spots: const [spot], color: Colors.teal),
          0,
          spot,
        ),
        LineBarSpot(
          LineChartBarData(
            spots: const [spot],
            gradient: const LinearGradient(colors: [Colors.red, Colors.orange]),
          ),
          1,
          spot,
        ),
      ]);

      expect(
        items,
        [
          const LineTooltipItem(
            '4 items',
            TextStyle(
              color: Colors.teal,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const LineTooltipItem(
            '4 items',
            TextStyle(
              color: Colors.red,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ],
      );
    },
  );

  testWidgets(
    'tooltip fits inside the chart vertically',
    (tester) async {
      await pumpChart(
        tester,
        ActsSummary(
          [
            FinishedAct(
              1,
              DateAndTime(2024, 1, 1, 0),
              DateAndTime(2024, 1, 1, 1),
            ),
          ],
          AggregationType.count,
        ),
        (value) => '${value.toInt()} items',
      );

      final touchTooltipData = tester
          .widget<LineChart>(find.byType(LineChart))
          .data
          .lineTouchData
          .touchTooltipData;

      expect(touchTooltipData.fitInsideVertically, isTrue);
    },
  );
}
