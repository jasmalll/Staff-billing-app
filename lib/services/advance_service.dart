import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/advance_models.dart';
import '../models/catering_bill.dart';
import 'storage_service.dart';

/// Thrown for any rule violation (bad amount, over-deduction, missing approval).
/// The message is written for the end user and is shown as-is.
class AdvanceException implements Exception {
  final String message;
  const AdvanceException(this.message);
  @override
  String toString() => message;
}

/// Thrown when the same transaction looks like it was submitted twice.
class DuplicateAdvanceException extends AdvanceException {
  const DuplicateAdvanceException(super.message);
}

/// Staff advance & loan ledger.
///
/// Storage is the same local-first SharedPreferences store the rest of the app
/// uses. Every write is serialised through [_serialize], so two taps, or a tap
/// racing a cloud merge, can never interleave a read-modify-write and lose or
/// double a transaction. Sync reuses the app's existing durable queue.
class AdvanceService {
  AdvanceService._();

  /// Upper bound that catches typos such as an extra zero or pasted digits.
  static const double maxAmount = 10000000;

  /// Two identical submissions closer together than this are treated as a
  /// double tap / accidental repeat.
  static const Duration duplicateWindow = Duration(minutes: 2);

  /// Bumps after every ledger change so mounted screens can reload.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<void> _tail = Future<void>.value();
  static final Random _random = Random();

  static Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _tail = _tail.catchError((Object _) {}).then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  static String _newId() =>
      'adv-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 31)}';

  static String _dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ---------------------------------------------------------------- reads

  static Future<List<AdvanceTransaction>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    return _read(prefs);
  }

  static List<AdvanceTransaction> _read(SharedPreferences prefs) {
    final raw = prefs.getStringList(StorageService.advancesKey) ?? const [];
    final result = <AdvanceTransaction>[];
    for (final value in raw) {
      try {
        result.add(AdvanceTransaction.fromJson(value));
      } catch (_) {
        // A corrupt row is skipped for display but is never rewritten or
        // dropped from storage by this service (see _write).
      }
    }
    return result;
  }

  static Future<void> _write(
    SharedPreferences prefs,
    List<AdvanceTransaction> txns,
  ) async {
    await prefs.setStringList(
        StorageService.advancesKey, txns.map((t) => t.toJson()).toList());
  }

  static Future<List<AdvanceTransaction>> transactionsFor(String staffKey) async {
    final all = await loadAll();
    final list = all.where((t) => t.staffKey == staffKey).toList()
      ..sort((a, b) => b.date.compareTo(a.date) != 0
          ? b.date.compareTo(a.date)
          : b.createdAt.compareTo(a.createdAt));
    return list;
  }

  static Future<double> outstandingFor(String staffKey) async {
    final all = await loadAll();
    return AdvanceCalculator.balanceFor(all.where((t) => t.staffKey == staffKey));
  }

  static Future<List<AdvanceSummary>> summaries() async =>
      AdvanceCalculator.summaries(await loadAll());

  /// Active (non-void) deduction already recorded for this event + staff.
  static AdvanceTransaction? activeDeduction(
    Iterable<AdvanceTransaction> all, {
    required String eventId,
    required String staffKey,
  }) {
    for (final t in all) {
      if (!t.isVoid &&
          t.type == AdvanceType.deduction &&
          t.eventId == eventId &&
          t.staffKey == staffKey) {
        return t;
      }
    }
    return null;
  }

  /// What this staff member is owed for the event, using the app's existing,
  /// verified per-row calculation (wage − minus + TA, present staff only).
  /// Nothing about that calculation is duplicated or changed here.
  static double grossPayableFor(CateringBill bill, String staffKey) {
    var total = 0.0;
    for (final s in bill.staffList) {
      if (StorageService.normalizePhone(s.phone) == staffKey) {
        total += s.getTotal(bill.taMultiplier);
      }
    }
    return roundMoney(total);
  }

  // --------------------------------------------------------------- writes

  static void _validateAmount(double amount) {
    if (amount.isNaN || amount.isInfinite) {
      throw const AdvanceException('Enter a valid amount.');
    }
    if (amount <= 0) {
      throw const AdvanceException('Amount must be greater than zero.');
    }
    if (amount > maxAmount) {
      throw AdvanceException(
          'Amount is too large (limit ₹${maxAmount.toStringAsFixed(0)}). Check for a typing mistake.');
    }
    if ((amount * 100 - (amount * 100).roundToDouble()).abs() > 1e-6) {
      throw const AdvanceException('Use at most two decimal places.');
    }
  }

  static void _requireStaff(String staffKey) {
    if (staffKey.trim().isEmpty) {
      throw const AdvanceException(
          'This staff member has no phone number, so advances cannot be tracked. Add a phone number first.');
    }
  }

  static Future<void> _append(
    SharedPreferences prefs,
    List<AdvanceTransaction> all,
    AdvanceTransaction txn,
  ) async {
    // Keep unreadable rows untouched: only rewrite when every stored row parsed.
    final rawCount =
        (prefs.getStringList(StorageService.advancesKey) ?? const []).length;
    if (rawCount != all.length) {
      throw const AdvanceException(
          'The advance ledger contains unreadable records. Restore from a backup before adding more entries so nothing is lost.');
    }
    await _write(prefs, [...all, txn]);
    revision.value++;
    await StorageService.queueCloudRecord('advance', txn.id, txn.toMap());
  }

  /// Give an advance to a staff member.
  static Future<AdvanceTransaction> addAdvance({
    required String staffKey,
    required String staffName,
    required double amount,
    required DateTime date,
    String method = 'Cash',
    String description = '',
    DateTime? now,
  }) {
    return _serialize(() async {
      _requireStaff(staffKey);
      _validateAmount(amount);
      if (!AdvancePaymentMethod.all.contains(method)) {
        throw const AdvanceException('Choose a valid payment method.');
      }
      final cleanDescription = description.trim();
      if (cleanDescription.length > 200) {
        throw const AdvanceException('Description is limited to 200 characters.');
      }
      final clock = now ?? DateTime.now();
      if (date.isAfter(clock.add(const Duration(days: 1)))) {
        throw const AdvanceException('Advance date cannot be in the future.');
      }
      final prefs = await SharedPreferences.getInstance();
      final all = _read(prefs);
      final amt = roundMoney(amount);
      for (final t in all) {
        if (!t.isVoid &&
            t.type == AdvanceType.advance &&
            t.staffKey == staffKey &&
            t.amount == amt &&
            t.method == method &&
            t.description == cleanDescription &&
            _dateKey(t.date) == _dateKey(date) &&
            clock.difference(t.createdAt).abs() < duplicateWindow) {
          throw const DuplicateAdvanceException(
              'The same advance was just saved. It was not added twice.');
        }
      }
      final txn = AdvanceTransaction(
        id: _newId(),
        staffKey: staffKey,
        staffName: staffName.trim(),
        type: AdvanceType.advance,
        amount: amt,
        date: date,
        method: method,
        description: cleanDescription,
        createdAt: clock,
        updatedAt: clock,
      );
      await _append(prefs, all, txn);
      return txn;
    });
  }

  /// Recover (part of) an advance from one event's wage.
  ///
  /// * One active deduction per event per staff member: a second attempt is
  ///   rejected, so a settlement can never be deducted twice.
  /// * Partial deductions are allowed.
  /// * The amount can exceed neither the outstanding advance nor the wage
  ///   payable for that event.
  static Future<AdvanceTransaction> recordDeduction({
    required String staffKey,
    required String staffName,
    required String eventId,
    required String eventDate,
    required String eventLabel,
    required double grossPayable,
    required double amount,
    DateTime? now,
  }) {
    return _serialize(() async {
      _requireStaff(staffKey);
      if (eventId.isEmpty) {
        throw const AdvanceException('A deduction must be linked to an event.');
      }
      _validateAmount(amount);
      final prefs = await SharedPreferences.getInstance();
      final all = _read(prefs);

      if (activeDeduction(all, eventId: eventId, staffKey: staffKey) != null) {
        throw const DuplicateAdvanceException(
            'An advance deduction is already recorded for this staff member on this event. Void it first if it must be changed.');
      }
      final outstanding = AdvanceCalculator.balanceFor(
          all.where((t) => t.staffKey == staffKey));
      final limit = AdvanceCalculator.maxDeduction(
          grossPayable: grossPayable, outstanding: outstanding);
      if (limit <= 0) {
        throw const AdvanceException(
            'Nothing can be deducted: there is no outstanding advance or no wage payable for this event.');
      }
      if (roundMoney(amount) > limit) {
        throw AdvanceException(
            'Deduction is limited to ₹${limit.toStringAsFixed(2)} (the smaller of the outstanding advance and the wage payable).');
      }
      // Deterministic id: the same event + staff + revision always maps to the
      // same record, so a replayed request or two devices converge on one row.
      final revisionNo = all
              .where((t) =>
                  t.type == AdvanceType.deduction &&
                  t.eventId == eventId &&
                  t.staffKey == staffKey)
              .length +
          1;
      final clock = now ?? DateTime.now();
      final txn = AdvanceTransaction(
        id: 'ded:$eventId:$staffKey:$revisionNo',
        staffKey: staffKey,
        staffName: staffName.trim(),
        type: AdvanceType.deduction,
        amount: roundMoney(amount),
        date: clock,
        method: 'Wage deduction',
        description: 'Deducted from wage — $eventLabel',
        eventId: eventId,
        eventDate: eventDate,
        eventLabel: eventLabel,
        createdAt: clock,
        updatedAt: clock,
      );
      await _append(prefs, all, txn);
      return txn;
    });
  }

  /// Manual correction. Requires a named approver and a written reason.
  static Future<AdvanceTransaction> addAdjustment({
    required String staffKey,
    required String staffName,
    required double amount,
    required bool increase,
    required String authorizedBy,
    required String reason,
    DateTime? now,
  }) {
    return _serialize(() async {
      _requireStaff(staffKey);
      _validateAmount(amount);
      final approver = authorizedBy.trim();
      final why = reason.trim();
      if (approver.length < 2) {
        throw const AdvanceException('Enter the name of the person authorising this adjustment.');
      }
      if (why.length < 5) {
        throw const AdvanceException('Give a reason of at least a few words for this adjustment.');
      }
      final prefs = await SharedPreferences.getInstance();
      final all = _read(prefs);
      if (!increase) {
        final outstanding = AdvanceCalculator.balanceFor(
            all.where((t) => t.staffKey == staffKey));
        if (roundMoney(amount) > outstanding) {
          throw AdvanceException(
              'Adjustment cannot exceed the outstanding balance of ₹${outstanding.toStringAsFixed(2)}.');
        }
      }
      final clock = now ?? DateTime.now();
      final txn = AdvanceTransaction(
        id: _newId(),
        staffKey: staffKey,
        staffName: staffName.trim(),
        type: increase ? AdvanceType.adjustUp : AdvanceType.adjustDown,
        amount: roundMoney(amount),
        date: clock,
        method: 'Adjustment',
        description: why,
        authorizedBy: approver,
        reason: why,
        createdAt: clock,
        updatedAt: clock,
      );
      await _append(prefs, all, txn);
      return txn;
    });
  }

  /// Cancel a transaction without deleting it. The row stays in history, marked
  /// void, and stops counting toward every balance.
  static Future<void> voidTransaction({
    required String id,
    required String reason,
    required String voidedBy,
    DateTime? now,
  }) {
    return _serialize(() async {
      final why = reason.trim();
      final by = voidedBy.trim();
      if (why.length < 5) {
        throw const AdvanceException('Give a reason of at least a few words for voiding.');
      }
      if (by.length < 2) {
        throw const AdvanceException('Enter the name of the person authorising the void.');
      }
      final prefs = await SharedPreferences.getInstance();
      final all = _read(prefs);
      final rawCount =
          (prefs.getStringList(StorageService.advancesKey) ?? const []).length;
      if (rawCount != all.length) {
        throw const AdvanceException(
            'The advance ledger contains unreadable records. Restore from a backup before changing entries.');
      }
      final index = all.indexWhere((t) => t.id == id);
      if (index < 0) throw const AdvanceException('Transaction not found.');
      final target = all[index];
      if (target.isVoid) {
        throw const AdvanceException('This transaction is already void.');
      }
      // Voiding something that adds debt must not leave deductions without the
      // advance they were recovering (balance would go negative).
      if (target.signedAmount > 0) {
        final after = AdvanceCalculator.balanceFor(
                all.where((t) => t.staffKey == target.staffKey)) -
            target.signedAmount;
        if (roundMoney(after) < 0) {
          throw const AdvanceException(
              'This advance has already been partly recovered. Void the related wage deductions first.');
        }
      }
      final updated = target.copyWithVoid(
          reason: why, by: by, at: now ?? DateTime.now());
      final next = [...all]..[index] = updated;
      await _write(prefs, next);
      revision.value++;
      await StorageService.queueCloudRecord('advance_void', updated.id, updated.toMap());
    });
  }

  // ------------------------------------------------------------ cloud merge

  /// Merge transactions pulled from the cloud.
  ///
  /// Transactions are immutable apart from being voided, so the merge is a
  /// conflict-free union by id: a void on either side always wins, and stale
  /// data can never resurrect a voided entry or overwrite newer content.
  /// Returns how many local rows changed.
  static Future<int> mergeFromCloud(List<AdvanceTransaction> cloud) {
    return _serialize(() async {
      if (cloud.isEmpty) return 0;
      final prefs = await SharedPreferences.getInstance();
      final all = _read(prefs);
      final rawCount =
          (prefs.getStringList(StorageService.advancesKey) ?? const []).length;
      if (rawCount != all.length) return 0; // never rewrite an unreadable ledger
      final byId = {for (final t in all) t.id: t};
      final localVoidWins = <AdvanceTransaction>[];
      var changed = 0;
      for (final remote in cloud) {
        final local = byId[remote.id];
        if (local == null) {
          byId[remote.id] = remote;
          changed++;
        } else if (!local.isVoid && remote.isVoid) {
          byId[remote.id] = remote;
          changed++;
          // Replace any stale queued copy of the old (non-void) row so a retry
          // can never try to un-void it in the cloud.
          localVoidWins.add(remote);
        } else if (local.isVoid && !remote.isVoid) {
          localVoidWins.add(local); // cloud is behind: push our void back up
        }
      }
      if (changed > 0) {
        await _write(prefs, byId.values.toList());
        revision.value++;
      }
      for (final t in localVoidWins) {
        await StorageService.queueCloudRecord('advance_void', t.id, t.toMap(),
            attemptNow: false);
      }
      return changed;
    });
  }
}
