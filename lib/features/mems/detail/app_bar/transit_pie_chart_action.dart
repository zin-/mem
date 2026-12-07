import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:mem/framework/view/app_bar_actions_builder.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/router.dart';

class TransitPieChartAction extends AppBarActionBuilder {
  TransitPieChartAction(BuildContext context, int memId)
      : super(
          icon: const Icon(Icons.pie_chart),
          name: buildL10n(context).actPieChartPageTitle,
          onPressed: () => v(
            () => context.push(buildMemPiePath(memId)),
          ),
        );
}
