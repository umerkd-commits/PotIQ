import 'dart:math';

/// Keeps the supplied opening roster order stable in tests that are not
/// specifically exercising randomized Points Mode seats.
class PointsKeepSeatOrderRandom implements Random {
  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;

  @override
  int nextInt(int max) => max - 1;
}

/// Makes the initial Fisher-Yates order visibly differ from the input order.
class PointsShuffleSeatRandom implements Random {
  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;

  @override
  int nextInt(int max) => 0;
}

/// Counts shuffle requests while keeping their result deterministic so tests
/// can prove a persisted match does not draw a second opening order.
class PointsCountingSeatRandom implements Random {
  int nextIntCalls = 0;

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;

  @override
  int nextInt(int max) {
    nextIntCalls++;
    return 0;
  }
}
