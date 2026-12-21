import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/framework/view/reload_when_shown.dart';

void main() {
  // 回数。表示されたときに一度だけ載せる
  const shownOnce = 1;

  Widget app({
    required ProviderContainer container,
    required Future<void> Function(WidgetRef ref) onShown,
  }) =>
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: ReloadWhenShown(
              onShown: onShown,
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      );

  Future<void> resumeApp(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  testWidgets(
    'does not reload again when the provider container changes while still shown',
    (tester) async {
      var shownCount = 0;
      Future<void> onShown(WidgetRef ref) async {
        shownCount++;
      }

      final first = ProviderContainer();
      final second = ProviderContainer();
      addTearDown(first.dispose);
      addTearDown(second.dispose);

      await tester.pumpWidget(app(container: first, onShown: onShown));
      await tester.pumpAndSettle();

      expect(shownCount, shownOnce);

      // Consumer は ProviderScope に依存するので、container 差し替えで
      // didChangeDependencies が走り、表示中のままの再通知になる
      await tester.pumpWidget(app(container: second, onShown: onShown));
      await tester.pump();

      expect(shownCount, shownOnce);
    },
  );

  testWidgets(
    'does not reload when the route is covered before the scheduled reload',
    (tester) async {
      var shownCount = 0;
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        app(
          container: container,
          onShown: (_) async {
            shownCount++;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(shownCount, shownOnce);

      await resumeApp(tester);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: SizedBox.shrink()),
        ),
      );
      await tester.pumpAndSettle();

      expect(shownCount, shownOnce);
    },
  );
}
