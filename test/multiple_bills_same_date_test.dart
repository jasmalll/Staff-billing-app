import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:billing/models/catering_bill.dart';
import 'package:billing/models/staff_item.dart';
import 'package:billing/services/storage_service.dart';

CateringBill _bill(String id, String name) => CateringBill(
      id: id,
      auditoriumName: name,
      eventName: name,
      date: DateTime(2026, 12, 17),
      staffList: <StaffItem>[],
      groupGpay: <int, String>{},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  test('saves separate bills created on the same date', () async {
    await StorageService.saveBill(_bill('event-1', 'Morning Event'));
    await StorageService.saveBill(_bill('event-2', 'Evening Event'));

    final bills = await StorageService.getAllBills();
    expect(bills, hasLength(2));
    expect(bills.map((bill) => bill.id).toSet(), {'event-1', 'event-2'});
  });

  test('updating one same-date bill does not overwrite the other', () async {
    await StorageService.saveBill(_bill('event-1', 'Morning Event'));
    await StorageService.saveBill(_bill('event-2', 'Evening Event'));
    await StorageService.saveBill(_bill('event-1', 'Updated Morning Event'));

    final bills = await StorageService.getAllBills();
    expect(bills, hasLength(2));
    expect(bills.singleWhere((bill) => bill.id == 'event-1').eventName,
        'Updated Morning Event');
    expect(bills.singleWhere((bill) => bill.id == 'event-2').eventName,
        'Evening Event');
  });
}
