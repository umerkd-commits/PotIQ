/// How a doubles visit moves between players. The table rules do not choose this.
abstract class DoublesVisitPolicy {
  const DoublesVisitPolicy();

  /// V2 changes player after a successful pot. V1 stays with the same player.
  bool get alternateAfterPot;
}

class DoublesV1Visit extends DoublesVisitPolicy {
  const DoublesV1Visit();

  @override
  bool get alternateAfterPot => false;
}

class DoublesV2Visit extends DoublesVisitPolicy {
  const DoublesV2Visit();

  @override
  bool get alternateAfterPot => true;
}
