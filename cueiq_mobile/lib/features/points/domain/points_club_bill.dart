/// The actual club/table bill is separate from the Points Mode T account.
class PointsClubBillInput {
  const PointsClubBillInput({
    required this.currencyCode,
    required this.billMinorUnits,
    required this.playerMoneyBalances,
  });

  final String currencyCode;
  final int billMinorUnits;

  /// Active players only, in [currencyCode]. Positive and negative values are
  /// monetary balances already calculated using each frame's historical rate.
  final Map<String, int> playerMoneyBalances;
}

sealed class PointsClubBillAllocation {
  const PointsClubBillAllocation();

  Map<String, Object?> toJson();

  factory PointsClubBillAllocation.fromJson(Map<String, Object?> json) =>
      switch (json['status']) {
        'complete' => PointsClubBillAllocationComplete.fromJson(json),
        'pending' => PointsClubBillAllocationPending.fromJson(json),
        _ => throw const FormatException(
          'Invalid Points Mode bill allocation.',
        ),
      };
}

class PointsClubBillAllocationPending extends PointsClubBillAllocation {
  const PointsClubBillAllocationPending(this.reason);
  final String reason;

  @override
  Map<String, Object?> toJson() => {'status': 'pending', 'reason': reason};

  factory PointsClubBillAllocationPending.fromJson(Map<String, Object?> json) =>
      PointsClubBillAllocationPending(json['reason']! as String);
}

class PointsClubBillPlayerAllocation {
  const PointsClubBillPlayerAllocation({
    required this.originalDeficit,
    required this.creditOffset,
    required this.discount,
    required this.shortfall,
    required this.amountDue,
  });

  final int originalDeficit;
  final int creditOffset;
  final int discount;
  final int shortfall;
  final int amountDue;

  Map<String, Object?> toJson() => {
    'originalDeficit': originalDeficit,
    'creditOffset': creditOffset,
    'discount': discount,
    'shortfall': shortfall,
    'amountDue': amountDue,
  };

  factory PointsClubBillPlayerAllocation.fromJson(Map<String, Object?> json) =>
      PointsClubBillPlayerAllocation(
        originalDeficit: json['originalDeficit']! as int,
        creditOffset: json['creditOffset']! as int,
        discount: json['discount']! as int,
        shortfall: json['shortfall']! as int,
        amountDue: json['amountDue']! as int,
      );
}

class PointsClubBillAllocationComplete extends PointsClubBillAllocation {
  const PointsClubBillAllocationComplete({
    required this.currencyCode,
    required this.amountDueByPlayer,
    required this.playerDetails,
    required this.totalDeficits,
    required this.creditsApplied,
    required this.totalDiscount,
    required this.totalShortfall,
    required this.billMinorUnits,
  });

  final String currencyCode;
  final Map<String, int> amountDueByPlayer;
  final Map<String, PointsClubBillPlayerAllocation> playerDetails;
  final int totalDeficits;
  final int creditsApplied;
  final int totalDiscount;
  final int totalShortfall;
  final int billMinorUnits;

  /// Only rows with a positive final amount are actual payable participants.
  Map<String, int> get payableByPlayer => Map.unmodifiable({
    for (final entry in amountDueByPlayer.entries)
      if (entry.value > 0) entry.key: entry.value,
  });

  @override
  Map<String, Object?> toJson() => {
    'status': 'complete',
    'currencyCode': currencyCode,
    'amountDueByPlayer': amountDueByPlayer,
    'playerDetails': {
      for (final entry in playerDetails.entries)
        entry.key: entry.value.toJson(),
    },
    'totalDeficits': totalDeficits,
    'creditsApplied': creditsApplied,
    'totalDiscount': totalDiscount,
    'totalShortfall': totalShortfall,
    'billMinorUnits': billMinorUnits,
  };

  factory PointsClubBillAllocationComplete.fromJson(
    Map<String, Object?> json,
  ) => PointsClubBillAllocationComplete(
    currencyCode: json['currencyCode']! as String,
    amountDueByPlayer: _intMap(json['amountDueByPlayer']),
    playerDetails: _detailMap(json['playerDetails']),
    totalDeficits: json['totalDeficits']! as int,
    creditsApplied: json['creditsApplied']! as int,
    totalDiscount: json['totalDiscount']! as int,
    totalShortfall: json['totalShortfall']! as int,
    billMinorUnits: json['billMinorUnits']! as int,
  );
}

abstract interface class PointsClubBillDiscountPolicy {
  PointsClubBillAllocation allocate(PointsClubBillInput input);
}

/// Allocates only existing negative monetary liabilities to the actual bill.
/// When the liability pool exceeds the bill, surplus is shared equally among
/// debtors and capped at each original deficit, with deterministic
/// redistribution. A bill shortfall is disclosed but never charged to positive
/// or zero-balance players.
class PointsClubBillAllocator implements PointsClubBillDiscountPolicy {
  const PointsClubBillAllocator();

  @override
  PointsClubBillAllocation allocate(PointsClubBillInput input) {
    if (input.currencyCode.trim().length != 3 || input.billMinorUnits < 0) {
      return const PointsClubBillAllocationPending(
        'A valid currency and non-negative final bill are required.',
      );
    }
    final deficits = <String, int>{
      for (final entry in input.playerMoneyBalances.entries)
        if (entry.value < 0) entry.key: -entry.value,
    };
    final totalDeficits = deficits.values.fold<int>(0, (a, b) => a + b);
    if (deficits.isEmpty) {
      if (input.billMinorUnits > 0) {
        return const PointsClubBillAllocationPending(
          'Club-bill invariant violation: a positive bill has no eligible negative-balance player.',
        );
      }
      return PointsClubBillAllocationComplete(
        currencyCode: input.currencyCode.toUpperCase(),
        amountDueByPlayer: const {},
        playerDetails: const {},
        totalDeficits: 0,
        creditsApplied: 0,
        totalDiscount: 0,
        totalShortfall: input.billMinorUnits,
        billMinorUnits: input.billMinorUnits,
      );
    }

    final surplus = totalDeficits - input.billMinorUnits;
    final discount = surplus > 0 ? surplus : 0;
    final shortfall = surplus < 0 ? -surplus : 0;
    final discounts = _equalCappedAllocation(discount, deficits);
    final details = <String, PointsClubBillPlayerAllocation>{};
    final amounts = <String, int>{};
    for (final id in deficits.keys) {
      final saved = discounts[id] ?? 0;
      final due = deficits[id]! - saved;
      details[id] = PointsClubBillPlayerAllocation(
        originalDeficit: deficits[id]!,
        creditOffset: 0,
        discount: saved,
        shortfall: 0,
        amountDue: due,
      );
      amounts[id] = due;
    }
    final allocated = amounts.values.fold<int>(0, (a, b) => a + b);
    if (allocated + shortfall != input.billMinorUnits ||
        amounts.values.any((amount) => amount < 0)) {
      return const PointsClubBillAllocationPending(
        'The negative-balance allocation could not be reconciled.',
      );
    }
    return PointsClubBillAllocationComplete(
      currencyCode: input.currencyCode.toUpperCase(),
      amountDueByPlayer: Map.unmodifiable(amounts),
      playerDetails: Map.unmodifiable(details),
      totalDeficits: totalDeficits,
      creditsApplied: 0,
      totalDiscount: discount,
      totalShortfall: shortfall,
      billMinorUnits: input.billMinorUnits,
    );
  }

  static Map<String, int> _equalCappedAllocation(
    int amount,
    Map<String, int> caps,
  ) {
    final result = {for (final key in caps.keys) key: 0};
    var remaining = amount;
    var eligible = caps.keys.where((key) => caps[key]! > 0).toList();
    while (remaining > 0 && eligible.isNotEmpty) {
      final share = remaining ~/ eligible.length;
      final remainder = remaining % eligible.length;
      final capped = eligible
          .where((id) => caps[id]! - result[id]! < share)
          .toList();
      if (capped.isNotEmpty) {
        for (final id in capped) {
          final applied = caps[id]! - result[id]!;
          result[id] = caps[id]!;
          remaining -= applied;
        }
        eligible = eligible.where((id) => !capped.contains(id)).toList();
        continue;
      }
      for (var index = 0; index < eligible.length; index++) {
        final id = eligible[index];
        final request = share + (index < remainder ? 1 : 0);
        final applied = request.clamp(0, caps[id]! - result[id]!).toInt();
        result[id] = result[id]! + applied;
        remaining -= applied;
      }
      eligible = eligible.where((id) => result[id]! < caps[id]!).toList();
    }
    return result;
  }
}

Map<String, int> _intMap(Object? value) =>
    (value as Map).map((key, amount) => MapEntry('$key', amount as int));

Map<String, PointsClubBillPlayerAllocation> _detailMap(Object? value) =>
    (value as Map).map(
      (key, details) => MapEntry(
        '$key',
        PointsClubBillPlayerAllocation.fromJson(
          (details as Map).map((key, value) => MapEntry('$key', value)),
        ),
      ),
    );
