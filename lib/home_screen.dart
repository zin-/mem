import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:mem/features/acts/list/view.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/widgets/scroll_controllable_widget.dart';
import 'package:mem/framework/view/drawer.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/view.dart';
import 'package:mem/features/mems/list/widget.dart';
import 'package:mem/features/mems/list/show_new_mem_fab.dart';
import 'package:mem/values/dimens.dart';
import 'package:mem/values/durations.dart';

class HomeScreen extends StatelessWidget {
  final ScrollController scrollController = ScrollController();

  HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => HomePage(scrollController);
}

class HomePage extends StatefulWidget {
  final ScrollController scrollController;

  const HomePage(this.scrollController, {super.key});

  @override
  State<StatefulWidget> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _showIndex = 0;

  @override
  Widget build(BuildContext context) => v(
        () {
          final bodies = [
            HomeView(widget.scrollController),
            MemListWidget(widget.scrollController),
            ActList(
              null,
              widget.scrollController,
            ),
          ];
          final floatingActionButtons = [
            null,
            ShowNewMemFab(widget.scrollController),
            null,
          ];

          return Scaffold(
            drawer: ApplicationDrawer(),
            body: SafeArea(child: bodies[_showIndex]),
            floatingActionButton: floatingActionButtons[_showIndex],
            bottomNavigationBar: _HomeNavigationBar(
              widget.scrollController,
              selectedIndex: _showIndex,
              onDestinationSelected: (selectedIndex) => v(
                () => setState(
                  () => _showIndex = selectedIndex,
                ),
                {"selectedIndex": selectedIndex},
              ),
            ),
          );
        },
        {
          "_showIndex": _showIndex,
        },
      );
}

class _HomeNavigationBar extends ScrollControllableWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  const _HomeNavigationBar(
    super.scrollController, {
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  @override
  State<_HomeNavigationBar> createState() => _HomeNavigationBarState();
}

class _HomeNavigationBarState extends State<_HomeNavigationBar>
    with ScrollControllableStateMixin {
  @override
  Widget build(BuildContext context) => v(
        () {
          final isHidden = scrollDirection == ScrollDirection.reverse;
          final l10n = buildL10n(context);

          return AnimatedContainer(
            height: isHidden ? zeroHeight : defaultNavigationBarHeight,
            duration: defaultTransitionDuration,
            child: AnimatedOpacity(
              opacity: isHidden ? 0.0 : 1.0,
              duration: defaultTransitionDuration,
              child: NavigationBar(
                selectedIndex: widget.selectedIndex,
                onDestinationSelected: widget.onDestinationSelected,
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.home),
                    label: l10n.homeDestinationLabel,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.list),
                    label: l10n.memListDestinationLabel,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.playlist_play),
                    label: l10n.actListDestinationLabel,
                  ),
                ],
              ),
            ),
          );
        },
        {
          "scrollDirection": scrollDirection,
          "selectedIndex": widget.selectedIndex,
        },
      );
}
