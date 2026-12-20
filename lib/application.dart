import 'package:material_ui/material_ui.dart';

import 'features/acts/ui_act_sync.dart';
import 'generated/l10n/app_localizations.dart';
import 'l10n/l10n.dart';
import 'features/logger/log_service.dart';
import 'router.dart';

class MemApplication extends StatefulWidget {
  final String? _initialPath;
  final String? _languageCode;

  const MemApplication({
    super.key,
    String? initialPath,
    String? languageCode,
  })  : _initialPath = initialPath,
        _languageCode = languageCode;

  @override
  State<MemApplication> createState() => _MemApplicationState();
}

class _MemApplicationState extends State<MemApplication>
    with WidgetsBindingObserver {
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      reloadActsFromDatabase();
    }
  }

  @override
  Widget build(BuildContext context) => i(
        () => MaterialApp.router(
          routerConfig: buildRouter(widget._initialPath),
          onGenerateTitle: (context) => buildL10n(context).appTitle,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          // ローカルでWindows向けにテストするときに必要
          locale: widget._languageCode == null
              ? null
              : Locale(widget._languageCode!),
          theme: ThemeData.light(useMaterial3: true),
          darkTheme: ThemeData.dark(useMaterial3: true),
          themeMode: ThemeMode.system,
        ),
        {
          'initialPath': widget._initialPath,
          'languageCode': widget._languageCode,
        },
      );
}
