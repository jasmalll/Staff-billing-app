import 'dart:io';

import 'package:billing/main.dart';
import 'package:billing/models/catering_bill.dart';
import 'package:billing/models/staff_item.dart';
import 'package:billing/screens/outing_screen.dart';
import 'package:billing/screens/reporting_screen.dart';
import 'package:billing/services/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

StaffItem boy() => StaffItem.fromMap({'index': 1, 'name': 'A', 'role': 'boy'});

CateringBill bill(String id, {String venue = 'Old Hall'}) => CateringBill(
      id: id,
      auditoriumName: venue,
      date: DateTime(2026, 1, 5),
      otherExpenses: 50,
      settingExpenses: 70,
      taMultiplier: 5,
      groupSize: 12,
      staffList: [boy()],
      groupGpay: {1: '9000000001'},
    );

Widget outing(String id, Map<int, String> gpay) => MaterialApp(
      home: OutingScreen(
        billId: id, auditoriumName: '', eventName: '', hostingCount: 0,
        eventDate: DateTime(2026), otherExpenses: 0, settingExpenses: 0,
        otherExpenseItems: const [], multiplier: 3, groupSize: 10, groupGpay: gpay,
        boysList: [boy()], spList: const [], cpList: const [],
        hostingList: const [], houseKeepingList: const [],
        onUpdateAuditorium: (_) {}, onUpdateDate: (_) {}, onUpdateOtherExp: (_) {},
        onUpdateSettingExp: (_) {}, onUpdateOtherExpenseItems: (_) {},
        onUpdateMultiplier: (_) {}, onUpdateGroupSize: (_) {}, onDataChanged: () {},
      ),
    );

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 350));
  }
}

Future<void> openShell(WidgetTester t) async {
  await t.pumpWidget(const MaterialApp(home: MainNavigationShell()));
  await settle(t);
}

Future<void> switchTab(WidgetTester t) async {
  await t.tap(find.text('Outing').last);
  await settle(t);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('BUG-01 GPay numbers never carry to another event', (t) async {
    await t.pumpWidget(outing('a', {1: '9000000001'}));
    expect(find.text('9000000001'), findsOneWidget);
    final second = <int, String>{};
    await t.pumpWidget(outing('b', second));
    await t.pump();
    expect(find.text('9000000001'), findsNothing);
    expect(second, isEmpty);
    await t.pumpWidget(outing('c', {1: '9000000003'}));
    expect(find.text('9000000003'), findsOneWidget);
  });

  testWidgets('BUG-04 pasted list starts a clean event', (t) async {
    await StorageService.saveBill(bill('paste-old'));
    await openShell(t);
    t.widget<ReportingScreen>(find.byType(ReportingScreen, skipOffstage: false))
        .onListParsed([boy()], [], [], [], []);
    await settle(t);
    final all = await StorageService.getAllBills();
    expect(all, hasLength(2));
    final fresh = all.firstWhere((b) => b.id != 'paste-old');
    expect(fresh.auditoriumName, '');
    expect(fresh.otherExpenses, 0);
    expect(fresh.settingExpenses, 0);
    expect(fresh.taMultiplier, 3);
    expect(fresh.groupSize, 10);
    expect(fresh.groupGpay, isEmpty);
    expect(fresh.date.isAfter(DateTime(2026, 1, 5)), isTrue);
  });

  testWidgets('BUG-02 deleted active bill stays deleted', (t) async {
    await StorageService.saveBill(bill('delete-me'));
    await openShell(t);
    await StorageService.deleteBill('delete-me');
    await switchTab(t);
    expect(await StorageService.getAllBills(), isEmpty);
    await StorageService.saveBill(bill('delete-me')); // stale writer
    expect(await StorageService.getAllBills(), isEmpty);
  });

  testWidgets('BUG-09 blank draft is not saved', (t) async {
    await openShell(t);
    await switchTab(t);
    expect(await StorageService.getAllBills(), isEmpty);
  });

  testWidgets('BUG-09 stored empty event survives tab switch and restart', (t) async {
    final empty = CateringBill(
        id: 'kept', auditoriumName: '', date: DateTime(2026), staffList: [], groupGpay: {});
    await StorageService.saveBill(empty);
    await openShell(t);
    await switchTab(t);
    await t.pumpWidget(const SizedBox());
    await openShell(t);
    expect((await StorageService.getAllBills()).single.id, 'kept');
  });

  test('SEC-02 release is not debug signed and application ID is unchanged', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, isNot(contains('getByName("debug")')));
    expect(gradle, contains('applicationId = "com.example.billing"'));
  });

  test('QA-01 lock file covers direct dependencies and CI is pinned', () {
    final lock = File('pubspec.lock').readAsStringSync().replaceAll('\r\n', '\n');
    for (final name in ['supabase_flutter', 'file_picker', 'shared_preferences']) {
      expect(lock, contains('\n  $name:\n'), reason: 'run flutter pub get and commit');
    }
    for (final f in ['build-apk.yml', 'deploy.yml']) {
      final ci = File('.github/workflows/$f').readAsStringSync();
      expect(ci, contains("flutter-version: '3.47.5'"));
      expect(ci, contains('--enforce-lockfile'));
    }
  });
}
