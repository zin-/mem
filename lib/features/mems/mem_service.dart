import 'package:collection/collection.dart';
import 'package:mem/features/acts/act_repository.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_entity.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_items/mem_item.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';

class MemService {
  final MemRepository _memRepository;
  final TargetRepository _targetRepository;
  final ActRepository _actRepository;

  Future<
      (
        List<MemItemEntityV1>,
        List<MemNotificationEntity>?,
        TargetEntityV1?,
        List<MemPrePostEntityV1>?,
        MemEntity,
      )> save(
    (
      MemViewData,
      List<MemItemEntityV1>,
      List<MemNotificationEntityV1>?,
      TargetEntityV1?,
      List<MemPrePostEntityV1>?,
    ) memDetail, {
    bool undo = false,
    Iterable<Rate>? rates,
    Routine? Function()? routine,
  }) =>
      i(
        () async {
          final mem = memDetail.$1;

          MemEntity? existing;
          if (mem.isSaved && !undo) {
            existing = await _memRepository.shipById(
              mem.id,
              loadLatestAct: true,
            );
          }

          final memNotifications = memDetail.$3;
          final replacingNotifications = <MemNotificationEntity>[];
          final receivingNotifications = <MemNotification>[];
          if (memNotifications != null) {
            for (final notification in memNotifications
                .where((e) => !e.value.isRepeatByDayOfWeek())) {
              if (!notification.value.isEnabled()) continue;
              if (notification is SavedMemNotificationEntityV1 && !undo) {
                replacingNotifications.add(
                  notification
                      .updatedWith(
                        (v) => MemNotification.by(
                          mem.isSaved ? mem.id : v.memId,
                          v.type,
                          v.time,
                          v.message,
                        ),
                      )
                      .toEntity(),
                );
              } else {
                receivingNotifications.add(
                  MemNotification.by(
                    mem.isSaved ? mem.id : notification.value.memId,
                    notification.value.type,
                    notification.value.time,
                    notification.value.message,
                  ),
                );
              }
            }
            for (final entry in memNotifications
                .where((e) => e.value.isRepeatByDayOfWeek())
                .groupListsBy((e) => e.value.time)
                .entries) {
              final dayOfWeek = entry.value.single.value;
              receivingNotifications.add(
                MemNotification.by(
                  mem.isSaved ? mem.id : dayOfWeek.memId,
                  dayOfWeek.type,
                  dayOfWeek.time,
                  dayOfWeek.message,
                ),
              );
            }
          }

          final MemEntity savedMemEntity;
          if (mem.isSaved && !undo) {
            final replacing = <MemItemEntity>[];
            final receiving = <MemItem>[];
            for (final item in memDetail.$2) {
              if (item is SavedMemItemEntityV1) {
                replacing.add(
                  (item.copiedWith(memId: () => mem.id) as SavedMemItemEntityV1)
                      .toEntityV2(),
                );
              } else {
                receiving.add(
                  item.copiedWith(memId: () => mem.id).toDomain(),
                );
              }
            }
            final entity = mem.toEntity(
              createdAt: existing!.createdAt,
              updatedAt: DateTime.now(),
              archivedAt: existing.archivedAt,
            );
            savedMemEntity = await _memRepository.replace(
              entity.updatedWith(
                items: replacing.isEmpty ? null : () => replacing,
                repeatedNotifications: memNotifications == null
                    ? null
                    : () => replacingNotifications,
              ),
              receivingItems: receiving,
              receivingNotifications: receivingNotifications,
            );
          } else {
            savedMemEntity = await _memRepository.receive(
              mem.value,
              items: [
                for (final item in memDetail.$2) item.toDomain(),
              ],
              repeatedNotifications: [
                ...replacingNotifications.map((e) => e.toDomain()),
                ...receivingNotifications,
              ],
            );
          }

          SavedTargetEntityV1? savedTarget;
          final target = memDetail.$4;
          if (target == null || target.value.value == 0) {
            await _targetRepository.waste(memId: savedMemEntity.id);
          } else if (target is SavedTargetEntityV1) {
            savedTarget = await _targetRepository
                .replace(target.toEntityV2())
                .then((v) => SavedTargetEntityV1.fromEntityV2(v));
          } else {
            savedTarget = await _targetRepository
                .receive(
                  target
                      .updatedWith(
                        (v) => Target(
                          memId: savedMemEntity.id,
                          targetType: v.targetType,
                          targetUnit: v.targetUnit,
                          value: v.value,
                          period: v.period,
                          secondsAfterLastAct: v.secondsAfterLastAct,
                        ),
                      )
                      .value,
                )
                .then((v) => SavedTargetEntityV1.fromEntityV2(v));
          }

          final savedRates = rates ?? existing?.rates ?? const <Rate>[];
          if (rates != null) {
            await _memRepository.replaceRates(
              savedMemEntity.id,
              rates: rates,
            );
          }

          // 渡さない保存は今の行を残す。null を返す関数は行を消す
          final savedRoutine = routine == null ? existing?.routine : routine();
          if (routine != null) {
            await _memRepository.replaceRoutine(
              savedMemEntity.id,
              routine: savedRoutine,
            );
          }

          final memPrePosts = memDetail.$5;
          final returnMemPrePosts =
              List<SavedMemPrePostEntityV1?>.empty(growable: true);
          if (memPrePosts != null) {
            if (memPrePosts.isEmpty) {
              await _memRepository.wastePrePosts(
                sourceMemId: savedMemEntity.id,
              );
            } else {
              final saved = await Future.wait(memPrePosts
                  .map((e) => e.updatedWith(
                        (v) => v.withSourceMemId(savedMemEntity.id),
                      ))
                  .map((e) async {
                if (e is SavedMemPrePostEntityV1 && !undo) {
                  return await _memRepository.replacePrePost(e.toEntityV2());
                } else {
                  return await _memRepository.receivePrePost(e.value);
                }
              }));
              returnMemPrePosts.addAll(
                  saved.map((e) => SavedMemPrePostEntityV1.fromEntityV2(e)));
            }
          }

          if (savedMemEntity.doneAt != null) {
            await _actRepository.wastePausedAct(savedMemEntity.id);
          }

          final resultMem = savedMemEntity.updatedWith(
            target: () => savedTarget?.value,
            rates: () => savedRates,
            routine: () => savedRoutine,
          );

          return (
            (savedMemEntity.items ?? const <MemItemEntity>[])
                .map((e) => SavedMemItemEntityV1.fromEntityV2(e))
                .toList(),
            resultMem.repeatedNotifications,
            savedTarget,
            returnMemPrePosts.nonNulls.toList(growable: false),
            resultMem,
          );
        },
        {
          'memDetail': memDetail,
          'undo': undo,
          'rates': rates,
          'routine': routine,
        },
      );

  Future<MemEntity> doneByMemId(
    int memId,
  ) =>
      i(
        () async {
          final memEntity = await _memRepository.shipById(
            memId,
            loadLatestAct: true,
          );

          final doneMem =
              memEntity.updatedWith(update: (mem) => mem.done(DateTime.now()));

          await save(
            (
              MemViewData.fromEntity(doneMem),
              [],
              null,
              null,
              null,
            ),
          );
          await _actRepository.wastePausedAct(memId);
          return await _memRepository.shipById(
            memId,
            loadLatestAct: true,
          );
        },
        {
          'memId': memId,
        },
      );

  Future<MemEntity> undoneByMemId(
    int memId,
  ) =>
      i(
        () async {
          final memEntity = await _memRepository.shipById(
            memId,
            loadLatestAct: true,
          );
          final undoneMem =
              memEntity.updatedWith(update: (mem) => mem.undone());

          await save(
            (
              MemViewData.fromEntity(undoneMem),
              [],
              null,
              null,
              null,
            ),
          );
          return await _memRepository.shipById(
            memId,
            loadLatestAct: true,
          );
        },
        {
          'memId': memId,
        },
      );

  Future<MemEntity> archive(MemEntity mem) => i(
        () async {
          // items を渡すと replace が item 行を書き換える。archive は archiveItems に任せる
          final archivedMem = await _memRepository.replace(
            mem.updatedWith(
              archivedAt: () => DateTime.now(),
              items: () => null,
            ),
          );

          await _memRepository.archiveItems(archivedMem.id);
          await _memRepository.archivePrePosts(relatedMemId: archivedMem.id);

          return await _memRepository.shipById(
            archivedMem.id,
            loadLatestAct: true,
          );
        },
        {
          'mem': mem,
        },
      );

  Future<MemEntity> unarchive(MemEntity mem) => i(
        () async {
          final unarchivedMem = await _memRepository.replace(
            mem.updatedWith(
              updatedAt: () => DateTime.now(),
              archivedAt: () => null,
              items: () => null,
            ),
          );

          await _memRepository.unarchiveItems(unarchivedMem.id);
          await _memRepository.unarchivePrePosts(
            relatedMemId: unarchivedMem.id,
          );

          return await _memRepository.shipById(
            unarchivedMem.id,
            loadLatestAct: true,
          );
        },
        {
          'mem': mem,
        },
      );

  Future<bool> remove(int memId) => v(
        () async {
          await _memRepository.waste(id: memId);

          return true;
        },
        {
          'memId': memId,
        },
      );

  MemService._(
    this._memRepository,
    this._targetRepository,
    this._actRepository,
  );

  static MemService? _instance;

  static void resetSingleton() => i(
        () {
          _instance = null;
        },
        {'_instance': _instance},
      );

  factory MemService({
    MemRepository? memRepository,
    TargetRepository? targetRepository,
    ActRepository? actRepository,
  }) =>
      i(
        () => _instance ??= MemService._(
          memRepository ?? MemRepository(),
          targetRepository ?? TargetRepository(),
          actRepository ?? ActRepository(),
        ),
      );
}
