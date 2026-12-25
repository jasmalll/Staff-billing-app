import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:billing/models/catering_bill.dart';
import 'package:billing/models/staff_item.dart';
import 'package:billing/screens/reporting_screen.dart';
import 'package:billing/services/storage_service.dart';

const roles = ['boy', 'sp', 'cp', 'hosting', 'housekeeping'];

void main() {
  late Map<String, List<StaffItem>> lists;
  late int saves;
  late Map<String, int> retired;

  // Two per category: one pasted (number 1), one added by form (number 2).
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    saves = 0;
    retired = {};
    lists = {
      for (final role in roles)
        role: [
          for (final i in [1, 2])
            StaffItem(index: i, name: '$role$i', phone: '', role: role, attendance: '✅', wage: 500, baseTa: 10, isManual: i == 2),
        ],
    };
  });

  CateringBill bill() => CateringBill(
      id: 'e1', auditoriumName: 'Hall', date: DateTime(2026, 12, 25),
      staffList: [for (final l in lists.values) ...l], groupGpay: {});

  Future<void> pump(WidgetTester tester, {double width = 500}) async {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: ReportingScreen(
        boysList: lists['boy']!,
        spList: lists['sp']!,
        cpList: lists['cp']!,
        hostingList: lists['hosting']!,
        houseKeepingList: lists['housekeeping']!,
        onListParsed: (a, b, c, d, e) {},
        onDataChanged: () => saves++,
        onStartNewWork: () {},
        onSubmitToOuting: () {},
        retiredNumbers: retired,
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapDelete(WidgetTester tester, int row, String answer) async {
    await tester.tap(find.byIcon(Icons.delete_outline_rounded).at(row));
    await tester.pumpAndSettle();
    expect(find.text('Are you sure you want to remove this staff member?'), findsOneWidget);
    await tester.tap(find.text(answer));
    await tester.pumpAndSettle();
  }

  testWidgets('every row has delete; Cancel changes nothing', (tester) async {
    await pump(tester);
    expect(find.byIcon(Icons.delete_outline_rounded), findsNWidgets(10));
    await tapDelete(tester, 0, 'Cancel');
    expect(bill().staffList.length, 10);
    expect(saves, 0);
  });

  testWidgets('Delete removes only that row in each category and updates totals', (tester) async {
    await pump(tester);
    final before = bill().getAllTotalBill(3);
    // Rows run in category order; after each delete the next category's
    // pasted row is one position further down.
    for (var i = 0; i < roles.length; i++) {
      await tapDelete(tester, i, 'Delete');
      expect(lists[roles[i]]!.single.name, '${roles[i]}2');
    }
    expect(saves, 5);
    expect(find.text('5 Staff Members'), findsOneWidget);
    expect(find.text('BOYS (1)'), findsOneWidget);
    expect(bill().getAllTotalBill(3), before - 5 * 530);
    expect(bill().getAllTotalTa(3), 150);
  });

  testWidgets('the last staff member can be deleted', (tester) async {
    for (final role in roles) {
      lists[role]!.clear();
    }
    lists['sp']!.add(StaffItem(index: 1, name: 'only', phone: '', role: 'sp'));
    await pump(tester);
    await tapDelete(tester, 0, 'Delete');
    expect(find.text('No Staff Roster Loaded'), findsOneWidget);
  });

  testWidgets('adding after a delete does not reuse a number', (tester) async {
    await pump(tester);
    await tapDelete(tester, 0, 'Delete');
    await tester.tap(find.text('+ Add Extra Boy'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'new');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add Staff'));
    await tester.pumpAndSettle();
    expect(lists['boy']!.map((s) => s.index), [2, 3]);
  });

  testWidgets('deleting the highest number does not free it', (tester) async {
    await pump(tester);
    final deletedId = lists['boy']![1].id;
    await tapDelete(tester, 1, 'Delete');
    await tester.tap(find.text('+ Add Extra Boy'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'new');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add Staff'));
    await tester.pumpAndSettle();
    expect(lists['boy']!.map((s) => s.index), [1, 3]);
    expect(lists['boy']!.last.id, isNot(deletedId));
  });

  for (final width in [320.0, 360.0, 412.0, 600.0]) {
    testWidgets('no overflow at width $width', (tester) async {
      await pump(tester, width: width);
      expect(tester.takeException(), isNull);
      expect(find.text('Reporting'), findsOneWidget);
      expect(find.text('Auto-saving changes'), findsOneWidget);
    });
  }

  test('ids and retired numbers round trip; old bills still load', () {
    final saved = bill()..retiredNumbers = {'boy': 2};
    final restored = CateringBill.fromJson(saved.toJson());
    expect(restored.retiredNumbers, {'boy': 2});
    expect(restored.staffList.map((s) => s.id), saved.staffList.map((s) => s.id));

    final old = CateringBill.fromMap({
      'id': 'old',
      'staffList': [
        {'index': 1, 'name': 'a', 'role': 'boy'},
        {'index': 2, 'name': 'b', 'role': 'boy'},
      ],
    });
    expect(old.retiredNumbers, isEmpty);
    expect(old.staffList.map((s) => s.id).toSet().length, 2);
  });

  test('deletion survives save, reload and backup/restore; ledger and directory untouched', () async {
    SharedPreferences.setMockInitialValues({
      StorageService.advancesKey: ['ledger-row'],
      'master_staff_directory': ['{"name":"boy1","phone":"9000000000"}'],
    });
    await StorageService.saveBill(bill());
    lists['boy']!.removeAt(0);
    await StorageService.saveBill(bill());
    expect((await StorageService.getActiveBill())!.boys.single.name, 'boy2');

    // The dummy ledger row is not a valid transaction, so drop it from the archive.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(StorageService.advancesKey), ['ledger-row']);
    expect((await StorageService.getMasterStaffDirectory()).length, 1);
    await prefs.remove(StorageService.advancesKey);

    final backup = await StorageService.exportBackupJson();
    SharedPreferences.setMockInitialValues({});
    expect(await StorageService.restoreBackupJson(backup), isTrue);
    final restored = (await StorageService.getAllBills()).single;
    expect(restored.boys.single.name, 'boy2');
    expect(restored.staffList.length, 9);
  });
}
