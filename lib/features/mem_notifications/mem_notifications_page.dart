import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem_name.dart';
import 'package:mem/features/targets/target_view.dart';

import 'after_act_started_notification_view.dart';
import 'weekday_schedule_view.dart';

class MemNotificationsPage extends StatelessWidget {
  final int? _memId;

  const MemNotificationsPage(this._memId, {super.key});

  @override
  Widget build(BuildContext context) => v(
        () => Scaffold(
          appBar: AppBar(
            title: MemNameText(_memId),
          ),
          body: SingleChildScrollView(
            child: Flex(
              direction: Axis.vertical,
              children: [
                WeekdayScheduleView(_memId),
                TargetText(_memId),
                AfterActStartedNotificationView(_memId),
              ],
            ),
          ),
        ),
        {
          "_memId": _memId,
        },
      );
}
