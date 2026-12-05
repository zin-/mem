import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_count.dart';
import 'package:mem/features/acts/act_duration.dart';
import 'package:mem/framework/date_and_time/duration_ext.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/values/colors.dart';
import 'package:mem/values/dimens.dart';

import 'act_list_group.dart';

class ActListSubHeader extends StatelessWidget {
  final _subHeaderTextStyle = const TextStyle(color: secondaryGreyColor);

  final ActListGroup _group;
  final List<Act> _acts;

  const ActListSubHeader(
    this._group,
    this._acts, {
    super.key,
  });

  @override
  Widget build(BuildContext context) => v(
        () {
          final shown = _shownTotals(_acts);
          return Container(
            padding: defaultPadding,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    _group.label(MaterialLocalizations.of(context)),
                    style: _subHeaderTextStyle,
                  ),
                ),
                Text(
                  shown.count.toString(),
                  style: _subHeaderTextStyle,
                ),
                Text(
                  shown.recorded.format(),
                  style: _subHeaderTextStyle,
                ),
              ],
            ),
          );
        },
        {"_group": _group},
      );
}

({int count, Duration recorded}) _shownTotals(List<Act> acts) {
  var count = 0;
  var recorded = Duration.zero;
  for (final group in acts.groupListsBy((act) => act.memId).values) {
    count += ActCount.of(group)?.value ?? 0;
    recorded += ActDuration.of(group)?.value ?? Duration.zero;
  }
  return (count: count, recorded: recorded);
}
