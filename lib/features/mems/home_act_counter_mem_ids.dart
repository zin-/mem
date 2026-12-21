const homeActCounterMemIdSeparator = ',';

class HomeActCounterMemIds {
  final Set<int> _ids;

  HomeActCounterMemIds._(this._ids);

  static HomeActCounterMemIds of(String? serialized) {
    if (serialized == null || serialized.isEmpty) {
      return HomeActCounterMemIds._({});
    }
    return HomeActCounterMemIds._(
      serialized.split(homeActCounterMemIdSeparator).map(int.parse).toSet(),
    );
  }

  bool shows(int memId) => _ids.contains(memId);

  HomeActCounterMemIds shown(int memId, bool value) {
    final next = {..._ids};
    if (value) {
      next.add(memId);
    } else {
      next.remove(memId);
    }
    return HomeActCounterMemIds._(next);
  }

  String get serialized =>
      (_ids.toList()..sort()).join(homeActCounterMemIdSeparator);
}
