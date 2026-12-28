import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'theme/app_theme.dart';
import 'widgets/premium_nav_bar.dart';
import 'widgets/splash_overlay.dart';
import 'models/staff_item.dart';
import 'models/catering_bill.dart';
import 'services/storage_service.dart';
import 'screens/reporting_screen.dart';
import 'screens/outing_screen.dart';
import 'screens/other_screen.dart';
import 'services/supabase_service.dart';
import 'services/theme_service.dart';
import 'screens/dashboard_screen.dart';
import 'screens/events_screen.dart';
import 'screens/calendar_screen.dart';
import 'screens/password_recovery_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Supabase is optional until the build is supplied with credentials.
  try { await SupabaseService.initialize(); } catch (_) { /* app remains usable offline */ }
  if (SupabaseService.isConfigured && SupabaseService.isInitialized) {
    SupabaseService.client.auth.onAuthStateChange.listen(
      (data) => _handlePasswordRecoveryEvent(data.event),
      onError: (Object error, StackTrace stackTrace) {},
    );
  }
  // If an authenticated session was restored, retry any locally queued cloud writes.
  unawaited(StorageService.flushPendingCloudSync());
  await ThemeService.load();
  runApp(const StaffBillingApp());
}

final GlobalKey<NavigatorState> _appNavigatorKey = GlobalKey<NavigatorState>();
bool _pendingPasswordRecovery = false;

void _handlePasswordRecoveryEvent(AuthChangeEvent event) {
  if (event != AuthChangeEvent.passwordRecovery) return;
  _pendingPasswordRecovery = true;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final navigator = _appNavigatorKey.currentState;
    if (navigator == null) return;
    _pendingPasswordRecovery = false;
    navigator.push(MaterialPageRoute<void>(builder: (_) => const PasswordRecoveryScreen()));
  });
}

class StaffBillingApp extends StatefulWidget {
  const StaffBillingApp({Key? key}) : super(key: key);

  @override
  State<StaffBillingApp> createState() => _StaffBillingAppState();
}

class _StaffBillingAppState extends State<StaffBillingApp> {
  @override
  void initState() {
    super.initState();
    if (_pendingPasswordRecovery) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handlePasswordRecoveryEvent(AuthChangeEvent.passwordRecovery));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeService.mode,
      builder: (context, mode, _) => MaterialApp(
        navigatorKey: _appNavigatorKey,
        title: 'Cater Pro', debugShowCheckedModeBanner: false,
        theme: AppTheme.build(Brightness.light),
        darkTheme: AppTheme.build(Brightness.dark),
        themeAnimationDuration: const Duration(milliseconds: 350),
        themeAnimationCurve: Curves.easeOutCubic,
        themeMode: mode,
        home: const SplashOverlay(child: MainNavigationShell()),
      ),
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({Key? key}) : super(key: key);

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> with SingleTickerProviderStateMixin {
  int _currentIndex = 1;
  late final AnimationController _pageFade =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 240), value: 1);
  late final Animation<double> _pageFadeCurve = CurvedAnimation(parent: _pageFade, curve: Curves.easeOutCubic);
  int _lastShownIndex = 1;
  Timer? _debounceSaveTimer;

  String currentBillId = DateTime.now().millisecondsSinceEpoch.toString();
  String auditoriumName = '';
  String eventName = '';
  int hostingCount = 0;
  DateTime eventDate = DateTime.now();
  double otherExpenses = 0.0;
  double settingExpenses = 0.0;
  List<Map<String, dynamic>> otherExpenseItems = [];
  double taMultiplier = 3.0;
  int groupSize = 10;
  final Map<int, String> groupGpay = {};
  final Map<String, int> retiredNumbers = {};

  final List<StaffItem> sharedBoysList = [];
  final List<StaffItem> sharedSpList = [];
  final List<StaffItem> sharedCpList = [];
  final List<StaffItem> sharedHostingList = [];
  final List<StaffItem> sharedHouseKeepingList = [];

  List<StaffItem> get _allStaff => [
        ...sharedBoysList,
        ...sharedSpList,
        ...sharedCpList,
        ...sharedHostingList,
        ...sharedHouseKeepingList,
      ];

  void _onEventEdited() {
    final bill = StorageService.editedEvent.value;
    if (!mounted || bill == null || bill.id != currentBillId) return;
    setState(() {
      auditoriumName = bill.auditoriumName;
      eventName = bill.eventName;
      hostingCount = bill.hostingCount;
      eventDate = bill.date;
    });
  }

  @override
  void initState() {
    super.initState();
    _restoreActiveBillFromStorage();
    StorageService.dataRevision.addListener(_onRestoredDataChanged);
    StorageService.editedEvent.addListener(_onEventEdited);
  }

  void _onRestoredDataChanged() {
    _debounceSaveTimer?.cancel();
    _restoreActiveBillFromStorage();
  }

  Future<void> _restoreActiveBillFromStorage() async {
    final active = await StorageService.getActiveBill();
    if (!mounted) return;
    if (active != null) {
      setState(() {
        currentBillId = active.id;
        auditoriumName = active.auditoriumName;
        eventName = active.eventName;
        hostingCount = active.hostingCount;
        eventDate = active.date;
        otherExpenses = active.otherExpenses;
        settingExpenses = active.settingExpenses;
        otherExpenseItems = active.otherExpenseItems.map((e) => Map<String, dynamic>.from(e)).toList();
        taMultiplier = active.taMultiplier;
        groupSize = active.groupSize;
        groupGpay.clear();
        groupGpay.addAll(active.groupGpay);
        retiredNumbers
          ..clear()
          ..addAll(active.retiredNumbers);

        sharedBoysList.clear();
        sharedBoysList.addAll(active.boys);
        sharedSpList.clear();
        sharedSpList.addAll(active.spList);
        sharedCpList.clear();
        sharedCpList.addAll(active.cpList);
        sharedHostingList.clear();
        sharedHostingList.addAll(active.hostingList);
        sharedHouseKeepingList.clear();
        sharedHouseKeepingList.addAll(active.houseKeepingList);
      });
    } else if (mounted) {
      setState(() {
        currentBillId = DateTime.now().millisecondsSinceEpoch.toString();
        auditoriumName = '';
        eventName = '';
        hostingCount = 0;
        eventDate = DateTime.now();
        otherExpenses = 0;
        settingExpenses = 0;
        otherExpenseItems = [];
        taMultiplier = 3.0;
        groupSize = 10;
        groupGpay.clear();
        retiredNumbers.clear();
        sharedBoysList.clear();
        sharedSpList.clear();
        sharedCpList.clear();
        sharedHostingList.clear();
        sharedHouseKeepingList.clear();
      });
    }
  }

  void _triggerAutoSave() {
    _debounceSaveTimer?.cancel();
    _debounceSaveTimer = Timer(const Duration(milliseconds: 300), () async {
      // Keep the wage breakdown saved by the Events screen; autosave used to erase it.
      final id = currentBillId;
      final stored = (await StorageService.getAllBills()).where((b) => b.id == id);
      if (id != currentBillId) return; // Bill switched while reading.
      final bill = CateringBill(
        spCpWageBreakdown: stored.isEmpty ? null : stored.first.spCpWageBreakdown,
        id: currentBillId,
        auditoriumName: auditoriumName.trim(),
        eventName: eventName.trim(),
        hostingCount: hostingCount,
        date: eventDate,
        otherExpenses: otherExpenses,
        settingExpenses: settingExpenses,
        otherExpenseItems: otherExpenseItems,
        taMultiplier: taMultiplier,
        groupSize: groupSize,
        staffList: _allStaff,
        groupGpay: groupGpay,
        retiredNumbers: retiredNumbers,
      );
      await StorageService.saveBill(bill);
    });
  }

  void _onListParsed(List<StaffItem> boys, List<StaffItem> sp, List<StaffItem> cp,
      List<StaffItem> hosting, List<StaffItem> houseKeeping) {
    // A roster made only of form-added staff is merged with the pasted list in
    // the same bill. Otherwise a pasted list starts a new bill, as before.
    final current = _allStaff;
    final merge = current.isNotEmpty && current.every((s) => s.isManual);

    void apply(String role, List<StaffItem> target, List<StaffItem> parsed) {
      final result = [...parsed];
      if (merge) {
        for (final manual in target) {
          final at = result.indexWhere((p) => !p.isManual && p.samePerson(manual));
          final top = result.fold<int>(retiredNumbers[role] ?? 0, (t, s) => s.index > t ? s.index : t);
          final index = at >= 0 ? result[at].index : top + 1;
          final copy = StaffItem.fromMap({...manual.toMap(), 'index': index});
          if (at >= 0) {
            result[at] = copy;
          } else {
            result.add(copy);
          }
        }
      }
      target
        ..clear()
        ..addAll(result);
    }

    setState(() {
      apply('boy', sharedBoysList, boys);
      apply('sp', sharedSpList, sp);
      apply('cp', sharedCpList, cp);
      apply('hosting', sharedHostingList, hosting);
      apply('housekeeping', sharedHouseKeepingList, houseKeeping);
      if (!merge) {
        currentBillId = DateTime.now().millisecondsSinceEpoch.toString();
        retiredNumbers.clear();
      }
    });
    _triggerAutoSave();
  }

  void _startNewWork() async {
    await StorageService.clearActiveBillTracking();
    setState(() {
      currentBillId = DateTime.now().millisecondsSinceEpoch.toString();
      auditoriumName = '';
      eventName = '';
      hostingCount = 0;
      eventDate = DateTime.now();
      otherExpenses = 0.0;
      settingExpenses = 0.0;
      otherExpenseItems = [];
      taMultiplier = 3.0;
      groupSize = 10;
      groupGpay.clear();
      retiredNumbers.clear();
      sharedBoysList.clear();
      sharedSpList.clear();
      sharedCpList.clear();
      sharedHostingList.clear();
      sharedHouseKeepingList.clear();
      _currentIndex = 1;
    });
  }

  void _loadExistingBillFromCalendar(CateringBill bill) {
    setState(() {
      currentBillId = bill.id;
      auditoriumName = bill.auditoriumName;
      eventName = bill.eventName;
      hostingCount = bill.hostingCount;
      eventDate = bill.date;
      otherExpenses = bill.otherExpenses;
      settingExpenses = bill.settingExpenses;
      otherExpenseItems = bill.otherExpenseItems.map((e) => Map<String, dynamic>.from(e)).toList();
      taMultiplier = bill.taMultiplier;
      groupSize = bill.groupSize;
      groupGpay.clear();
      groupGpay.addAll(bill.groupGpay);
      retiredNumbers
        ..clear()
        ..addAll(bill.retiredNumbers);

      sharedBoysList.clear();
      sharedBoysList.addAll(bill.boys);
      sharedSpList.clear();
      sharedSpList.addAll(bill.spList);
      sharedCpList.clear();
      sharedCpList.addAll(bill.cpList);
      sharedHostingList.clear();
      sharedHostingList.addAll(bill.hostingList);
      sharedHouseKeepingList.clear();
      sharedHouseKeepingList.addAll(bill.houseKeepingList);

      _currentIndex = 2;
    });
    _triggerAutoSave();
  }

  @override
  void dispose() {
    StorageService.dataRevision.removeListener(_onRestoredDataChanged);
    StorageService.editedEvent.removeListener(_onEventEdited);
    _debounceSaveTimer?.cancel();
    _pageFade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      DashboardScreen(
        onOpenEvents: () => setState(() => _currentIndex = 3),
        onOpenManage: () => setState(() => _currentIndex = 4),
        onOpenCalendar: () => setState(() => _currentIndex = 5),
      ),
      ReportingScreen(
        boysList: sharedBoysList,
        spList: sharedSpList,
        cpList: sharedCpList,
        hostingList: sharedHostingList,
        houseKeepingList: sharedHouseKeepingList,
        retiredNumbers: retiredNumbers,
        onListParsed: _onListParsed,
        onDataChanged: _triggerAutoSave,
        onStartNewWork: _startNewWork,
        onSubmitToOuting: () {
          _triggerAutoSave();
          setState(() => _currentIndex = 2);
        },
      ),
      OutingScreen(
        billId: currentBillId,
        auditoriumName: auditoriumName,
        eventName: eventName,
        hostingCount: hostingCount,
        eventDate: eventDate,
        otherExpenses: otherExpenses,
        settingExpenses: settingExpenses,
        otherExpenseItems: otherExpenseItems,
        multiplier: taMultiplier,
        groupSize: groupSize,
        groupGpay: groupGpay,
        boysList: sharedBoysList,
        spList: sharedSpList,
        cpList: sharedCpList,
        hostingList: sharedHostingList,
        houseKeepingList: sharedHouseKeepingList,
        onUpdateAuditorium: (val) {
          auditoriumName = val;
          _triggerAutoSave();
        },
        onUpdateDate: (val) {
          setState(() => eventDate = val);
          _triggerAutoSave();
        },
        onUpdateOtherExp: (val) {
          otherExpenses = val;
          _triggerAutoSave();
        },
        onUpdateSettingExp: (val) {
          settingExpenses = val;
          _triggerAutoSave();
        },
        onUpdateOtherExpenseItems: (items) {
          setState(() {
            otherExpenseItems = items.map((e) => Map<String, dynamic>.from(e)).toList();
            otherExpenses = otherExpenseItems.fold<double>(0, (sum, item) => sum + ((item['amount'] as num?)?.toDouble() ?? 0));
          });
          _triggerAutoSave();
        },
        onUpdateMultiplier: (val) {
          setState(() => taMultiplier = val);
          _triggerAutoSave();
        },
        onUpdateGroupSize: (val) {
          setState(() => groupSize = val);
          _triggerAutoSave();
        },
        onDataChanged: _triggerAutoSave,
      ),
      EventsScreen(
        onOpenBill: _loadExistingBillFromCalendar,
        onSelectBill: _loadExistingBillFromCalendar,
      ),
      OtherScreen(onOpenBill: _loadExistingBillFromCalendar),
      CalendarScreen(onSelectBill: _loadExistingBillFromCalendar),
    ];

    final selectedNavIndex = (_currentIndex == 4 || _currentIndex == 5) ? -1 : _currentIndex;

    if (_lastShownIndex != _currentIndex) {
      _lastShownIndex = _currentIndex;
      if (MediaQuery.of(context).disableAnimations) {
        _pageFade.value = 1;
      } else {
        _pageFade.forward(from: 0.35);
      }
    }

    return Scaffold(
      body: FadeTransition(
        opacity: _pageFadeCurve,
        child: IndexedStack(index: _currentIndex, children: pages),
      ),
      bottomNavigationBar: PremiumNavBar(
        selectedIndex: selectedNavIndex,
        items: const [
          PremiumNavItem(Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Dashboard'),
          PremiumNavItem(Icons.edit_note_rounded, Icons.edit_note_rounded, 'Reporting'),
          PremiumNavItem(Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Outing'),
          PremiumNavItem(Icons.event_note_outlined, Icons.event_note_rounded, 'Events'),
        ],
        onSelected: (i) {
          _triggerAutoSave();
          setState(() => _currentIndex = i);
        },
      ),
    );
  }
}
