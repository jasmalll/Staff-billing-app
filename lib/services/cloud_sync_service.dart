import 'package:intl/intl.dart';
import '../models/catering_bill.dart';
import 'advance_service.dart';
import 'storage_service.dart';
import 'supabase_service.dart';

/// Pull-then-push cloud synchronisation. The body of [syncLocalDataToCloud] is
/// the unchanged routine that previously lived in the Staff Directory screen,
/// moved here so the Settings screen can trigger the exact same sync.
class CloudSyncService {
  CloudSyncService._();

  static String _dateKey(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

  static Future<int> syncLocalDataToCloud() async {
    if (!SupabaseService.isSignedIn) {
      throw StateError('Not signed in to Supabase.');
    }
    // Pull first so a fresh device can recover cloud records before pushing its defaults.
    try {
      for (final bill in await SupabaseService.fetchBills()) {
        await StorageService.mergeCloudBill(bill);
      }
    } catch (_) { /* keep local data if the cloud archive cannot be read */ }
    try {
      final cloudInventory = await SupabaseService.fetchInventory();
      if (cloudInventory != null) await StorageService.mergeCloudInventory(cloudInventory);
    } catch (_) {}
    try {
      for (final settlement in await SupabaseService.fetchSettlements()) {
        await StorageService.mergeCloudSettlement(settlement);
      }
    } catch (_) {}
    // Advance ledger: conflict-free union by id (a void always wins). Kept
    // optional so a project that has not run the staff_advances migration yet
    // still syncs everything else; pending advances stay queued and retry.
    try {
      await AdvanceService.mergeFromCloud(await SupabaseService.fetchAdvances());
    } catch (_) {}
    // Staff pull is not optional: surface RLS/schema/network errors rather than
    // claiming that cloud sync succeeded when the remote directory was unreadable.
    final cloudStaff = await SupabaseService.fetchMasterStaff();
    for (final staff in cloudStaff) {
      await StorageService.mergeCloudMasterStaff(staff);
    }

    final latestByDate = <String, CateringBill>{};
    for (final bill in await StorageService.getAllBills()) {
      final key = _dateKey(bill.date);
      final previous = latestByDate[key];
      if (previous == null || bill.updatedAt.isAfter(previous.updatedAt)) latestByDate[key] = bill;
    }
    for (final bill in latestByDate.values) {
      try { await SupabaseService.syncBill(bill); } catch (_) { /* local copy remains intact */ }
    }
    try { await SupabaseService.syncInventory(await StorageService.getInventoryState()); } catch (_) {}
    for (final settlement in await StorageService.getAllSettlements()) {
      try { await SupabaseService.syncSettlement(settlement); } catch (_) {}
    }
    final localStaff = await StorageService.getMasterStaffDirectory();
    final syncedStaffCount = await SupabaseService.syncMasterStaffDirectory(localStaff);
    // Flush durable writes that previously failed or were made while offline/signed out.
    await StorageService.flushPendingCloudSync();

    // Read-after-write verification catches RLS, wrong-org, and incomplete uploads.
    final verifiedCloudStaff = await SupabaseService.fetchMasterStaff();
    if (verifiedCloudStaff.length < syncedStaffCount) {
      throw StateError('Upload returned success, but only ${verifiedCloudStaff.length} staff records are visible in the cloud. Expected at least $syncedStaffCount. Check organization_id and RLS policies.');
    }
    return syncedStaffCount;
  }
}
