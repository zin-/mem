import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target_entity.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/framework/notifications/changed_schedule_ids.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';

import 'mem_entity.dart';
import 'mem_service.dart';
import 'mem_view_data.dart';

class MemClient {
  final MemService _memService;
  final NotificationClient _notificationClient;

  Future<
      (
        (
          List<MemItemEntityV1>,
          List<MemNotificationEntity>?,
          TargetEntityV1?,
          List<MemPrePostEntityV1>?,
          MemEntity,
        ),
        DateTime?
      )> save(
    MemViewData mem,
    List<MemItemEntityV1> memItemList,
    List<MemNotificationEntityV1> memNotificationList,
    TargetEntityV1? target,
    List<MemPrePostEntityV1>? memPrePosts, {
    Iterable<Rate>? rates,
  }) =>
      v(
        () async {
          final now = DateTime.now();
          final before = mem.isSaved
              ? await _notificationClient.reminderSchedules(mem.id, now: now)
              : null;

          final (
            savedMemItems,
            savedMemNotifications,
            savedTarget,
            savedMemPrePosts,
            memEntityV2
          ) = await _memService.save(
            (
              mem,
              memItemList,
              memNotificationList,
              target,
              memPrePosts,
            ),
            rates: rates,
          );

          final changed = before == null
              ? null
              : ChangedScheduleIds.of(
                  before: before,
                  after: await _notificationClient.reminderSchedules(
                    memEntityV2.id,
                    now: now,
                  ),
                );
          if (changed != null) {
            for (final id in changed.ids) {
              await _notificationClient.discardShown(id);
            }
          }

          final nextNotifyAt = await _notificationClient
              .registerMemNotifications(memEntityV2.toDomain());

          return (
            (
              savedMemItems,
              savedMemNotifications,
              savedTarget,
              savedMemPrePosts,
              memEntityV2
            ),
            nextNotifyAt
          );
        },
        {
          "mem": mem,
          "memItemList": memItemList,
          "memNotificationList": memNotificationList,
          "target": target,
          "memPrePosts": memPrePosts,
          "rates": rates,
        },
      );

  Future<MemEntity> archive(MemEntity memEntity) => v(
        () async {
          final archived = await _memService.archive(memEntity);

          _notificationClient.cancelMemNotifications(archived.id);

          return archived;
        },
        {
          'memEntity': memEntity,
        },
      );

  Future<MemEntity> unarchive(MemEntity memEntity) => v(
        () async {
          final unarchived = await _memService.unarchive(memEntity);

          _notificationClient.registerMemNotifications(unarchived.toDomain());

          return unarchived;
        },
        {
          'memEntity': memEntity,
        },
      );

  Future<MemEntity> done(int memId) => v(
        () async {
          final doneMem = await _memService.doneByMemId(memId);

          await _notificationClient.cancelMemNotifications(doneMem.id);

          return doneMem;
        },
        {
          'memId': memId,
        },
      );

  Future<MemEntity> undone(int memId) => v(
        () async {
          final undoneMem = await _memService.undoneByMemId(memId);

          await _notificationClient
              .registerMemNotifications(undoneMem.toDomain());

          return undoneMem;
        },
        {
          'memId': memId,
        },
      );

  Future<bool> remove(int memId) => v(
        () async {
          final removeSuccess = await _memService.remove(memId);

          if (removeSuccess) {
            _notificationClient.cancelMemNotifications(memId);
          }

          return removeSuccess;
        },
        {
          "memId": memId,
        },
      );

  MemClient._(
    this._memService,
    this._notificationClient,
  );

  static MemClient? _instance;

  factory MemClient({
    MemClient? mock,
    MemService? memService,
    NotificationClient? notificationClient,
  }) =>
      v(
        () => _instance ??= mock ??
            MemClient._(
              memService ?? MemService(),
              notificationClient ?? NotificationClient(),
            ),
      );

  static void resetSingleton() => v(
        () {
          NotificationClient.resetSingleton();
          _instance = null;
        },
        {
          '_instance': _instance,
        },
      );
}
