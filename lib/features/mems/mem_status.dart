enum MemStatus {
  notified,
  doneable,
  undoneParent;

  static MemStatus of({
    required bool isDone,
    required bool hasRepeat,
    required bool hasUndoneChildren,
  }) {
    if (hasRepeat) {
      return MemStatus.notified;
    }
    if (hasUndoneChildren && !isDone) {
      return MemStatus.undoneParent;
    }
    return MemStatus.doneable;
  }
}
