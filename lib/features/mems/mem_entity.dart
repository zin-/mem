import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_period_db.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/lazy.dart';
import 'package:mem/framework/repository/entity.dart';
import 'package:mem/framework/view/identifiable.dart';

class MemEntity implements Entity<int>, Identifiable<int> {
  final String name;
  final DateTime? doneAt;
  final DateAndTimePeriod? period;
  final List<MemItemEntity>? items;
  final Target? target;
  final Iterable<Rate> rates;
  final Routine? routine;
  final Iterable<Reminder> reminders;
  final List<MemNotificationEntity>? repeatedNotifications;
  final List<MemPrePostEntity>? memPrePosts;
  final Act? latestAct;
  final Act? scheduleAnchorAct;

  // parentMemId が null でも、未取得と「親なし」を区別する
  final bool parentsLoaded;
  final int? parentMemId;
  final List<int> childMemIds;

  final Lazy<MemDueAt?> dueAt;

  @override
  final int id;
  @override
  final DateTime createdAt;
  @override
  final DateTime? updatedAt;
  @override
  final DateTime? archivedAt;

  bool get isArchived => archivedAt != null;

  MemDueAt? get computedDueAt {
    final held = dueAt;
    if (held is Computed<MemDueAt?>) return held.value;
    return null;
  }

  MemEntity(
    this.id,
    this.name,
    this.doneAt,
    this.period,
    this.items,
    this.createdAt,
    this.updatedAt,
    this.archivedAt, {
    required this.target,
    this.rates = const <Rate>[],
    this.routine,
    this.reminders = const <Reminder>[],
    this.repeatedNotifications,
    this.memPrePosts,
    this.latestAct,
    this.scheduleAnchorAct,
    this.parentsLoaded = false,
    this.parentMemId,
    this.childMemIds = const [],
    this.dueAt = const Lazy<MemDueAt?>.uncomputed(),
  });

  Mem toDomain() => Mem(
        id,
        name,
        doneAt,
        period,
        latestAct: latestAct,
        scheduleAnchorAct: scheduleAnchorAct,
      );

  MemDueAt? dueAtFor(
    DateTime startOfToday, {
    required int periodCount,
  }) =>
      toDomain().dueAt(
        startOfToday,
        _repeatedNotifications(),
        target: target,
        rates: rates,
        periodCount: periodCount,
        routine: routine,
      );

  MemEntity withDueAt(
    DateTime startOfToday, {
    required int periodCount,
  }) {
    if (dueAt.isComputed) return this;
    // 未取得の null を空として計算すると、通知なしになる
    if (repeatedNotifications == null) return this;
    return updatedWith(
      dueAt: () => Lazy.of(
        dueAtFor(startOfToday, periodCount: periodCount),
      ),
    );
  }

  DateAndTime? memListSectionDate(DateTime startOfToday) =>
      computedDueAt?.sectionDate(startOfToday, _repeatedNotifications());

  Iterable<MemNotification>? _repeatedNotifications() =>
      repeatedNotifications?.map((notification) => notification.toDomain());

  // rates が空のときは旧 target を 1 件の Rate として出す
  Iterable<Rate> get progressRates {
    if (rates.isNotEmpty) return rates;
    final legacy = target;
    if (legacy == null) return const [];
    final rate = Rate.ofTarget(legacy);
    if (rate == null) return const [];
    return [rate];
  }

  Act? get resolvedScheduleAnchor => scheduleAnchorForNotifications(
        latestAct: latestAct,
        scheduleAnchorAct: scheduleAnchorAct,
      );

  MemEntity updatedWith({
    Mem Function(Mem mem)? update,
    List<MemItemEntity>? Function()? items,
    Target? Function()? target,
    Iterable<Rate> Function()? rates,
    Routine? Function()? routine,
    Iterable<Reminder> Function()? reminders,
    List<MemNotificationEntity>? Function()? repeatedNotifications,
    List<MemPrePostEntity>? Function()? memPrePosts,
    Act? Function()? latestAct,
    Act? Function()? scheduleAnchorAct,
    DateTime? Function()? updatedAt,
    DateTime? Function()? archivedAt,
    bool Function()? parentsLoaded,
    int? Function()? parentMemId,
    List<int> Function()? childMemIds,
    Lazy<MemDueAt?> Function()? dueAt,
  }) {
    final updated = update == null ? toDomain() : update(toDomain());
    return MemEntity(
      id,
      updated.name,
      updated.doneAt,
      updated.period,
      items == null ? this.items : items(),
      createdAt,
      updatedAt == null ? this.updatedAt : updatedAt(),
      archivedAt == null ? this.archivedAt : archivedAt(),
      target: target == null ? this.target : target(),
      rates: rates == null ? this.rates : rates(),
      routine: routine == null ? this.routine : routine(),
      reminders: reminders == null ? this.reminders : reminders(),
      repeatedNotifications: repeatedNotifications == null
          ? this.repeatedNotifications
          : repeatedNotifications(),
      memPrePosts: memPrePosts == null ? this.memPrePosts : memPrePosts(),
      latestAct: latestAct == null ? this.latestAct : latestAct(),
      scheduleAnchorAct: scheduleAnchorAct == null
          ? this.scheduleAnchorAct
          : scheduleAnchorAct(),
      parentsLoaded:
          parentsLoaded == null ? this.parentsLoaded : parentsLoaded(),
      parentMemId: parentMemId == null ? this.parentMemId : parentMemId(),
      childMemIds: childMemIds == null ? this.childMemIds : childMemIds(),
      dueAt: dueAt == null ? this.dueAt : dueAt(),
    );
  }

  factory MemEntity.fromTuple(
    dynamic row, {
    Map<String, dynamic> children = const {},
  }) {
    final memItemsRaw = children['mem_items'];
    final memItems = memItemsRaw == null
        ? null
        : List<MemItemEntity>.from(memItemsRaw as List);
    final notifRaw = children['mem_repeated_notifications'];
    final repeatedNotifications = notifRaw == null
        ? null
        : List<MemNotificationEntity>.from(notifRaw as List);
    final relRaw = children['mem_preposts'];
    final memPrePosts =
        relRaw == null ? null : List<MemPrePostEntity>.from(relRaw as List);
    final latestActRaw = children['latest_act'];
    Act? latestAct;
    final latestList = latestActRaw as List?;
    if (latestList != null && latestList.isNotEmpty) {
      latestAct = (latestList.first as ActEntity).toDomain();
    }
    final targetRaw = children['target'];
    final target = targetRaw == null ? null : targetRaw as Target;
    final ratesRaw = children['rates'];
    final rates = ratesRaw == null
        ? const <Rate>[]
        : List<Rate>.from(ratesRaw as Iterable);
    final routine = children['routine'] as Routine?;
    final remindersRaw = children['reminders'];
    final reminders = remindersRaw == null
        ? const <Reminder>[]
        : List<Reminder>.from(remindersRaw as Iterable);

    return MemEntity(
      row.id,
      row.name,
      row.doneAt,
      periodFromDb(
        notifyOn: row.notifyOn,
        notifyAt: row.notifyAt,
        endOn: row.endOn,
        endAt: row.endAt,
      ),
      memItems,
      row.createdAt,
      row.updatedAt,
      row.archivedAt,
      target: target,
      rates: rates,
      routine: routine,
      reminders: reminders,
      repeatedNotifications: repeatedNotifications,
      memPrePosts: memPrePosts,
      latestAct: latestAct,
    );
  }
}
