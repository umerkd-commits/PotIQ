class PointsPlayerBank {
  const PointsPlayerBank({
    required this.id,
    required this.displayName,
    required this.balance,
    this.active = true,
  });
  final String id;
  final String displayName;
  final int balance;
  final bool active;
  PointsPlayerBank copy({int? balance, bool? active}) => PointsPlayerBank(
    id: id,
    displayName: displayName,
    balance: balance ?? this.balance,
    active: active ?? this.active,
  );
  Map<String, Object?> toJson() => {
    'id': id,
    'displayName': displayName,
    'balance': balance,
    'active': active,
  };
  factory PointsPlayerBank.fromJson(Map<String, Object?> json) =>
      PointsPlayerBank(
        id: json['id']! as String,
        displayName: json['displayName']! as String,
        balance: json['balance']! as int,
        active: json['active'] != false,
      );
}

class PointsFrameSettlement {
  const PointsFrameSettlement({
    required this.frameNumber,
    required this.playerOrder,
    required this.frameScores,
    required this.circularDifferences,
    required this.tDeductionPerPlayer,
    required this.playerDeductions,
    this.currencyCode = 'PKR',
    this.minorUnitsPerPoint = 0,
    this.moneyDifferences = const {},
    this.playerBalancesAfterFrame = const {},
    this.tableBalanceAfterFrame,
  });
  final int frameNumber;
  final List<String> playerOrder;
  final Map<String, int> frameScores;
  final Map<String, int> circularDifferences;
  final int tDeductionPerPlayer;
  final Map<String, int> playerDeductions;
  final String currencyCode;

  /// Monetary value in minor currency units for each point of circular difference.
  final int minorUnitsPerPoint;
  final Map<String, int> moneyDifferences;
  final Map<String, int> playerBalancesAfterFrame;
  final int? tableBalanceAfterFrame;
  Map<String, Object?> toJson() => {
    'frameNumber': frameNumber,
    'playerOrder': playerOrder,
    'frameScores': frameScores,
    'circularDifferences': circularDifferences,
    'tDeductionPerPlayer': tDeductionPerPlayer,
    'playerDeductions': playerDeductions,
    'currencyCode': currencyCode,
    'minorUnitsPerPoint': minorUnitsPerPoint,
    'moneyDifferences': moneyDifferences,
    'playerBalancesAfterFrame': playerBalancesAfterFrame,
    'tableBalanceAfterFrame': tableBalanceAfterFrame,
  };
  factory PointsFrameSettlement.fromJson(Map<String, Object?> json) =>
      PointsFrameSettlement(
        frameNumber: json['frameNumber']! as int,
        playerOrder: [
          for (final id in json['playerOrder']! as List) id as String,
        ],
        frameScores: _intMap(json['frameScores']),
        circularDifferences: _intMap(json['circularDifferences']),
        tDeductionPerPlayer: json['tDeductionPerPlayer']! as int,
        playerDeductions: _intMap(json['playerDeductions']),
        currencyCode: json['currencyCode'] as String? ?? 'PKR',
        minorUnitsPerPoint: json['minorUnitsPerPoint'] as int? ?? 0,
        moneyDifferences: _intMap(json['moneyDifferences']),
        playerBalancesAfterFrame: json['playerBalancesAfterFrame'] == null
            ? const {}
            : _intMap(json['playerBalancesAfterFrame']),
        tableBalanceAfterFrame: json['tableBalanceAfterFrame'] as int?,
      );
}

class PointsSettlementState {
  const PointsSettlementState({
    required this.activePlayers,
    required this.tableBalance,
    required this.nextFrameNumber,
    required this.history,
    this.unallocatedTransfersBalance = 0,
    this.externalSettlementsBalance = 0,
  });
  final List<PointsPlayerBank> activePlayers;
  final int tableBalance;
  final int nextFrameNumber;
  final List<PointsFrameSettlement> history;

  /// Legacy snapshot field retained for local-save compatibility. Current
  /// Points Mode rules never write foul or replay deductions here.
  final int unallocatedTransfersBalance;

  /// Point-bank units moved out when a player settles and leaves the match.
  final int externalSettlementsBalance;
  Map<String, Object?> toJson() => {
    'players': [for (final player in activePlayers) player.toJson()],
    'tableBalance': tableBalance,
    'nextFrameNumber': nextFrameNumber,
    'history': [for (final frame in history) frame.toJson()],
    'unallocatedTransfersBalance': unallocatedTransfersBalance,
    'externalSettlementsBalance': externalSettlementsBalance,
  };
  factory PointsSettlementState.fromJson(Map<String, Object?> json) {
    final players = [
      for (final player in json['players']! as List)
        PointsPlayerBank.fromJson(_objectMap(player)),
    ];
    final state = PointsSettlementState(
      activePlayers: List.unmodifiable(players),
      tableBalance: json['tableBalance']! as int,
      nextFrameNumber: json['nextFrameNumber']! as int,
      history: List.unmodifiable([
        for (final frame in json['history']! as List)
          PointsFrameSettlement.fromJson(_objectMap(frame)),
      ]),
      unallocatedTransfersBalance:
          json['unallocatedTransfersBalance'] as int? ?? 0,
      externalSettlementsBalance:
          json['externalSettlementsBalance'] as int? ?? 0,
    );
    if (players.isEmpty ||
        players.length > 12 ||
        players.map((p) => p.id).toSet().length != players.length ||
        state.combinedBalance != 0) {
      throw const FormatException('Saved Points Mode balances are invalid.');
    }
    return state;
  }
  int get combinedBalance =>
      tableBalance +
      activePlayers.fold<int>(0, (sum, player) => sum + player.balance) +
      unallocatedTransfersBalance +
      externalSettlementsBalance;
  Map<String, Map<String, int>> get monetaryTotalsByCurrency {
    final totals = <String, Map<String, int>>{};
    for (final frame in history) {
      final currencyTotals = totals.putIfAbsent(
        frame.currencyCode,
        () => <String, int>{},
      );
      for (final entry in frame.moneyDifferences.entries) {
        currencyTotals.update(
          entry.key,
          (value) => value + entry.value,
          ifAbsent: () => entry.value,
        );
      }
    }
    return {
      for (final entry in totals.entries)
        entry.key: Map.unmodifiable(entry.value),
    };
  }

  factory PointsSettlementState.start({
    required List<PointsPlayerBank> players,
    int tableBalance = 0,
  }) {
    if (players.isEmpty ||
        players.length > 12 ||
        players.map((p) => p.id).toSet().length != players.length) {
      throw ArgumentError(
        'Points Mode requires 1–12 uniquely identified players.',
      );
    }
    final state = PointsSettlementState(
      activePlayers: List.unmodifiable(players),
      tableBalance: tableBalance,
      nextFrameNumber: 1,
      history: const [],
    );
    if (state.combinedBalance != 0) {
      throw ArgumentError('Starting player and T balances must sum to zero.');
    }
    return state;
  }
}

/// Read-only calculation for the current or a stored frame's circular
/// settlement. [previousPlayerOrder] supplies deterministic tie ordering.
class PointsFrameCalculation {
  const PointsFrameCalculation({
    required this.playerOrder,
    required this.circularDifferences,
    required this.playerSettlement,
    required this.tableCredit,
  });

  final List<String> playerOrder;
  final Map<String, int> circularDifferences;
  final Map<String, int> playerSettlement;
  final int tableCredit;

  factory PointsFrameCalculation.calculate({
    required List<String> previousPlayerOrder,
    required Map<String, int> frameScores,
    required int tDeductionPerPlayer,
  }) {
    final order = [...previousPlayerOrder]
      ..sort((a, b) {
        final score = frameScores[b]!.compareTo(frameScores[a]!);
        return score != 0
            ? score
            : previousPlayerOrder
                  .indexOf(a)
                  .compareTo(previousPlayerOrder.indexOf(b));
      });
    final differences = <String, int>{};
    final settlement = <String, int>{};
    for (var index = 0; index < order.length; index++) {
      final playerId = order[index];
      final nextId = order[(index + 1) % order.length];
      final difference = frameScores[playerId]! - frameScores[nextId]!;
      differences[playerId] = difference;
      settlement[playerId] = difference - tDeductionPerPlayer;
    }
    return PointsFrameCalculation(
      playerOrder: List.unmodifiable(order),
      circularDifferences: Map.unmodifiable(differences),
      playerSettlement: Map.unmodifiable(settlement),
      tableCredit: tDeductionPerPlayer * order.length,
    );
  }
}

Map<String, Object?> _objectMap(Object? value) =>
    (value as Map).map((key, value) => MapEntry('$key', value));
Map<String, int> _intMap(Object? value) =>
    (value as Map).map((key, value) => MapEntry('$key', value as int));

sealed class PointsSettlementResult {
  const PointsSettlementResult();
}

class PointsSettlementAccepted extends PointsSettlementResult {
  const PointsSettlementAccepted(this.state);
  final PointsSettlementState state;
}

class PointsSettlementRejected extends PointsSettlementResult {
  const PointsSettlementRejected(this.reason);
  final String reason;
}

class PointsSettlementEngine {
  const PointsSettlementEngine._();
  static PointsSettlementResult settleFrame(
    PointsSettlementState state, {
    required Map<String, int> frameScores,
    required int tDeductionPerPlayer,
    String currencyCode = 'PKR',
    int minorUnitsPerPoint = 0,
  }) {
    final ids = state.activePlayers.map((p) => p.id).toSet();
    final normalizedCurrency = currencyCode.trim().toUpperCase();
    final lockedCurrency = state.history.isEmpty
        ? normalizedCurrency
        : state.history.first.currencyCode.toUpperCase();
    if (frameScores.keys.toSet().length != ids.length ||
        !frameScores.keys.toSet().containsAll(ids)) {
      return const PointsSettlementRejected(
        'Provide a valid adjusted score for every active player.',
      );
    }
    if (tDeductionPerPlayer < 0 ||
        minorUnitsPerPoint < 0 ||
        normalizedCurrency.isEmpty ||
        normalizedCurrency != lockedCurrency) {
      return const PointsSettlementRejected(
        'The frame currency must match the currency used for this match.',
      );
    }
    final calculation = PointsFrameCalculation.calculate(
      previousPlayerOrder: state.activePlayers
          .map((player) => player.id)
          .toList(),
      frameScores: frameScores,
      tDeductionPerPlayer: tDeductionPerPlayer,
    );
    final order = calculation.playerOrder
        .map(
          (id) => state.activePlayers.firstWhere((player) => player.id == id),
        )
        .toList();
    final differences = calculation.circularDifferences;
    final deductions = {
      for (final player in order) player.id: tDeductionPerPlayer,
    };
    final players = [
      for (final player in order)
        player.copy(
          balance:
              player.balance + differences[player.id]! - tDeductionPerPlayer,
        ),
    ];
    final moneyDifferences = {
      for (final entry in differences.entries)
        entry.key: entry.value * minorUnitsPerPoint,
    };
    final tableBalanceAfterFrame = state.tableBalance + calculation.tableCredit;
    final next = PointsSettlementState(
      activePlayers: List.unmodifiable(players),
      tableBalance: tableBalanceAfterFrame,
      nextFrameNumber: state.nextFrameNumber + 1,
      history: List.unmodifiable([
        ...state.history,
        PointsFrameSettlement(
          frameNumber: state.nextFrameNumber,
          playerOrder: calculation.playerOrder,
          frameScores: Map.unmodifiable(frameScores),
          circularDifferences: Map.unmodifiable(differences),
          tDeductionPerPlayer: tDeductionPerPlayer,
          playerDeductions: Map.unmodifiable(deductions),
          currencyCode: normalizedCurrency,
          minorUnitsPerPoint: minorUnitsPerPoint,
          moneyDifferences: Map.unmodifiable(moneyDifferences),
          playerBalancesAfterFrame: Map.unmodifiable({
            for (final player in players) player.id: player.balance,
          }),
          tableBalanceAfterFrame: tableBalanceAfterFrame,
        ),
      ]),
      unallocatedTransfersBalance: state.unallocatedTransfersBalance,
      externalSettlementsBalance: state.externalSettlementsBalance,
    );
    if (next.combinedBalance != state.combinedBalance) {
      return const PointsSettlementRejected(
        'Settlement did not preserve the combined balance.',
      );
    }
    return PointsSettlementAccepted(next);
  }

  static PointsSettlementResult joinPlayer(
    PointsSettlementState state,
    PointsPlayerBank player,
  ) {
    if (state.activePlayers.length >= 12 ||
        player.id.trim().isEmpty ||
        state.activePlayers.any((existing) => existing.id == player.id) ||
        player.balance != 0) {
      return const PointsSettlementRejected(
        'A joining player must be new, start at zero, and fit within the 12-player limit.',
      );
    }
    return PointsSettlementAccepted(
      PointsSettlementState(
        activePlayers: List.unmodifiable([...state.activePlayers, player]),
        tableBalance: state.tableBalance,
        nextFrameNumber: state.nextFrameNumber,
        history: state.history,
        unallocatedTransfersBalance: state.unallocatedTransfersBalance,
        externalSettlementsBalance: state.externalSettlementsBalance,
      ),
    );
  }

  static PointsSettlementResult departPlayer(
    PointsSettlementState state, {
    required String playerId,
  }) {
    if (state.activePlayers.length <= 1) {
      return const PointsSettlementRejected(
        'At least one active player must remain.',
      );
    }
    final player = state.activePlayers
        .where((p) => p.id == playerId)
        .firstOrNull;
    if (player == null) {
      return const PointsSettlementRejected('The player is not active.');
    }
    final next = PointsSettlementState(
      activePlayers: List.unmodifiable(
        state.activePlayers.where((p) => p.id != playerId),
      ),
      tableBalance: state.tableBalance,
      nextFrameNumber: state.nextFrameNumber,
      history: state.history,
      unallocatedTransfersBalance: state.unallocatedTransfersBalance,
      externalSettlementsBalance:
          state.externalSettlementsBalance + player.balance,
    );
    return next.combinedBalance == state.combinedBalance
        ? PointsSettlementAccepted(next)
        : const PointsSettlementRejected(
            'Departure did not preserve the combined balance.',
          );
  }
}
