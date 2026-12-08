import 'dart:convert';

/// Transaction kinds stored in the staff advance ledger.
///
/// The ledger is append-only: a transaction is never edited or deleted, it can
/// only be voided (kept for audit, excluded from every balance).
class AdvanceType {
  AdvanceType._();

  /// Money handed to the staff member. Increases what they owe.
  static const String advance = 'advance';

  /// Amount recovered from a wage settlement for one event. Decreases the debt.
  static const String deduction = 'deduction';

  /// Authorised manual correction that increases the outstanding balance.
  static const String adjustUp = 'adjust_up';

  /// Authorised manual correction that decreases the outstanding balance.
  static const String adjustDown = 'adjust_down';

  static const List<String> all = [advance, deduction, adjustUp, adjustDown];

  static String label(String type) => switch (type) {
        advance => 'Advance given',
        deduction => 'Wage deduction',
        adjustUp => 'Adjustment (+)',
        adjustDown => 'Adjustment (−)',
        _ => type,
      };
}

class AdvancePaymentMethod {
  AdvancePaymentMethod._();
  static const List<String> all = ['Cash', 'UPI', 'Bank Transfer', 'Other'];
}

/// Rounds money to paise so repeated additions never drift (0.1 + 0.2 style).
double roundMoney(double value) => (value * 100).roundToDouble() / 100;

class AdvanceTransaction {
  final String id;

  /// Normalised phone number; identical to the master staff directory key.
  final String staffKey;
  final String staffName;
  final String type;

  /// Always positive. The sign comes from [type] via [signedAmount].
  final double amount;
  final DateTime date;
  final String method;
  final String description;

  /// Deductions only: the event the deduction belongs to.
  final String eventId;
  final String eventDate; // YYYY-MM-DD
  final String eventLabel;

  /// Manual adjustments only: who approved it and why.
  final String authorizedBy;
  final String reason;

  final DateTime createdAt;
  final DateTime updatedAt;

  final bool isVoid;
  final String voidReason;
  final String voidedBy;
  final DateTime? voidedAt;

  const AdvanceTransaction({
    required this.id,
    required this.staffKey,
    required this.staffName,
    required this.type,
    required this.amount,
    required this.date,
    this.method = 'Cash',
    this.description = '',
    this.eventId = '',
    this.eventDate = '',
    this.eventLabel = '',
    this.authorizedBy = '',
    this.reason = '',
    required this.createdAt,
    required this.updatedAt,
    this.isVoid = false,
    this.voidReason = '',
    this.voidedBy = '',
    this.voidedAt,
  });

  /// Effect on the staff member's outstanding balance.
  double get signedAmount => switch (type) {
        AdvanceType.advance || AdvanceType.adjustUp => amount,
        AdvanceType.deduction || AdvanceType.adjustDown => -amount,
        _ => 0.0,
      };

  /// Contribution to the balance; voided entries contribute nothing.
  double get effectiveAmount => isVoid ? 0.0 : signedAmount;

  AdvanceTransaction copyWithVoid({
    required String reason,
    required String by,
    required DateTime at,
  }) =>
      AdvanceTransaction(
        id: id,
        staffKey: staffKey,
        staffName: staffName,
        type: type,
        amount: amount,
        date: date,
        method: method,
        description: description,
        eventId: eventId,
        eventDate: eventDate,
        eventLabel: eventLabel,
        authorizedBy: authorizedBy,
        reason: this.reason,
        createdAt: createdAt,
        updatedAt: at,
        isVoid: true,
        voidReason: reason,
        voidedBy: by,
        voidedAt: at,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'staffKey': staffKey,
        'staffName': staffName,
        'type': type,
        'amount': amount,
        'date': date.toIso8601String(),
        'method': method,
        'description': description,
        'eventId': eventId,
        'eventDate': eventDate,
        'eventLabel': eventLabel,
        'authorizedBy': authorizedBy,
        'reason': reason,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'isVoid': isVoid,
        'voidReason': voidReason,
        'voidedBy': voidedBy,
        'voidedAt': voidedAt?.toIso8601String(),
      };

  String toJson() => jsonEncode(toMap());

  factory AdvanceTransaction.fromJson(String source) =>
      AdvanceTransaction.fromMap(
          Map<String, dynamic>.from(jsonDecode(source) as Map));

  factory AdvanceTransaction.fromMap(Map<String, dynamic> map) {
    final type = map['type']?.toString() ?? '';
    if (!AdvanceType.all.contains(type)) {
      throw FormatException('Unknown advance transaction type: $type');
    }
    final id = map['id']?.toString() ?? '';
    final staffKey = map['staffKey']?.toString() ?? '';
    if (id.isEmpty || staffKey.isEmpty) {
      throw const FormatException('Advance transaction needs an id and staff.');
    }
    final amount = (map['amount'] as num?)?.toDouble() ?? 0.0;
    if (amount <= 0 || amount.isNaN || amount.isInfinite) {
      throw const FormatException('Advance amount must be a positive number.');
    }
    final created = DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return AdvanceTransaction(
      id: id,
      staffKey: staffKey,
      staffName: map['staffName']?.toString() ?? '',
      type: type,
      amount: roundMoney(amount),
      date: DateTime.tryParse(map['date']?.toString() ?? '') ?? created,
      method: map['method']?.toString() ?? 'Cash',
      description: map['description']?.toString() ?? '',
      eventId: map['eventId']?.toString() ?? '',
      eventDate: map['eventDate']?.toString() ?? '',
      eventLabel: map['eventLabel']?.toString() ?? '',
      authorizedBy: map['authorizedBy']?.toString() ?? '',
      reason: map['reason']?.toString() ?? '',
      createdAt: created,
      updatedAt: DateTime.tryParse(map['updatedAt']?.toString() ?? '') ?? created,
      isVoid: map['isVoid'] == true,
      voidReason: map['voidReason']?.toString() ?? '',
      voidedBy: map['voidedBy']?.toString() ?? '',
      voidedAt: DateTime.tryParse(map['voidedAt']?.toString() ?? ''),
    );
  }
}

/// Per-staff totals derived from the ledger. Never stored: always recomputed,
/// so there is a single source of truth and nothing can drift out of sync.
class AdvanceSummary {
  final String staffKey;
  final String staffName;
  final double totalAdvanced;
  final double totalDeducted;
  final double netAdjustments;

  /// Outstanding balance = advances + adjustments(+) − deductions − adjustments(−).
  final double balance;
  final int transactionCount;
  final DateTime? lastActivity;

  const AdvanceSummary({
    required this.staffKey,
    required this.staffName,
    required this.totalAdvanced,
    required this.totalDeducted,
    required this.netAdjustments,
    required this.balance,
    required this.transactionCount,
    this.lastActivity,
  });
}

/// Result of previewing a wage settlement for one staff member on one event.
class WageSettlementPreview {
  final double grossPayable;
  final double outstandingBefore;
  final double deduction;
  final double netPayable;
  final double outstandingAfter;

  const WageSettlementPreview({
    required this.grossPayable,
    required this.outstandingBefore,
    required this.deduction,
    required this.netPayable,
    required this.outstandingAfter,
  });
}

/// Pure functions only (no storage, no Flutter) so they are trivially testable.
class AdvanceCalculator {
  AdvanceCalculator._();

  /// Balance for one staff member from a list of ledger entries.
  static double balanceFor(Iterable<AdvanceTransaction> txns) =>
      roundMoney(txns.fold(0.0, (sum, t) => sum + t.effectiveAmount));

  static List<AdvanceSummary> summaries(Iterable<AdvanceTransaction> all) {
    final grouped = <String, List<AdvanceTransaction>>{};
    for (final t in all) {
      grouped.putIfAbsent(t.staffKey, () => []).add(t);
    }
    final result = <AdvanceSummary>[];
    grouped.forEach((key, list) {
      final live = list.where((t) => !t.isVoid).toList();
      double sum(bool Function(AdvanceTransaction) test) =>
          roundMoney(live.where(test).fold(0.0, (s, t) => s + t.amount));
      final advanced = sum((t) => t.type == AdvanceType.advance);
      final deducted = sum((t) => t.type == AdvanceType.deduction);
      final up = sum((t) => t.type == AdvanceType.adjustUp);
      final down = sum((t) => t.type == AdvanceType.adjustDown);
      list.sort((a, b) => b.date.compareTo(a.date));
      final latestName = list.firstWhere((t) => t.staffName.isNotEmpty,
          orElse: () => list.first);
      result.add(AdvanceSummary(
        staffKey: key,
        staffName: latestName.staffName,
        totalAdvanced: advanced,
        totalDeducted: deducted,
        netAdjustments: roundMoney(up - down),
        balance: roundMoney(advanced + up - deducted - down),
        transactionCount: live.length,
        lastActivity: list.isEmpty ? null : list.first.date,
      ));
    });
    result.sort((a, b) => b.balance.compareTo(a.balance));
    return result;
  }

  /// Largest deduction allowed for this settlement: never more than the wage
  /// payable (staff cannot be paid a negative amount) and never more than the
  /// staff member actually owes.
  static double maxDeduction({
    required double grossPayable,
    required double outstanding,
  }) {
    final g = grossPayable < 0 ? 0.0 : grossPayable;
    final o = outstanding < 0 ? 0.0 : outstanding;
    return roundMoney(g < o ? g : o);
  }

  /// Preview of a settlement. [requestedDeduction] null means "deduct as much
  /// as allowed"; a smaller value is a partial deduction.
  static WageSettlementPreview previewSettlement({
    required double grossPayable,
    required double outstanding,
    double? requestedDeduction,
  }) {
    final limit =
        maxDeduction(grossPayable: grossPayable, outstanding: outstanding);
    final wanted = requestedDeduction ?? limit;
    if (wanted.isNaN || wanted < 0) {
      throw ArgumentError('Deduction cannot be negative.');
    }
    if (roundMoney(wanted) > limit) {
      throw ArgumentError(
          'Deduction ₹${wanted.toStringAsFixed(2)} exceeds the allowed ₹${limit.toStringAsFixed(2)}.');
    }
    final deduction = roundMoney(wanted);
    final gross = roundMoney(grossPayable < 0 ? 0 : grossPayable);
    final out = roundMoney(outstanding < 0 ? 0 : outstanding);
    return WageSettlementPreview(
      grossPayable: gross,
      outstandingBefore: out,
      deduction: deduction,
      netPayable: roundMoney(gross - deduction),
      outstandingAfter: roundMoney(out - deduction),
    );
  }
}
