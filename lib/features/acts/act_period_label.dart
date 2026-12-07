import 'package:material_ui/material_ui.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_and_time_period_view.dart';

class ActPeriodLabel extends StatelessWidget {
  final WithStartAndEnd? _period;

  const ActPeriodLabel(this._period, {super.key});

  @override
  Widget build(BuildContext context) {
    final period = _period;
    if (period == null) {
      return const SizedBox.shrink();
    }
    return Text(
      period.formatCompactRange(MaterialLocalizations.of(context)),
      textAlign: TextAlign.center,
    );
  }
}
