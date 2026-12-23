import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_name_matches.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/mems/transitions.dart';
import 'package:mem/values/colors.dart';

class MemNameCandidates extends ConsumerWidget {
  final int? _memId;

  const MemNameCandidates(this._memId, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final query = ref.watch(
            editingMemByMemIdProvider(_memId).select(
              (mem) => mem.value.name,
            ),
          );
          final matches = MemNameMatches.of(
            query: query,
            mems: ref.watch(memEntitiesProvider),
            excludingId: _memId,
          );

          return Column(
            children: [
              for (final mem in matches.mems)
                _MemNameCandidateTile(
                  mem,
                  () => showMemDetailPage(context, ref, mem.id),
                ),
            ],
          );
        },
        {'_memId': _memId},
      );
}

class _MemNameCandidateTile extends StatelessWidget {
  final MemEntity _mem;
  final VoidCallback _onTap;

  const _MemNameCandidateTile(this._mem, this._onTap);

  @override
  Widget build(BuildContext context) => v(
        () => ListTile(
          title: Text(
            _mem.name,
            style: _mem.doneAt != null
                ? const TextStyle(decoration: TextDecoration.lineThrough)
                : null,
          ),
          tileColor: _mem.isArchived ? secondaryGreyColor : null,
          onTap: _onTap,
        ),
        {
          '_mem': _mem,
          '_onTap': _onTap,
        },
      );
}
