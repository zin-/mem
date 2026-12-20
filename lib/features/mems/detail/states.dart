import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:mem/framework/view/list_value_state_notifier.dart';
import 'package:mem/framework/view/value_state_notifier.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/mem_items/mem_item.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/states.dart';

void listenMemInitialLoad(
  Ref ref,
  int? memId,
  ValueStateNotifier<MemViewData> notifier,
) {
  ref.listen<MemEntity?>(
    memByMemIdProvider(memId),
    (prev, next) {
      if (prev == null && next != null) {
        notifier.updatedBy(MemViewData.fromEntity(next));
      }
    },
  );
}

void listenMemItemsInitialLoad(
  Ref ref,
  int? memId,
  ListValueStateNotifier<MemItemEntityV1> notifier,
) {
  ref.listen<MemEntity?>(
    memByMemIdProvider(memId),
    (prev, next) {
      final prevItems = prev?.items;
      final nextItems = next?.items;
      // 空の下書きへ入力済みなら、後から届いた保存済み item で上書きしない
      if ((prevItems == null || prevItems.isEmpty) &&
          nextItems != null &&
          nextItems.isNotEmpty &&
          _isUntouchedMemoDraft(notifier.current)) {
        notifier.updatedBy(_savedMemItemsAsDraft(nextItems));
      }
    },
  );
}

List<MemItemEntityV1> _savedMemItemsAsDraft(List<MemItemEntity> items) =>
    items.map<MemItemEntityV1>(SavedMemItemEntityV1.fromEntityV2).toList();

bool _isUntouchedMemoDraft(List<MemItemEntityV1> items) {
  if (items.length != 1) return false;
  final item = items.single;
  return item is! SavedMemItemEntityV1 && item.value.value.isEmpty;
}

final editingMemByMemIdProvider = StateNotifierProvider.autoDispose
    .family<ValueStateNotifier<MemViewData>, MemViewData, int?>(
  (ref, memId) => v(
    () {
      final mem = ref.read(memByMemIdProvider(memId));
      final notifier = ValueStateNotifier(
        mem == null ? MemViewData.newMem() : MemViewData.fromEntity(mem),
      );

      listenMemInitialLoad(ref, memId, notifier);

      return notifier;
    },
    {"memId": memId},
  ),
);

final memItemsByMemIdProvider = StateNotifierProvider.autoDispose.family<
    ListValueStateNotifier<MemItemEntityV1>, List<MemItemEntityV1>, int?>(
  (ref, memId) => v(
    () {
      final saved = ref.read(memByMemIdProvider(memId))?.items;
      final notifier = ListValueStateNotifier(
        saved == null || saved.isEmpty
            ? [MemItemEntityV1(MemItem(memId, MemItemType.memo, ""))]
            : _savedMemItemsAsDraft(saved),
      );

      listenMemItemsInitialLoad(ref, memId, notifier);

      return notifier;
    },
    {'memId': memId},
  ),
);
