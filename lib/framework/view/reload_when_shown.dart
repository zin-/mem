import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';

class ReloadWhenShown extends ConsumerStatefulWidget {
  final Future<void> Function(WidgetRef ref) _onShown;
  final Widget _child;

  const ReloadWhenShown({
    super.key,
    required Future<void> Function(WidgetRef ref) onShown,
    required Widget child,
  })  : _onShown = onShown,
        _child = child;

  @override
  ConsumerState<ReloadWhenShown> createState() => _ReloadWhenShownState();
}

class _ReloadWhenShownState extends ConsumerState<ReloadWhenShown>
    with WidgetsBindingObserver {
  var _wasCurrent = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _isCurrent => ModalRoute.of(context)?.isCurrent ?? true;

  void _scheduleReload() {
    // didChangeDependencies は build 中に来るので、provider の更新はその後にする
    Future(() {
      if (!mounted || !_isCurrent) return;
      widget._onShown(ref);
    });
  }

  void _reloadIfBecameCurrent() => v(() {
        if (!_isCurrent) {
          _wasCurrent = false;
          return;
        }
        if (_wasCurrent) return;
        _wasCurrent = true;
        _scheduleReload();
      });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reloadIfBecameCurrent();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isCurrent) {
      _scheduleReload();
    }
  }

  @override
  Widget build(BuildContext context) => widget._child;
}
