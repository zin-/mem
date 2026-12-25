import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/framework/view/hero_view.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_name_matches.dart';
import 'package:mem/features/mems/mem_search.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/mems/transitions.dart';
import 'package:mem/values/colors.dart';

Key keyMemName = const Key("mem-name");

// 打鍵の途中では全件を読まず、手が止まってから一覧検索と同じ読み込みを呼ぶ
const memNameSearchSettleDuration = Duration(milliseconds: 300);

String _memNameTag(int? memId) => heroTag('mem-name', memId);

class MemNameTextFormField extends ConsumerStatefulWidget {
  final int? _memId;

  const MemNameTextFormField(this._memId, {super.key});

  @override
  ConsumerState<MemNameTextFormField> createState() =>
      _MemNameTextFormFieldState();
}

class _MemNameTextFormFieldState extends ConsumerState<MemNameTextFormField> {
  Timer? _searchSettleTimer;

  @override
  void dispose() {
    _searchSettleTimer?.cancel();
    super.dispose();
  }

  void _loadSearchWhenSettled(String query) {
    _searchSettleTimer?.cancel();
    if (query.isEmpty) return;
    _searchSettleTimer = Timer(memNameSearchSettleDuration, () {
      if (!mounted) return;
      loadMemsForSearch(ref.read(memEntitiesProvider.notifier));
    });
  }

  @override
  Widget build(BuildContext context) => v(
        () {
          final memId = widget._memId;
          final editingMem = ref.read(editingMemByMemIdProvider(memId));
          final query = ref.watch(
            editingMemByMemIdProvider(memId).select(
              (mem) => mem.value.name,
            ),
          );
          final matches = MemNameMatches.of(
            query: query,
            mems: ref.watch(memEntitiesProvider),
            excludingId: memId,
          );

          return Column(
            children: [
              _MemNameTextFormField(
                memId,
                editingMem.value.name,
                (value) {
                  ref.read(editingMemByMemIdProvider(memId).notifier).updatedBy(
                        editingMem.updatedWith(
                          (mem) => Mem(mem.id, value, mem.doneAt, mem.period),
                        ),
                      );
                  _loadSearchWhenSettled(value);
                },
              ),
              for (final mem in matches.mems)
                _MemNameMatchTile(
                  mem,
                  () => showMemDetailPage(context, ref, mem.id),
                ),
            ],
          );
        },
        {
          '_memId': widget._memId,
        },
      );
}

class _MemNameTextFormField extends StatelessWidget {
  final int? _memId;
  final String _memName;
  final void Function(String value) _onChanged;

  const _MemNameTextFormField(this._memId, this._memName, this._onChanged);

  @override
  Widget build(BuildContext context) => v(
        () {
          final l10n = buildL10n(context);

          return HeroView(
            _memNameTag(_memId),
            TextFormField(
              key: keyMemName,
              initialValue: _memName,
              decoration: InputDecoration(
                labelText: l10n.memNameLabel,
              ),
              autofocus: _memName.isEmpty,
              validator: (value) =>
                  (value?.isEmpty ?? false) ? l10n.requiredError : null,
              onChanged: _onChanged,
            ),
          );
        },
        {
          '_memId': _memId,
          '_memName': _memName,
        },
      );
}

class _MemNameMatchTile extends StatelessWidget {
  final MemEntity _mem;
  final VoidCallback _onTap;

  const _MemNameMatchTile(this._mem, this._onTap);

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

class MemNameText extends ConsumerWidget {
  final int? _memId;

  const MemNameText(this._memId, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final mem = ref.watch(memByMemIdProvider(_memId));

          return _MemNameText(
            mem?.name ?? '',
            _memNameTag(_memId),
            mem?.doneAt != null,
          );
        },
        {
          '_memId': _memId,
        },
      );
}

class _MemNameText extends StatelessWidget {
  final String _memName;
  final String _memNameTag;
  final bool _isDone;

  const _MemNameText(this._memName, this._memNameTag, this._isDone);

  @override
  Widget build(BuildContext context) => v(
        () => HeroView(
          _memNameTag,
          Text(
            _memName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _isDone
                ? const TextStyle(decoration: TextDecoration.lineThrough)
                : null,
          ),
        ),
        {
          '_memName': _memName,
          '_memNameTag': _memNameTag,
          '_isDone': _isDone,
        },
      );
}
