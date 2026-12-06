import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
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
        () => Container(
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
                _shownCount(_acts).toString(),
                style: _subHeaderTextStyle,
              ),
              Text(
                _shownDuration(_acts).format(),
                style: _subHeaderTextStyle,
              ),
            ],
          ),
        ),
        {"_group": _group},
      );
}

Iterable<List<Act>> _actsByMem(List<Act> acts) =>
    acts.groupListsBy((act) => act.memId).values;

int _shownCount(List<Act> acts) {
  var count = 0;
  for (final group in _actsByMem(acts)) {
    count += ActCount(memId: group.first.memId, acts: group).value;
  }
  return count;
}

Duration _shownDuration(List<Act> acts) {
  var recorded = Duration.zero;
  for (final group in _actsByMem(acts)) {
    recorded += ActDuration(memId: group.first.memId, acts: group).value;
  }
  return recorded;
}
