import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mems_state.dart';

ProviderContainer? _uiProviderContainer;

ProviderContainer? get uiProviderContainer => _uiProviderContainer;

void holdUiProviderContainer(ProviderContainer container) {
  _uiProviderContainer = container;
}

void releaseUiProviderContainer() {
  _uiProviderContainer = null;
}

Future<void> reloadActsFromDatabase({int? memId}) => v(
      () async {
        final container = _uiProviderContainer;
        if (container == null) return;

        final memIds = memId != null
            ? {memId}
            : {
                for (final mem in container.read(memEntitiesProvider)) mem.id,
                for (final act in container.read(actEntitiesProvider))
                  act.value.memId,
              };

        for (final id in memIds) {
          await container
              .read(memEntitiesProvider.notifier)
              .refreshLatestActForMem(id);
          await container.read(actEntitiesProvider.notifier).reloadByMemId(id);
        }
      },
      {'memId': memId},
    );
