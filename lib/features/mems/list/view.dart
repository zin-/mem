import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/logger/log_service.dart';

class MemListView extends ConsumerWidget {
  final Widget _appBar;
  final ScrollController? _scrollController;
  final Widget Function(int memId) _itemBuilder;

  const MemListView(
    this._appBar,
    this._itemBuilder, {
    ScrollController? scrollController,
    super.key,
  }) : _scrollController = scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () => _MemListViewComponent(
          ref.watch(memListProviderV1).map((e) => e.toDomain()).toList(),
          _appBar,
          _itemBuilder,
          _scrollController,
        ),
      );
}

class _MemListViewComponent extends StatelessWidget {
  final List<Mem> _memList;
  final Widget _appBar;
  final Widget Function(int memId) _itemBuilder;
  final ScrollController? _scrollController;

  const _MemListViewComponent(
    this._memList,
    this._appBar,
    this._itemBuilder,
    this._scrollController,
  );

  @override
  Widget build(BuildContext context) => v(
        () => CustomScrollView(
          controller: _scrollController,
          slivers: [
            _appBar,
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _itemBuilder(_memList[index].id!),
                childCount: _memList.length,
              ),
            ),
          ],
        ),
        {
          '_memList': _memList,
          '_appBar': _appBar,
          '_scrollController': _scrollController,
        },
      );
}
