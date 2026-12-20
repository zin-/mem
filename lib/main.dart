import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/acts/counter/act_counter_client.dart';
import 'features/acts/ui_act_sync.dart';
import 'application.dart';
import 'framework/date_and_time/date_and_time.dart';
import 'features/logger/log_service.dart';
import 'framework/notifications/flutter_local_notifications_wrapper.dart';
import 'framework/notifications/notification_actions.dart';
import 'framework/notifications/notification_repository.dart';
import 'router.dart';

Future<void> main({String? languageCode}) async =>
    await _runApplication(languageCode: languageCode);

@pragma('vm:entry-point')
Future<void> launchActCounterConfigure() async {
  return await _runApplication(
    initialPath: newActCountersPath,
  );
}

Future<void> _runApplication({
  String? initialPath,
  String? languageCode,
}) async =>
    await LogService().init(
      () async {
        FlutterLocalNotificationsWrapper.notificationResponseHandler =
            onNotificationResponseReceived;
        WidgetsFlutterBinding.ensureInitialized();

        if (initialPath != null ||
            await NotificationRepository().ship() == false) {
          final container = uiProviderContainer ?? ProviderContainer();
          holdUiProviderContainer(container);
          return runApp(
            UncontrolledProviderScope(
              container: container,
              // observers: [DebugObserver()],
              child: MemApplication(
                initialPath: initialPath,
                languageCode: languageCode,
              ),
            ),
          );
        }
      },
    );

@pragma('vm:entry-point')
Future<void> onNotificationResponseReceived(dynamic details) async {
  await LogService().init(
    () async {
      await onDidReceiveNotificationResponse(
        details,
        (memId) => v(
          () async {
            if (memId is int) {
              await _runApplication(
                initialPath: buildMemDetailPath(memId),
              );
            }
          },
          {
            'memId': memId,
          },
        ),
        (actionId, memId) => v(
          () async {
            if (actionId is String && memId is int) {
              await buildNotificationActions()
                  .singleWhere(
                    (e) => e.id == actionId,
                  )
                  .onTapped(memId);
              await reloadActsFromDatabase(memId: memId);
            }
          },
          {
            'actionId': actionId,
            'memId': memId,
          },
        ),
      );
    },
  );
}

// FIXME HomeWidget関連の処理、場所が適切ではない
const uriSchema = 'mem';
const appId = 'zin.playground.mem';
const actCounter = 'act_counters';
const memIdParamName = 'mem_id';

@pragma('vm:entry-point')
Future<void> backgroundCallback(Uri? uri) async {
  await LogService().init(
    () async {
      if (uri != null && uri.scheme == uriSchema && uri.host == appId) {
        if (uri.pathSegments.contains(actCounter)) {
          final memId = uri.queryParameters[memIdParamName];

          if (memId != null) {
            await ActCounterClient().increment(
              int.parse(memId),
              DateAndTime.now(),
            );
          }
        }
      }
    },
  );
}

// class DebugObserver extends ProviderObserver {
//   @override
//   void didDisposeProvider(ProviderObserverContext context) {
//     debugPrint('Disposed provider: ${context.provider.name}');
//   }

//   @override
//   void didAddProvider(ProviderObserverContext context, Object? value) {
//     debugPrint('Added provider: ${context.provider.name}');
//   }

//   @override
//   void didUpdateProvider(ProviderObserverContext context, Object? previousValue,
//       Object? newValue) {
//     debugPrint('Updated: ${context.provider.name}');
//   }
// }
