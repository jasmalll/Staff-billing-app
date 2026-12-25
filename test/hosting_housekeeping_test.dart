import 'package:flutter_test/flutter_test.dart';
import 'package:billing/models/catering_bill.dart';
import 'package:billing/models/staff_item.dart';

void main() {
  StaffItem s(String role, {String att = '✅', double wage = 500, double ta = 20, double minus = 0}) =>
      StaffItem(index: 1, name: role, phone: '', role: role, attendance: att, wage: wage, baseTa: ta, minusAmount: minus);

  CateringBill bill(List<StaffItem> staff) => CateringBill(
      id: 'a', auditoriumName: 'Hall', date: DateTime(2026, 12, 25), staffList: staff, groupGpay: {});

  test('hosting and house keeping use wage + TA, skipping absent staff', () {
    final b = bill([s('boy'), s('hosting'), s('hosting', att: '🔴'), s('housekeeping', minus: 50)]);
    expect(b.totalFor('hosting', 3), 560);
    expect(b.totalFor('housekeeping', 3), 510);
    expect(b.presentFor('hosting'), 1);
    expect(b.boys.length, 1);
    expect(b.getAllTotalBill(3), 1630);
  });

  test('new roles survive JSON round trip', () {
    final restored = CateringBill.fromJson(bill([s('hosting'), s('housekeeping')]).toJson());
    expect(restored.hostingList.length, 1);
    expect(restored.houseKeepingList.length, 1);
    expect(restored.boys, isEmpty);
  });

  test('legacy event keeps hosting count and totals', () {
    final legacy = CateringBill.fromMap({'id': 'x', 'hostingCount': 4, 'staffList': [], 'groupGpay': {}});
    expect(legacy.hostingHeadCount, 4);
    expect(legacy.getAllTotalBill(3), 0);
    expect(legacy.eventDetailsText(date: 'd', money: (v) => '$v'), contains('HOSTING: 4\n'));
  });

  test('event details shows counts and each saved expense', () {
    final b = bill([s('boy'), s('boy', att: '🔴'), s('housekeeping')])
      ..settingExpenses = 800
      ..otherExpenseItems = [
        {'name': 'WIPING CLOTH', 'amount': 20},
        {'name': 'Fuel', 'amount': 40.0},
        {'name': 'FOOD', 'amount': 0},
      ];
    final text = b.eventDetailsText(date: 'd', money: (v) => '${v.toInt()}');
    expect(text, contains('BOYS: 1\nSP: 0\nCP: 0\nHOSTING: 0\nHOUSE KEEPING: 1\nSETTINGS: 800\n'));
    expect(text, endsWith('TA: 120\n\nWIPING CLOTH: 20\nFuel: 40\nFOOD: 0'));
  });

  test('event details with no expenses ends at TA', () {
    final text = bill([s('boy')]).eventDetailsText(date: 'd', money: (v) => '${v.toInt()}');
    expect(text, endsWith('TA: 60'));
    expect(text, isNot(contains('OTHER EXPENSES')));
  });

  test('same person is matched within a category only', () {
    expect(s('sp').samePerson(s('sp')), isTrue);
    expect(s('sp').samePerson(s('cp')), isFalse);
  });
}
