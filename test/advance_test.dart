import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:billing/models/advance_models.dart';
import 'package:billing/models/catering_bill.dart';
import 'package:billing/models/staff_item.dart';
import 'package:billing/services/advance_service.dart';
import 'package:billing/services/storage_service.dart';

AdvanceTransaction _txn(String id, String type, double amount,
        {String staff = '9000000001', bool isVoid = false, String eventId = ''}) =>
    AdvanceTransaction(
      id: id,
      staffKey: staff,
      staffName: 'Arun',
      type: type,
      amount: amount,
      date: DateTime(2026, 12, 1),
      eventId: eventId,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
      isVoid: isVoid,
    );

Future<List<Map<String, dynamic>>> _queue() async {
  final prefs = await SharedPreferences.getInstance();
  return (prefs.getStringList('pending_cloud_sync_v1') ?? [])
      .map((v) => Map<String, dynamic>.from(jsonDecode(v) as Map))
      .toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AdvanceCalculator', () {
    test('spec example: wage 2000, previous advance 500, new advance 200 -> pay 1300', () {
      final ledger = [
        _txn('a1', AdvanceType.advance, 500),
        _txn('a2', AdvanceType.advance, 200),
      ];
      final outstanding = AdvanceCalculator.balanceFor(ledger);
      expect(outstanding, 700);
      final preview = AdvanceCalculator.previewSettlement(grossPayable: 2000, outstanding: outstanding);
      expect(preview.deduction, 700);
      expect(preview.netPayable, 1300);
      expect(preview.outstandingAfter, 0);
    });

    test('partial deduction leaves the remainder outstanding', () {
      final p = AdvanceCalculator.previewSettlement(grossPayable: 2000, outstanding: 700, requestedDeduction: 300);
      expect(p.netPayable, 1700);
      expect(p.outstandingAfter, 400);
    });

    test('deduction is capped by wage payable and by outstanding advance', () {
      expect(AdvanceCalculator.maxDeduction(grossPayable: 300, outstanding: 700), 300);
      expect(AdvanceCalculator.maxDeduction(grossPayable: 2000, outstanding: 150), 150);
      expect(AdvanceCalculator.maxDeduction(grossPayable: 0, outstanding: 700), 0);
      expect(() => AdvanceCalculator.previewSettlement(grossPayable: 300, outstanding: 700, requestedDeduction: 301), throwsArgumentError);
      expect(() => AdvanceCalculator.previewSettlement(grossPayable: 300, outstanding: 700, requestedDeduction: -1), throwsArgumentError);
    });

    test('voided rows never count; summaries split advanced / recovered', () {
      final ledger = [
        _txn('a1', AdvanceType.advance, 1000),
        _txn('a2', AdvanceType.advance, 400, isVoid: true),
        _txn('d1', AdvanceType.deduction, 250, eventId: 'e1'),
        _txn('u1', AdvanceType.adjustUp, 50),
        _txn('w1', AdvanceType.adjustDown, 20),
      ];
      final s = AdvanceCalculator.summaries(ledger).single;
      expect(s.totalAdvanced, 1000);
      expect(s.totalDeducted, 250);
      expect(s.netAdjustments, 30);
      expect(s.balance, 780);
      expect(s.transactionCount, 4);
    });

    test('money is rounded to paise so sums do not drift', () {
      final ledger = [_txn('a1', AdvanceType.advance, 0.1), _txn('a2', AdvanceType.advance, 0.2)];
      expect(AdvanceCalculator.balanceFor(ledger), 0.3);
    });
  });

  group('AdvanceService', () {
    final day = DateTime(2026, 12, 1);

    test('advance is stored, counted in balance and queued for cloud sync', () async {
      await AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 500, date: day, method: 'UPI', description: 'Medical', now: day);
      expect(await AdvanceService.outstandingFor('9000000001'), 500);
      final queue = await _queue();
      expect(queue.single['type'], 'advance');
    });

    test('rejects invalid amounts, methods and missing staff', () async {
      Future<void> add(double amount, {String key = '9000000001', String method = 'Cash'}) =>
          AdvanceService.addAdvance(staffKey: key, staffName: 'Arun', amount: amount, date: day, method: method, now: day);
      await expectLater(add(0), throwsA(isA<AdvanceException>()));
      await expectLater(add(-5), throwsA(isA<AdvanceException>()));
      await expectLater(add(double.nan), throwsA(isA<AdvanceException>()));
      await expectLater(add(AdvanceService.maxAmount + 1), throwsA(isA<AdvanceException>()));
      await expectLater(add(10.123), throwsA(isA<AdvanceException>()));
      await expectLater(add(10, method: 'Cheque'), throwsA(isA<AdvanceException>()));
      await expectLater(add(10, key: ''), throwsA(isA<AdvanceException>()));
      expect(await AdvanceService.loadAll(), isEmpty);
    });

    test('identical advance submitted twice is saved once', () async {
      Future<AdvanceTransaction> add() => AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 200, date: day, now: day);
      await add();
      await expectLater(add(), throwsA(isA<DuplicateAdvanceException>()));
      expect((await AdvanceService.loadAll()).length, 1);
    });

    test('simultaneous taps cannot create duplicate transactions', () async {
      final results = await Future.wait(List.generate(5, (_) =>
          AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 300, date: day, now: day)
              .then<Object>((t) => t).catchError((Object e) => e)));
      expect(results.whereType<AdvanceTransaction>().length, 1);
      expect(results.whereType<DuplicateAdvanceException>().length, 4);
      expect(await AdvanceService.outstandingFor('9000000001'), 300);
    });

    test('deduction: one per event, partial allowed, capped, revisable after void', () async {
      await AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 700, date: day, now: day);

      Future<AdvanceTransaction> deduct(double amount, {double gross = 2000}) =>
          AdvanceService.recordDeduction(staffKey: '9000000001', staffName: 'Arun', eventId: 'ev1', eventDate: '2026-12-01', eventLabel: 'Hall', grossPayable: gross, amount: amount, now: day);

      await expectLater(deduct(701), throwsA(isA<AdvanceException>()));
      await expectLater(deduct(300, gross: 200), throwsA(isA<AdvanceException>()));

      final first = await deduct(300);
      expect(first.id, 'ded:ev1:9000000001:1');
      expect(await AdvanceService.outstandingFor('9000000001'), 400);

      await expectLater(deduct(100), throwsA(isA<DuplicateAdvanceException>()));
      expect(await AdvanceService.outstandingFor('9000000001'), 400);

      await AdvanceService.voidTransaction(id: first.id, reason: 'Entered wrongly', voidedBy: 'Owner', now: day);
      expect(await AdvanceService.outstandingFor('9000000001'), 700);
      final second = await deduct(700);
      expect(second.id, 'ded:ev1:9000000001:2');
      expect(await AdvanceService.outstandingFor('9000000001'), 0);
    });

    test('nothing to deduct when there is no outstanding advance', () async {
      await expectLater(
        AdvanceService.recordDeduction(staffKey: '9000000001', staffName: 'Arun', eventId: 'ev1', eventDate: '2026-12-01', eventLabel: 'Hall', grossPayable: 2000, amount: 100, now: day),
        throwsA(isA<AdvanceException>()),
      );
    });

    test('manual adjustment needs approver and reason; reduction cannot exceed balance', () async {
      await AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 400, date: day, now: day);
      Future<AdvanceTransaction> adjust({double amount = 50, bool up = false, String by = 'Owner', String why = 'Cash returned'}) =>
          AdvanceService.addAdjustment(staffKey: '9000000001', staffName: 'Arun', amount: amount, increase: up, authorizedBy: by, reason: why, now: day);
      await expectLater(adjust(by: ''), throwsA(isA<AdvanceException>()));
      await expectLater(adjust(why: 'x'), throwsA(isA<AdvanceException>()));
      await expectLater(adjust(amount: 401), throwsA(isA<AdvanceException>()));
      await adjust(amount: 50);
      expect(await AdvanceService.outstandingFor('9000000001'), 350);
      await adjust(amount: 25, up: true);
      expect(await AdvanceService.outstandingFor('9000000001'), 375);
    });

    test('an advance that was partly recovered cannot be voided first', () async {
      final adv = await AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 500, date: day, now: day);
      await AdvanceService.recordDeduction(staffKey: '9000000001', staffName: 'Arun', eventId: 'ev1', eventDate: '2026-12-01', eventLabel: 'Hall', grossPayable: 2000, amount: 500, now: day);
      await expectLater(
        AdvanceService.voidTransaction(id: adv.id, reason: 'Mistake here', voidedBy: 'Owner'),
        throwsA(isA<AdvanceException>()),
      );
      expect(await AdvanceService.outstandingFor('9000000001'), 0);
    });

    test('void keeps the row, replaces the queued entry, and cannot repeat', () async {
      final adv = await AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 500, date: day, now: day);
      await AdvanceService.voidTransaction(id: adv.id, reason: 'Wrong person', voidedBy: 'Owner', now: day);
      final all = await AdvanceService.loadAll();
      expect(all.single.isVoid, isTrue);
      expect(all.single.voidReason, 'Wrong person');
      final queue = await _queue();
      expect(queue.length, 1);
      expect(queue.single['type'], 'advance_void');
      await expectLater(
        AdvanceService.voidTransaction(id: adv.id, reason: 'Wrong person', voidedBy: 'Owner'),
        throwsA(isA<AdvanceException>()),
      );
    });

    test('unreadable stored rows are never overwritten', () async {
      SharedPreferences.setMockInitialValues({
        StorageService.advancesKey: ['{not json'],
      });
      await expectLater(
        AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 100, date: day, now: day),
        throwsA(isA<AdvanceException>()),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(StorageService.advancesKey), ['{not json']);
    });

    test('grossPayableFor reuses the existing wage - minus + TA rule for present staff only', () {
      final bill = CateringBill(
        id: 'b1',
        auditoriumName: 'Hall',
        date: DateTime(2026, 12, 1),
        taMultiplier: 3,
        groupGpay: const {},
        staffList: [
          StaffItem(index: 1, name: 'Arun', phone: '90000 00001', role: 'boy', attendance: '✅', baseTa: 100, minusAmount: 100, wage: 1000),
          StaffItem(index: 2, name: 'Ravi', phone: '9000000002', role: 'boy', attendance: '🔴', baseTa: 100, wage: 1000),
        ],
      );
      expect(AdvanceService.grossPayableFor(bill, '9000000001'), 1200);
      expect(AdvanceService.grossPayableFor(bill, '9000000002'), 0);
      expect(AdvanceService.grossPayableFor(bill, '9000000003'), 0);
    });
  });

  group('cloud merge', () {
    test('union by id; a void always wins; stale data cannot un-void; idempotent', () async {
      final day = DateTime(2026, 12, 1);
      final local = await AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 500, date: day, now: day);

      final remoteNew = _txn('remote-1', AdvanceType.advance, 100);
      final remoteVoidOfLocal = AdvanceTransaction.fromMap({..._txn(local.id, AdvanceType.advance, 500).toMap(), 'isVoid': true, 'voidReason': 'Cloud void', 'voidedBy': 'Owner'});
      expect(await AdvanceService.mergeFromCloud([remoteNew, remoteVoidOfLocal]), 2);

      var all = await AdvanceService.loadAll();
      expect(all.length, 2);
      expect(all.firstWhere((t) => t.id == local.id).isVoid, isTrue);
      expect(await AdvanceService.outstandingFor('9000000001'), 100);

      // Stale, non-void copy from another device must not resurrect the void.
      final stale = _txn(local.id, AdvanceType.advance, 500);
      expect(await AdvanceService.mergeFromCloud([stale, remoteNew, remoteVoidOfLocal]), 0);
      all = await AdvanceService.loadAll();
      expect(all.length, 2);
      expect(all.firstWhere((t) => t.id == local.id).isVoid, isTrue);

      // The queued entry for the voided row is the void, never the stale copy.
      final queue = (await _queue()).where((q) => q['key'] == local.id).toList();
      expect(queue.length, 1);
      expect(queue.single['type'], 'advance_void');
    });
  });

  group('backup / restore', () {
    final day = DateTime(2026, 12, 1);

    test('ledger round-trips through backup JSON', () async {
      await AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 500, date: day, now: day);
      final backup = await StorageService.exportBackupJson();
      expect(jsonDecode(backup)['advances'], isA<List>());

      SharedPreferences.setMockInitialValues({});
      expect(await AdvanceService.loadAll(), isEmpty);
      expect(await StorageService.restoreBackupJson(backup), isTrue);
      expect(await AdvanceService.outstandingFor('9000000001'), 500);
    });

    test('an older backup without advances leaves the ledger untouched', () async {
      await AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 500, date: day, now: day);
      expect(await StorageService.restoreBackupJson('{"schemaVersion":2,"bills":[],"settlements":[],"masterStaff":[]}'), isTrue);
      expect(await AdvanceService.outstandingFor('9000000001'), 500);
    });

    test('a corrupt advances section rejects the whole restore', () async {
      await AdvanceService.addAdvance(staffKey: '9000000001', staffName: 'Arun', amount: 500, date: day, now: day);
      expect(await StorageService.restoreBackupJson('{"schemaVersion":2,"bills":[],"advances":["nope"]}'), isFalse);
      expect(await AdvanceService.outstandingFor('9000000001'), 500);
    });
  });
}
