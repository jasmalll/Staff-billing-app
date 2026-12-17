import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/advance_models.dart';
import '../models/calculation_model.dart';
import '../models/catering_bill.dart';
import '../models/other_models.dart';

/// Optional cloud layer. Local storage remains the source of truth until the
/// app is configured with a Supabase project URL/publishable key and a
/// supervisor signs in.
class SupabaseService {
  SupabaseService._();

  // Supabase configuration from GitHub Actions
  static const String _url =
      String.fromEnvironment('SUPABASE_URL');

  static const String _publishableKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');
  static bool _initialized = false;

  static bool get isConfigured {
    final uri = Uri.tryParse(_url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.path.isEmpty &&
        uri.query.isEmpty &&
        uri.fragment.isEmpty &&
        _publishableKey.isNotEmpty;
  }

  static bool get isInitialized => _initialized;
  static bool get isSignedIn =>
      _initialized && Supabase.instance.client.auth.currentSession != null;
  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> initialize() async {
    if (_initialized) return;

    // No credentials means intentional local/offline mode.
    if (_url.isEmpty && _publishableKey.isEmpty) return;

    if (!isConfigured) {
      throw StateError(
        'Invalid Supabase build configuration. SUPABASE_URL must be the '
        'HTTPS project root URL (without /rest/v1), and SUPABASE_ANON_KEY '
        'must contain the publishable/legacy anon key.',
      );
    }

    // supabase_flutter 2.x accepts the Supabase publishable key through its
    // legacy anonKey parameter. The key itself is not a service-role secret.
    await Supabase.initialize(url: _url, anonKey: _publishableKey);
    _initialized = true;
  }

  static Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    _requireInitialized();
    return client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  static Future<AuthResponse> signUp({
    required String email,
    required String password,
  }) async {
    _requireInitialized();
    return client.auth.signUp(email: email.trim(), password: password);
  }

  /// Sends a password-recovery email. Web returns to the GitHub Pages app;
  /// Android opens the installed app through its registered deep link.
  static Future<void> sendPasswordResetEmail(String email) async {
    _requireInitialized();
    final redirectTo = kIsWeb
        ? 'https://jasmalll.github.io/Flutter-Billing-App/'
        : 'com.example.billing://reset-password';
    await client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: redirectTo,
    );
  }

  /// Updates the password using the recovery session established by Supabase.
  static Future<void> updatePassword(String password) async {
    _requireInitialized();
    if (client.auth.currentSession == null) {
      throw StateError('Password recovery session expired. Request a new reset email.');
    }
    await client.auth.updateUser(UserAttributes(password: password));
  }

  static Future<void> signOut() async {
    _requireInitialized();
    await client.auth.signOut();
  }

  static Future<void> syncBill(CateringBill bill) async {
    if (!isSignedIn) return;
    final user = client.auth.currentUser!;
    final orgId = user.appMetadata['org_id'];
    if (orgId == null) {
      throw StateError(
        'Supabase user is missing org_id metadata; assign the supervisor '
        'organization before syncing.',
      );
    }
    await client.from('event_bills').upsert({
      'event_key': bill.id,
      'event_date': _dateOnly(bill.date),
      'auditorium_name': bill.auditoriumName,
      'bill_payload': bill.toMap(),
      'grand_total': bill.getAllTotalBill(bill.taMultiplier),
      'organization_id': orgId,
      'updated_at': bill.updatedAt.toUtc().toIso8601String(),
    }, onConflict: 'organization_id,event_key');
  }

  /// Upload one staff record. Errors are intentionally propagated to the caller.
  static Future<void> syncMasterStaff(Map<String, dynamic> staff) async {
    await syncMasterStaffDirectory([staff]);
  }

  /// Upload the complete local directory in one request and verify that the
  /// database returned every submitted row. Never silently treat sign-in as sync.
  static Future<int> syncMasterStaffDirectory(
    List<Map<String, dynamic>> staffDirectory,
  ) async {
    if (!isSignedIn) {
      throw StateError('Not signed in to Supabase. Sign in and try again.');
    }
    final orgId = _organizationId;
    final orgIdText = orgId?.toString().trim() ?? '';
    final uuidPattern = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$');
    if (!uuidPattern.hasMatch(orgIdText)) {
      throw StateError(
        'Cloud account is missing a valid app_metadata.org_id UUID. Set this trusted value in Supabase Auth for the supervisor account, then sign out and sign in again.',
      );
    }
    if (staffDirectory.isEmpty) return 0;

    final now = DateTime.now().toUtc().toIso8601String();
    final rows = <Map<String, dynamic>>[];
    final seenPhones = <String>{};
    for (final staff in staffDirectory) {
      final phone = (staff['phone']?.toString() ?? '').replaceAll(RegExp(r'\D'), '');
      if (phone.isEmpty) {
        throw StateError('A staff member has no phone number. Add a phone number before cloud sync.');
      }
      final normalizedPhone = phone.length == 12 && phone.startsWith('91')
          ? phone.substring(2)
          : (phone.length == 11 && phone.startsWith('0') ? phone.substring(1) : phone);
      if (!seenPhones.add(normalizedPhone)) {
        throw StateError('Duplicate staff phone number found: $normalizedPhone. Fix duplicates before syncing.');
      }
      final wageValue = staff['defaultWage'];
      final wage = wageValue is num
          ? wageValue.toDouble()
          : (double.tryParse(wageValue?.toString() ?? '') ?? 430.0);
      rows.add({
        'organization_id': orgIdText,
        'name': staff['name']?.toString().trim() ?? '',
        'phone': normalizedPhone,
        'default_wage': wage,
        'category': staff['category']?.toString() ?? 'BOY',
        'updated_at': staff['updatedAt']?.toString() ?? now,
      });
    }

    final savedRows = await client
        .from('master_staff')
        .upsert(rows, onConflict: 'organization_id,phone')
        .select('phone');
    if (savedRows.length != rows.length) {
      throw StateError('Supabase confirmed ${savedRows.length} of ${rows.length} staff records. Check table permissions and RLS policies.');
    }
    return savedRows.length;
  }

  static Future<void> syncInventory(InventoryState state) async {
    if (!isSignedIn) return;
    final orgId = _organizationId;
    if (orgId == null) {
      throw StateError('Supabase user is missing org_id metadata.');
    }
    await client.from('inventory_counts').upsert({
      'organization_id': orgId,
      'catalog_payload': state.toMap(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'organization_id');
  }

  static Future<void> syncSettlement(EventSettlement settlement) async {
    if (!isSignedIn) return;
    final orgId = _organizationId;
    if (orgId == null) {
      throw StateError('Supabase user is missing org_id metadata.');
    }
    await client.from('event_settlements').upsert({
      'event_date': settlement.eventDate,
      'organization_id': orgId,
      'settlement_payload': settlement.toMap(),
      'net_disbursed_total': settlement.totalDisbursed,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'organization_id,event_date');
  }

  /// Upserts one advance-ledger transaction. The (organization_id, id) key makes
  /// retries idempotent, so a transaction that is queued twice is stored once.
  static Future<void> syncAdvance(AdvanceTransaction txn) async {
    if (!isSignedIn) return;
    final orgId = _organizationId;
    if (orgId == null) {
      throw StateError('Supabase user is missing org_id metadata.');
    }
    await client.from('staff_advances').upsert({
      'id': txn.id,
      'organization_id': orgId,
      'staff_key': txn.staffKey,
      'txn_type': txn.type,
      'amount': txn.amount,
      'txn_date': _dateOnly(txn.date),
      'event_id': txn.eventId,
      'is_void': txn.isVoid,
      'payload': txn.toMap(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'organization_id,id');
  }

  static Future<List<AdvanceTransaction>> fetchAdvances() async {
    if (!isSignedIn) return [];
    final rows = await client.from('staff_advances').select('payload');
    final result = <AdvanceTransaction>[];
    for (final row in rows) {
      final payload = row['payload'];
      if (payload is Map) {
        try {
          result.add(
              AdvanceTransaction.fromMap(Map<String, dynamic>.from(payload)));
        } catch (_) {
          // Skip a malformed remote row instead of failing the whole pull.
        }
      }
    }
    return result;
  }

  static Future<void> deleteMasterStaff(String phone) async {
    if (!isSignedIn) return;
    final orgId = _organizationId;
    if (orgId == null) {
      throw StateError('Supabase user is missing org_id metadata.');
    }
    await client
        .from('master_staff')
        .delete()
        .eq('organization_id', orgId)
        .eq('phone', phone);
  }

  static Future<void> deleteBill(String billId) async {
    if (!isSignedIn) return;
    final orgId = _organizationId;
    if (orgId == null) {
      throw StateError('Supabase user is missing org_id metadata.');
    }
    await client
        .from('event_bills')
        .delete()
        .eq('organization_id', orgId)
        .eq('event_key', billId);
  }

  static Future<List<CateringBill>> fetchBills() async {
    if (!isSignedIn) return [];
    final rows = await client.from('event_bills').select('bill_payload');
    final result = <CateringBill>[];
    for (final row in rows) {
      final payload = row['bill_payload'];
      if (payload is Map) {
        try {
          result.add(CateringBill.fromMap(Map<String, dynamic>.from(payload)));
        } catch (_) {}
      }
    }
    return result;
  }

  static Future<InventoryState?> fetchInventory() async {
    if (!isSignedIn) return null;
    final row = await client
        .from('inventory_counts')
        .select('catalog_payload,updated_at')
        .limit(1)
        .maybeSingle();
    if (row == null || row['catalog_payload'] is! Map) return null;
    final payload = Map<String, dynamic>.from(row['catalog_payload'] as Map);
    payload.putIfAbsent('updatedAt', () => row['updated_at']?.toString());
    return InventoryState.fromJson(_encodeMap(payload));
  }

  static Future<List<EventSettlement>> fetchSettlements() async {
    if (!isSignedIn) return [];
    final rows =
        await client.from('event_settlements').select('settlement_payload');
    final result = <EventSettlement>[];
    for (final row in rows) {
      final payload = row['settlement_payload'];
      if (payload is Map) {
        try {
          result.add(
            EventSettlement.fromJson(
              _encodeMap(Map<String, dynamic>.from(payload)),
            ),
          );
        } catch (_) {}
      }
    }
    return result;
  }

  static Future<List<Map<String, dynamic>>> fetchMasterStaff() async {
    if (!isSignedIn) return [];
    final rows = await client
        .from('master_staff')
        .select('name,phone,default_wage,category,updated_at');
    return rows
        .map((row) => <String, dynamic>{
              'name': row['name'],
              'phone': row['phone'],
              'defaultWage': row['default_wage'],
              'category': row['category'],
              'updatedAt': row['updated_at'],
            })
        .toList();
  }

  static String _encodeMap(Map<String, dynamic> map) {
    // Avoid a dependency on a remote serializer; model factories use JSON for validation.
    return jsonEncode(map);
  }

  static dynamic get _organizationId {
    final user = client.auth.currentUser;
    return user?.appMetadata['org_id'];
  }

  static String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static void _requireInitialized() {
    if (!_initialized) {
      throw StateError(
        'Supabase is not initialized. Confirm the SUPABASE_URL and '
        'SUPABASE_ANON_KEY GitHub Actions secrets and rebuild the APK.',
      );
    }
  }
}
