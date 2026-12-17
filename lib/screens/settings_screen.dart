import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../constants/app_colors.dart';
import '../services/cloud_sync_service.dart';
import '../services/storage_service.dart';
import '../services/supabase_service.dart';
import '../services/theme_service.dart';
import 'password_recovery_screen.dart';
import '../widgets/animation_kit.dart';

/// Dedicated settings page. It only exposes actions that already exist in the
/// app: theme choice, JSON backup/restore, cloud account + sync status.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  int _pending = 0;

  @override
  void initState() {
    super.initState();
    _loadPending();
  }

  Future<void> _loadPending() async {
    try {
      final n = await StorageService.getPendingCloudSyncCount();
      if (mounted) setState(() => _pending = n);
    } catch (_) {}
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: error ? AppColors.danger : null),
    );
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final jsonStr = await StorageService.exportBackupJson();
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save staff billing backup',
        fileName: 'staff_billing_backup_$stamp.json',
        type: FileType.custom,
        allowedExtensions: const ['json'],
        bytes: bytes,
      );
      if (savedPath == null || savedPath.isEmpty) {
        _snack('Backup save cancelled. No data was changed.');
      } else {
        Haptics.success();
        _snack('Backup saved successfully: $savedPath');
      }
    } catch (e) {
      Haptics.error();
      _snack('Backup export failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore from backup?'),
        content: const Text('Choose a JSON backup file. Restoring replaces the data currently on this device with the contents of the file.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Choose file')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) throw Exception('The selected JSON file could not be read.');
      final success = await StorageService.restoreBackupJson(utf8.decode(bytes));
      if (!success) throw Exception('Invalid or unsupported backup JSON file.');
      Haptics.success();
      _snack('Backup restored. All open screens are refreshing from the restored data.');
    } catch (e) {
      Haptics.error();
      _snack('Restore failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword(String email) async {
    final normalized = email.trim();
    if (normalized.isEmpty) {
      _snack('Enter your Cloud Sync email first.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await SupabaseService.sendPasswordResetEmail(normalized);
      _snack('If an account exists for this email, a password reset link has been sent. Check your inbox and spam folder.');
    } catch (e) {
      _snack('Could not send reset email: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cloudAuth() async {
    if (!SupabaseService.isConfigured) {
      _snack('Supabase is not configured. Build with SUPABASE_URL and SUPABASE_ANON_KEY dart-defines first.');
      return;
    }
    if (SupabaseService.isSignedIn) {
      await SupabaseService.signOut();
      if (mounted) setState(() {});
      return;
    }
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supervisor sign in'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
          const SizedBox(height: 10),
          TextField(controller: passwordCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
        ]),
        actions: [
          TextButton(onPressed: () { Navigator.pop(ctx, false); _forgotPassword(emailCtrl.text); }, child: const Text('Forgot password?')),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign in')),
        ],
      ),
    );
    final email = emailCtrl.text.trim();
    final password = passwordCtrl.text;
    emailCtrl.dispose();
    passwordCtrl.dispose();
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await SupabaseService.signIn(email: email, password: password);
      await CloudSyncService.syncLocalDataToCloud();
      Haptics.success();
    } catch (error) {
      Haptics.error();
      _snack('Cloud sign-in/sync failed: $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
      _loadPending();
    }
  }

  Future<void> _syncNow() async {
    setState(() => _busy = true);
    try {
      final n = await CloudSyncService.syncLocalDataToCloud();
      Haptics.success();
      _snack('Cloud sync complete ($n staff records verified).');
    } catch (e) {
      Haptics.error();
      _snack('Cloud sync failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
      _loadPending();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final configured = SupabaseService.isConfigured;
    final signedIn = SupabaseService.isSignedIn;
    String? email;
    if (signedIn) {
      try { email = SupabaseService.client.auth.currentUser?.email; } catch (_) {}
    }
    final cloudLabel = !configured ? 'Offline mode' : (signedIn ? 'Connected' : 'Signed out');
    final cloudColor = !configured ? scheme.onSurfaceVariant : (signedIn ? AppColors.success : AppColors.warning);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Stack(children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
          children: [
            FadeSlideIn(index: 0, child: _Group(title: 'Appearance', children: [
              ValueListenableBuilder<ThemeMode>(
                valueListenable: ThemeService.mode,
                builder: (context, mode, _) => Padding(
                  padding: const EdgeInsets.all(14),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined, size: 18), label: Text('Light')),
                        ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined, size: 18), label: Text('Dark')),
                        ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.settings_brightness_outlined, size: 18), label: Text('System')),
                      ],
                      selected: {mode},
                      onSelectionChanged: (s) {
                        Haptics.tap();
                        ThemeService.setMode(s.first);
                      },
                    ),
                  ),
                ),
              ),
            ])),
            const SizedBox(height: 16),
            FadeSlideIn(index: 1, child: _Group(title: 'Backup & restore', children: [
              _Row(icon: Icons.file_upload_outlined, title: 'Export backup', subtitle: 'Save all data as a JSON file', onTap: _busy ? null : _export),
              const Divider(indent: 64),
              _Row(icon: Icons.folder_open_outlined, title: 'Restore backup', subtitle: 'Choose a saved JSON backup file', onTap: _busy ? null : _restore),
            ])),
            const SizedBox(height: 16),
            FadeSlideIn(index: 2, child: _Group(title: 'Account & cloud sync', children: [
              _Row(
                icon: signedIn ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                title: 'Cloud status',
                subtitle: signedIn ? (email ?? 'Signed in') : (configured ? 'Sign in to sync across devices' : 'This build has no Supabase credentials'),
                trailing: StatusBadge(label: cloudLabel, color: cloudColor),
              ),
              if (configured) ...[
                const Divider(indent: 64),
                _Row(icon: signedIn ? Icons.logout_rounded : Icons.login_rounded, title: signedIn ? 'Sign out' : 'Cloud sign in', subtitle: signedIn ? 'Local data stays on this device' : 'Supervisor account', onTap: _busy ? null : _cloudAuth),
              ],
              if (signedIn) ...[
                const Divider(indent: 64),
                _Row(icon: Icons.sync_rounded, title: 'Sync now', subtitle: _pending == 0 ? 'No changes waiting to upload' : '$_pending change${_pending == 1 ? '' : 's'} waiting to upload', onTap: _busy ? null : _syncNow),
              ],
            ])),
            const SizedBox(height: 16),
            FadeSlideIn(index: 3, child: const _Group(title: 'About', children: [
              _Row(icon: Icons.restaurant_menu_rounded, title: 'CaterPro', subtitle: 'Local-first catering staff billing & management'),
            ])),
          ],
        ),
        if (_busy) const Positioned(left: 0, right: 0, top: 0, child: LinearProgressIndicator(minHeight: 3)),
      ]),
    );
  }
}

class _Group extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Group({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(left: 6, bottom: 8),
        child: Text(title.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: scheme.onSurfaceVariant)),
      ),
      Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      ),
    ]);
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  const _Row({required this.icon, required this.title, required this.subtitle, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap == null ? null : () { Haptics.tap(); onTap!(); },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(color: scheme.primary.withValues(alpha: .11), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 20, color: scheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          ])),
          if (trailing != null) trailing!
          else if (onTap != null) Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ]),
      ),
    );
  }
}
