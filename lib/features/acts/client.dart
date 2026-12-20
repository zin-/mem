import 'package:mem/features/acts/act_service.dart';
import 'package:mem/features/acts/act_repository.dart';
import 'package:mem/features/acts/counter/act_counter.dart';
import 'package:mem/features/acts/counter/act_counter_entity.dart';
import 'package:mem/features/acts/counter/act_counter_repository.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/acts/act_query_service.dart';

class ListWithTotalPage<T> {
  final List<T> list;
  final int totalPage;

  ListWithTotalPage(this.list, this.totalPage);
}

class ActsClient {
  final ActService _actService;
  final ActRepository _actRepository;
  final ActQueryService _actQueryService;
  final NotificationClient _notificationClient;
  final MemRepository _memRepository;
  final ActCounterRepository _actCounterRepository;

  Future<ListWithTotalPage<SavedActEntityV1>> fetch(
    int? memId,
    int page,
  ) =>
      v(
        () async {
          // TODO settingsから持ってきたい https://github.com/zin-/mem/issues/318
          const limit = 50;
          final offset = (page - 1) * limit;

          final actListWithTotalCount = await _actQueryService.fetchPaging(
            memId,
            offset,
            limit,
          );

          return ListWithTotalPage(
            actListWithTotalCount.list
                .map((e) => SavedActEntityV1.fromEntityV2(e))
                .toList(),
            (actListWithTotalCount.totalCount / limit).ceil(),
          );
        },
        {
          "memId": memId,
          "page": page,
        },
      );

  Future<SavedActEntityV1> start(
    int memId,
    DateAndTime when,
  ) =>
      v(
        () async {
          final startedAct = await _actService.start(memId, when);

          _notificationClient.startActNotifications(memId);
          await _replaceActCounter(memId, when);

          return SavedActEntityV1.fromEntityV2(startedAct);
        },
        {
          "memId": memId,
          "when": when,
        },
      );

  Future<SavedActEntityV1> resume(
    int memId,
    DateAndTime when,
  ) =>
      v(
        () async {
          final resumedAct = await _actService.resume(memId, when);

          _notificationClient.startActNotifications(memId);
          await _replaceActCounter(memId, when);

          return SavedActEntityV1.fromEntityV2(resumedAct);
        },
        {
          "memId": memId,
          "when": when,
        },
      );

  Future<SavedActEntityV1> edit(
    SavedActEntityV1 savedAct,
  ) =>
      i(
        () async {
          final replaced = await _actService.edit(savedAct.toEntityV2());

          if (replaced.toDomain().isActive) {
            _notificationClient.startActNotifications(replaced.memId!);
          } else {
            _notificationClient.cancelActNotification(replaced.memId!);
          }
          await _registerMemNotificationsByMemId(replaced.memId!);
          await _replaceActCounter(replaced.memId!, DateAndTime.now());

          return SavedActEntityV1.fromEntityV2(replaced);
        },
        {
          "savedAct": savedAct,
        },
      );

  Future<Iterable<SavedActEntityV1>> pause(
    int memId,
    DateAndTime when,
  ) =>
      i(
        () async {
          final updatedList = await _actService.pause(memId, when);

          await _notificationClient.pauseActNotification(memId);
          await _replaceActCounter(memId, when);

          return updatedList
              .map((e) => SavedActEntityV1.fromEntityV2(e))
              .toList();
        },
        {
          "memId": memId,
          "when": when,
        },
      );

  Future<SavedActEntityV1> finish(
    int memId,
    DateAndTime when,
  ) =>
      v(
        () async {
          final finished = await _actService.finish(memId, when);

          await _refreshMemNotifications(memId);
          await _replaceActCounter(memId, when);

          return SavedActEntityV1.fromEntityV2(finished);
        },
        {
          "memId": memId,
          "when": when,
        },
      );

  Future<SavedActEntityV1> skip(
    int memId,
    DateAndTime when,
  ) =>
      v(
        () async {
          final skipped = await _actService.skip(memId, when);

          await _refreshMemNotifications(memId);
          await _replaceActCounter(memId, when);

          return SavedActEntityV1.fromEntityV2(skipped);
        },
        {
          "memId": memId,
          "when": when,
        },
      );

  Future<List<ActEntity>> unpause(int memId) => v(
        () async {
          final unpausedActEntities =
              await _actRepository.wastePausedAct(memId);

          _notificationClient.cancelActNotification(memId);
          await _replaceActCounter(memId, DateAndTime.now());

          return unpausedActEntities;
        },
        {
          "memId": memId,
        },
      );

  Future<ActEntity> delete(int actId) => i(
        () async {
          final deleted =
              await _actRepository.waste(id: actId).then((v) => v.single);

          _notificationClient.cancelActNotification(deleted.memId!);
          await _registerMemNotificationsByMemId(deleted.memId!);
          await _replaceActCounter(deleted.memId!, DateAndTime.now());

          return deleted;
        },
        {
          "actId": actId,
        },
      );

  Future<void> _refreshMemNotifications(int memId) async {
    await _notificationClient.cancelMemNotifications(memId);
    await _registerMemNotificationsByMemId(memId);
    await _notificationClient.setNotificationAfterInactivity();
  }

  Future<void> _replaceActCounter(int memId, DateAndTime when) async {
    await _actCounterRepository.replace(
      ActCounterEntity.from(
        await _memRepository
            .shipById(memId)
            .then((entity) => entity.toDomain()),
        await _actQueryService.fetchByMemIds(
          {memId},
          ActCounter.period(when),
        ),
      ),
    );
  }

  Future<void> _registerMemNotificationsByMemId(int memId) async {
    final mem = await _memRepository
        .shipById(memId)
        .then((entity) => entity.toDomain());
    await _notificationClient.registerMemNotifications(mem);
  }

  ActsClient._(
    this._actService,
    this._actRepository,
    this._actQueryService,
    this._notificationClient,
    this._memRepository,
    this._actCounterRepository,
  );

  static ActsClient? _instance;

  factory ActsClient({
    ActService? actService,
    ActRepository? actRepository,
    ActQueryService? actQueryService,
    NotificationClient? notificationClient,
    MemRepository? memRepository,
    ActCounterRepository? actCounterRepository,
  }) =>
      _instance ??= ActsClient._(
        actService ?? ActService(),
        actRepository ?? ActRepository(),
        actQueryService ?? ActQueryService(),
        notificationClient ?? NotificationClient(),
        memRepository ?? MemRepository(),
        actCounterRepository ?? ActCounterRepository(),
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
