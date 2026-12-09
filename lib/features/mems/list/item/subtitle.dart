import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/mems/mem_period.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/values/colors.dart';

class MemListItemSubtitle extends ConsumerWidget {
  final int _memId;
  final MemDueAt? _dueAt;

  const MemListItemSubtitle(this._memId, this._dueAt, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final mem = ref.watch(memByMemIdProvider(_memId));
          return _MemListItemSubtitle(
            _memId,
            mem?.period,
            _dueAt,
          );
        },
        {
          '_memId': _memId,
          '_dueAt': _dueAt,
        },
      );
}

class _MemListItemSubtitle extends StatelessWidget {
  final int _memId;
  final DateAndTimePeriod? _memPeriod;
  final MemDueAt? _dueAt;

  const _MemListItemSubtitle(
    this._memId,
    this._memPeriod,
    this._dueAt,
  );

  @override
  Widget build(BuildContext context) => v(
        () {
          final dueAt = _dueAt;
          return Wrap(
            children: [
              if (_memPeriod != null) MemPeriodTexts(_memId),
              if (dueAt != null)
                Text(
                  dueAt.shortText((time) => time.format(context)),
                  style: TextStyle(
                    color:
                        DateTime.now().isAfter(dueAt.at) ? warningColor : null,
                  ),
                ),
            ],
          );
        },
        {
          '_memId': _memId,
          '_memPeriod': _memPeriod,
          '_dueAt': _dueAt,
        },
      );
}
