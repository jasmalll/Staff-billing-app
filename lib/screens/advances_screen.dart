import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../constants/app_colors.dart';
import '../models/advance_models.dart';
import '../models/catering_bill.dart';
import '../services/advance_service.dart';
import '../services/storage_service.dart';

String _money(num value) => '₹${NumberFormat('#,##,##0.##').format(value)}';
String _day(DateTime d) => DateFormat('dd MMM yyyy').format(d);
double? _parseAmount(String text) =>
    double.tryParse(text.trim().replaceAll(',', ''));

String? _amountValidator(String? text) {
  final v = _parseAmount(text ?? '');
  if (v == null) return 'Enter an amount';
  if (v <= 0) return 'Must be greater than zero';
  if (v > AdvanceService.maxAmount) return 'Amount is too large';
  if ((v * 100 - (v * 100).roundToDouble()).abs() > 1e-6) {
    return 'Maximum two decimal places';
  }
  return null;
}

void _toast(BuildContext context, String message, {bool error = false}) {
  if (!context.mounted) return;
  _toastOn(ScaffoldMessenger.of(context), Theme.of(context).colorScheme, message, error: error);
}

/// Use when the originating dialog/sheet is about to close: the messenger and
/// scheme are captured first so the snackbar never depends on a dead context.
void _toastOn(ScaffoldMessengerState messenger, ColorScheme scheme, String message, {bool error = false}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? scheme.errorContainer : null,
      behavior: SnackBarBehavior.floating,
    ));
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
      ],
    ),
  );
  return ok == true;
}

class StaffPick {
  final String key;
  final String name;
  const StaffPick(this.key, this.name);
}

List<StaffPick> _picksFrom(List<Map<String, dynamic>> directory) {
  final picks = <StaffPick>[];
  for (final s in directory) {
    final key = StorageService.normalizePhone(s['phone']?.toString() ?? '');
    if (key.isEmpty) continue;
    picks.add(StaffPick(key, s['name']?.toString() ?? key));
  }
  picks.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return picks;
}

// ============================================================ list screen

class AdvancesScreen extends StatefulWidget {
  const AdvancesScreen({super.key});

  @override
  State<AdvancesScreen> createState() => _AdvancesScreenState();
}

class _AdvancesScreenState extends State<AdvancesScreen> {
  bool _loading = true;
  String? _error;
  List<AdvanceSummary> _summaries = [];
  List<StaffPick> _directory = [];
  bool _onlyOutstanding = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    AdvanceService.revision.addListener(_load);
    StorageService.dataRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    AdvanceService.revision.removeListener(_load);
    StorageService.dataRevision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = _summaries.isEmpty; _error = null; });
    try {
      final all = await AdvanceService.loadAll();
      final directory = await StorageService.getMasterStaffDirectory();
      if (!mounted) return;
      setState(() {
        _summaries = AdvanceCalculator.summaries(all);
        _directory = _picksFrom(directory);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = _query.trim().toLowerCase();
    final shown = _summaries.where((s) {
      if (_onlyOutstanding && s.balance <= 0) return false;
      return q.isEmpty || s.staffName.toLowerCase().contains(q) || s.staffKey.contains(q);
    }).toList();
    final totalOutstanding = _summaries.fold(0.0, (a, s) => a + (s.balance > 0 ? s.balance : 0));
    final totalAdvanced = _summaries.fold(0.0, (a, s) => a + s.totalAdvanced);
    final totalRecovered = _summaries.fold(0.0, (a, s) => a + s.totalDeducted);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff Advances', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _directory.isEmpty && !_loading
            ? () => _toast(context, 'Add staff with a phone number in the Staff Directory first.', error: true)
            : () async {
                final saved = await _showAdvanceForm(context, directory: _directory);
                if (saved == true) await _load();
              },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New advance'),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _ErrorState(message: _error!, onRetry: _load)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [
                      Row(children: [
                        Expanded(child: _StatTile(label: 'Outstanding', value: _money(totalOutstanding), icon: Icons.account_balance_wallet_outlined, emphasize: true)),
                        const SizedBox(width: 10),
                        Expanded(child: _StatTile(label: 'Total advanced', value: _money(totalAdvanced), icon: Icons.north_east_rounded)),
                      ]),
                      const SizedBox(height: 10),
                      _StatTile(label: 'Recovered from wages', value: _money(totalRecovered), icon: Icons.south_west_rounded),
                      const SizedBox(height: 14),
                      TextField(
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: 'Search name or phone',
                          prefixIcon: const Icon(Icons.search_rounded),
                          filled: true,
                          fillColor: scheme.surface,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        ChoiceChip(label: const Text('With balance'), selected: _onlyOutstanding, onSelected: (_) => setState(() => _onlyOutstanding = true)),
                        ChoiceChip(label: const Text('All history'), selected: !_onlyOutstanding, onSelected: (_) => setState(() => _onlyOutstanding = false)),
                      ]),
                      const SizedBox(height: 8),
                      if (shown.isEmpty)
                        _EmptyState(
                          icon: _summaries.isEmpty ? Icons.payments_outlined : Icons.search_off_rounded,
                          title: _summaries.isEmpty ? 'No advances yet' : 'Nothing to show',
                          body: _summaries.isEmpty
                              ? 'Tap “New advance” to record money given to a staff member.'
                              : (_onlyOutstanding ? 'No staff currently owe an advance. Switch to “All history” to see settled accounts.' : 'No staff match your search.'),
                        )
                      else
                        ...shown.map((s) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _SummaryCard(
                                summary: s,
                                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                                  builder: (_) => StaffAdvanceDetailScreen(staffKey: s.staffKey, staffName: s.staffName, directory: _directory),
                                )),
                              ),
                            )),
                    ],
                  ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final AdvanceSummary summary;
  final VoidCallback onTap;
  const _SummaryCard({required this.summary, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final negative = summary.balance < 0;
    final owes = summary.balance > 0;
    final color = negative ? AppColors.dangerText(context) : owes ? AppColors.warning : AppColors.successText(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .03), blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: Row(children: [
          CircleAvatar(
            backgroundColor: color.withValues(alpha: .12),
            child: Text(summary.staffName.isEmpty ? '?' : summary.staffName[0].toUpperCase(), style: TextStyle(color: color, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(summary.staffName.isEmpty ? summary.staffKey : summary.staffName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 2),
              Text('Advanced ${_money(summary.totalAdvanced)} · Recovered ${_money(summary.totalDeducted)}', style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
              if (negative) Text('Recovered more than advanced — review', style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w700)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_money(summary.balance), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: color)),
            Text(owes ? 'owes' : negative ? 'review' : 'settled', style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant)),
          ]),
        ]),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool emphasize;
  const _StatTile({required this.label, required this.value, required this.icon, this.emphasize = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = emphasize ? Colors.white : scheme.onSurface;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: emphasize ? AppColors.primarySurfaceColor(context) : scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: emphasize ? null : Border.all(color: scheme.outlineVariant),
      ),
      child: Row(children: [
        Icon(icon, color: emphasize ? Colors.white70 : scheme.onSurfaceVariant, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 11.5, color: emphasize ? Colors.white70 : scheme.onSurfaceVariant)),
            const SizedBox(height: 2),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: fg))),
          ]),
        ),
      ]),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _EmptyState({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
      child: Column(children: [
        Icon(icon, size: 44, color: scheme.outline),
        const SizedBox(height: 10),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 4),
        Text(body, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
      ]),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.error_outline_rounded, size: 44, color: AppColors.dangerText(context)),
            const SizedBox(height: 10),
            const Text('Could not load advances', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ]),
        ),
      );
}

// ================================================================== forms

/// Bottom sheet to give an advance. Returns true when a transaction was saved.
Future<bool?> _showAdvanceForm(
  BuildContext context, {
  required List<StaffPick> directory,
  StaffPick? preset,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _AdvanceForm(directory: directory, preset: preset),
  );
}

class _AdvanceForm extends StatefulWidget {
  final List<StaffPick> directory;
  final StaffPick? preset;
  const _AdvanceForm({required this.directory, this.preset});

  @override
  State<_AdvanceForm> createState() => _AdvanceFormState();
}

class _AdvanceFormState extends State<_AdvanceForm> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  StaffPick? _staff;
  DateTime _date = DateTime.now();
  String _method = AdvancePaymentMethod.all.first;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _staff = widget.preset;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickStaff() async {
    final picked = await showModalBottomSheet<StaffPick>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StaffPicker(directory: widget.directory),
    );
    if (picked != null) setState(() => _staff = picked);
  }

  Future<void> _save() async {
    if (_saving) return; // blocks a second tap while the first is in flight
    if (_staff == null) {
      setState(() => _error = 'Choose a staff member.');
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = _parseAmount(_amountCtrl.text)!;
    final ok = await _confirm(context,
        title: 'Give advance?',
        body: '${_money(amount)} to ${_staff!.name} by $_method on ${_day(_date)}.',
        action: 'Save advance');
    if (!ok || !mounted) return;
    setState(() { _saving = true; _error = null; });
    try {
      await AdvanceService.addAdvance(
        staffKey: _staff!.key,
        staffName: _staff!.name,
        amount: amount,
        date: _date,
        method: _method,
        description: _descCtrl.text,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final scheme = Theme.of(context).colorScheme;
      final name = _staff!.name;
      Navigator.of(context).pop(true);
      _toastOn(messenger, scheme, 'Advance of ${_money(amount)} saved for $name.');
    } on AdvanceException catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.message; });
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = 'Could not save: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Give advance', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
              leading: const Icon(Icons.person_outline_rounded),
              title: Text(_staff?.name ?? 'Choose staff member'),
              subtitle: _staff == null ? null : Text(_staff!.key),
              trailing: widget.preset == null ? const Icon(Icons.keyboard_arrow_down_rounded) : null,
              onTap: widget.preset == null ? _pickStaff : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount (₹)', border: OutlineInputBorder()),
              validator: _amountValidator,
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
              leading: const Icon(Icons.event_outlined),
              title: Text(_day(_date)),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                );
                if (picked != null) setState(() => _date = picked);
              },
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final m in AdvancePaymentMethod.all)
                ChoiceChip(label: Text(m), selected: _method == m, onSelected: (_) => setState(() => _method = m)),
            ]),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Description (optional)', border: OutlineInputBorder()),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: TextStyle(color: AppColors.dangerText(context), fontWeight: FontWeight.w600)),
              ),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save advance'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class StaffPicker extends StatefulWidget {
  final List<StaffPick> directory;
  const StaffPicker({required this.directory});

  @override
  State<StaffPicker> createState() => StaffPickerState();
}

class StaffPickerState extends State<StaffPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = widget.directory.where((s) => q.isEmpty || s.name.toLowerCase().contains(q) || s.key.contains(q)).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * .7,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(hintText: 'Search staff', prefixIcon: Icon(Icons.search_rounded), border: OutlineInputBorder()),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const _EmptyState(icon: Icons.person_search_outlined, title: 'No staff found', body: 'Only staff with a phone number can receive tracked advances.')
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) => ListTile(
                    leading: const Icon(Icons.person_outline_rounded),
                    title: Text(list[i].name),
                    subtitle: Text(list[i].key),
                    onTap: () => Navigator.pop(context, list[i]),
                  ),
                ),
        ),
      ]),
    );
  }
}

// ============================================================ detail screen

class StaffAdvanceDetailScreen extends StatefulWidget {
  final String staffKey;
  final String staffName;
  final List<StaffPick> directory;
  const StaffAdvanceDetailScreen({super.key, required this.staffKey, required this.staffName, required this.directory});

  @override
  State<StaffAdvanceDetailScreen> createState() => _StaffAdvanceDetailScreenState();
}

class _StaffAdvanceDetailScreenState extends State<StaffAdvanceDetailScreen> {
  bool _loading = true;
  String? _error;
  List<AdvanceTransaction> _txns = [];

  StaffPick get _pick => StaffPick(widget.staffKey, widget.staffName);

  @override
  void initState() {
    super.initState();
    AdvanceService.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    AdvanceService.revision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await AdvanceService.transactionsFor(widget.staffKey);
      if (!mounted) return;
      setState(() { _txns = list; _loading = false; _error = null; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = e.toString(); });
    }
  }

  AdvanceSummary? get _summary {
    final list = AdvanceCalculator.summaries(_txns);
    return list.isEmpty ? null : list.first;
  }

  Future<void> _giveAdvance() async {
    await _showAdvanceForm(context, directory: widget.directory, preset: _pick);
  }

  Future<void> _settleWage() async {
    final outstanding = AdvanceCalculator.balanceFor(_txns);
    if (outstanding <= 0) {
      _toast(context, 'No outstanding advance to deduct.', error: true);
      return;
    }
    final bills = await StorageService.getAllBills();
    if (!mounted) return;
    final candidates = bills
        .where((b) => AdvanceService.grossPayableFor(b, widget.staffKey) > 0)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    if (candidates.isEmpty) {
      _toast(context, 'No events found where ${widget.staffName} was marked present with a wage payable.', error: true);
      return;
    }
    final bill = await showModalBottomSheet<CateringBill>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * .65,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text('Choose the event to settle', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          Expanded(
            child: ListView.builder(
              itemCount: candidates.length,
              itemBuilder: (_, i) {
                final b = candidates[i];
                final done = AdvanceService.activeDeduction(_txns, eventId: b.id, staffKey: widget.staffKey) != null;
                return ListTile(
                  title: Text(b.auditoriumName.isEmpty ? (b.eventName.isEmpty ? 'Catering event' : b.eventName) : b.auditoriumName),
                  subtitle: Text('${_day(b.date)} · wage payable ${_money(AdvanceService.grossPayableFor(b, widget.staffKey))}'),
                  trailing: done ? const Chip(label: Text('Deducted')) : const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(ctx, b),
                );
              },
            ),
          ),
        ]),
      ),
    );
    if (bill == null || !mounted) return;
    if (AdvanceService.activeDeduction(_txns, eventId: bill.id, staffKey: widget.staffKey) != null) {
      _toast(context, 'An advance deduction is already recorded for this event. Void it in the history below to change it.', error: true);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => _SettleDialog(
        bill: bill,
        staffKey: widget.staffKey,
        staffName: widget.staffName,
        outstanding: outstanding,
        gross: AdvanceService.grossPayableFor(bill, widget.staffKey),
      ),
    );
  }

  Future<void> _adjust() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _AdjustDialog(staffKey: widget.staffKey, staffName: widget.staffName),
    );
  }

  Future<void> _void(AdvanceTransaction t) async {
    final reasonCtrl = TextEditingController();
    final byCtrl = TextEditingController();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Void this transaction?'),
        content: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${AdvanceType.label(t.type)} of ${_money(t.amount)} will stay in history but stop counting toward the balance.'),
            const SizedBox(height: 10),
            TextFormField(controller: byCtrl, decoration: const InputDecoration(labelText: 'Authorised by'), validator: (v) => (v ?? '').trim().length < 2 ? 'Enter a name' : null),
            TextFormField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason'), validator: (v) => (v ?? '').trim().length < 5 ? 'Give a short reason' : null),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (key.currentState?.validate() ?? false) Navigator.pop(ctx, true); }, child: const Text('Void')),
        ],
      ),
    );
    final reason = reasonCtrl.text;
    final by = byCtrl.text;
    reasonCtrl.dispose();
    byCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await AdvanceService.voidTransaction(id: t.id, reason: reason, voidedBy: by);
      _toast(context, 'Transaction voided.');
    } on AdvanceException catch (e) {
      _toast(context, e.message, error: true);
    } catch (e) {
      _toast(context, 'Could not void: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = _summary;
    final balance = s?.balance ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(widget.staffName.isEmpty ? widget.staffKey : widget.staffName, style: const TextStyle(fontWeight: FontWeight.w800))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _ErrorState(message: _error!, onRetry: _load)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
                      _StatTile(label: 'Outstanding advance', value: _money(balance), icon: Icons.account_balance_wallet_outlined, emphasize: true),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(child: _StatTile(label: 'Received', value: _money(s?.totalAdvanced ?? 0), icon: Icons.north_east_rounded)),
                        const SizedBox(width: 10),
                        Expanded(child: _StatTile(label: 'Recovered', value: _money(s?.totalDeducted ?? 0), icon: Icons.south_west_rounded)),
                      ]),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        FilledButton.icon(onPressed: _giveAdvance, icon: const Icon(Icons.add_rounded), label: const Text('Give advance')),
                        FilledButton.tonalIcon(onPressed: _settleWage, icon: const Icon(Icons.price_check_rounded), label: const Text('Deduct from wage')),
                        OutlinedButton.icon(onPressed: _adjust, icon: const Icon(Icons.tune_rounded), label: const Text('Adjust')),
                      ]),
                      const SizedBox(height: 18),
                      const Text('History', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      if (_txns.isEmpty)
                        const _EmptyState(icon: Icons.history_rounded, title: 'No transactions', body: 'Advances and deductions for this staff member will appear here.')
                      else
                        ..._txns.map((t) => _TxnTile(txn: t, onVoid: t.isVoid ? null : () => _void(t), scheme: scheme)),
                    ],
                  ),
      ),
    );
  }
}

class _TxnTile extends StatelessWidget {
  final AdvanceTransaction txn;
  final VoidCallback? onVoid;
  final ColorScheme scheme;
  const _TxnTile({required this.txn, required this.onVoid, required this.scheme});

  @override
  Widget build(BuildContext context) {
    final plus = txn.signedAmount > 0;
    final color = txn.isVoid ? scheme.outline : plus ? AppColors.warning : AppColors.successText(context);
    final style = TextStyle(decoration: txn.isVoid ? TextDecoration.lineThrough : null, color: txn.isVoid ? scheme.outline : null);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: scheme.outlineVariant)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(plus ? Icons.north_east_rounded : Icons.south_west_rounded, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(AdvanceType.label(txn.type), style: style.copyWith(fontWeight: FontWeight.w700)),
            Text('${_day(txn.date)} · ${txn.method}', style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
            if (txn.description.isNotEmpty) Text(txn.description, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            if (txn.authorizedBy.isNotEmpty) Text('Authorised by ${txn.authorizedBy}', style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
            if (txn.isVoid) Text('Voided${txn.voidedBy.isEmpty ? '' : ' by ${txn.voidedBy}'}: ${txn.voidReason}', style: TextStyle(fontSize: 11.5, color: AppColors.dangerText(context))),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${plus ? '+' : '−'}${_money(txn.amount)}', style: style.copyWith(fontWeight: FontWeight.w800, color: color)),
          if (onVoid != null) TextButton(onPressed: onVoid, style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, minimumSize: const Size(0, 28)), child: const Text('Void')),
        ]),
      ]),
    );
  }
}

// ========================================================= settle + adjust

class _SettleDialog extends StatefulWidget {
  final CateringBill bill;
  final String staffKey;
  final String staffName;
  final double outstanding;
  final double gross;
  const _SettleDialog({required this.bill, required this.staffKey, required this.staffName, required this.outstanding, required this.gross});

  @override
  State<_SettleDialog> createState() => _SettleDialogState();
}

class _SettleDialogState extends State<_SettleDialog> {
  late final TextEditingController _ctrl;
  bool _saving = false;
  String? _error;

  double get _limit => AdvanceCalculator.maxDeduction(grossPayable: widget.gross, outstanding: widget.outstanding);

  @override
  void initState() {
    super.initState();
    final v = _limit;
    _ctrl = TextEditingController(text: v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  WageSettlementPreview? get _preview {
    final v = _parseAmount(_ctrl.text);
    if (v == null) return null;
    try {
      return AdvanceCalculator.previewSettlement(grossPayable: widget.gross, outstanding: widget.outstanding, requestedDeduction: v);
    } on ArgumentError {
      return null;
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final amount = _parseAmount(_ctrl.text);
    final problem = _amountValidator(_ctrl.text);
    if (amount == null || problem != null) {
      setState(() => _error = problem ?? 'Enter an amount');
      return;
    }
    final label = '${widget.bill.auditoriumName.isEmpty ? (widget.bill.eventName.isEmpty ? 'Catering event' : widget.bill.eventName) : widget.bill.auditoriumName} · ${_day(widget.bill.date)}';
    final ok = await _confirm(context,
        title: 'Record deduction?',
        body: '${_money(amount)} will be recovered from ${widget.staffName}’s wage for $label. This cannot be applied to the same event twice.',
        action: 'Record');
    if (!ok || !mounted) return;
    setState(() { _saving = true; _error = null; });
    try {
      await AdvanceService.recordDeduction(
        staffKey: widget.staffKey,
        staffName: widget.staffName,
        eventId: widget.bill.id,
        eventDate: DateFormat('yyyy-MM-dd').format(widget.bill.date),
        eventLabel: label,
        grossPayable: widget.gross,
        amount: amount,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final scheme = Theme.of(context).colorScheme;
      Navigator.of(context).pop();
      _toastOn(messenger, scheme, 'Deducted ${_money(amount)}. Pay ${_money(widget.gross - amount)} to ${widget.staffName}.');
    } on AdvanceException catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.message; });
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = 'Could not save: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    return AlertDialog(
      title: const Text('Deduct advance from wage'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _line('Wage payable for event', _money(widget.gross)),
          _line('Outstanding advance', _money(widget.outstanding)),
          const SizedBox(height: 8),
          TextField(
            controller: _ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(labelText: 'Deduct now (max ${_money(_limit)})', border: const OutlineInputBorder(), errorText: _error),
          ),
          const SizedBox(height: 10),
          if (p != null) ...[
            _line('Amount to pay staff', _money(p.netPayable), bold: true),
            _line('Advance left after this', _money(p.outstandingAfter)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Record')),
      ],
    );
  }

  Widget _line(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(a)),
          Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
        ]),
      );
}

class _AdjustDialog extends StatefulWidget {
  final String staffKey;
  final String staffName;
  const _AdjustDialog({required this.staffKey, required this.staffName});

  @override
  State<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends State<_AdjustDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _byCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _increase = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _byCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    final amount = _parseAmount(_amountCtrl.text)!;
    final ok = await _confirm(context,
        title: 'Apply adjustment?',
        body: '${_increase ? 'Increase' : 'Reduce'} ${widget.staffName}’s outstanding advance by ${_money(amount)}. This is recorded with your name and reason.',
        action: 'Apply');
    if (!ok || !mounted) return;
    setState(() { _saving = true; _error = null; });
    try {
      await AdvanceService.addAdjustment(
        staffKey: widget.staffKey,
        staffName: widget.staffName,
        amount: amount,
        increase: _increase,
        authorizedBy: _byCtrl.text,
        reason: _reasonCtrl.text,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final scheme = Theme.of(context).colorScheme;
      Navigator.of(context).pop();
      _toastOn(messenger, scheme, 'Adjustment recorded.');
    } on AdvanceException catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.message; });
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = 'Could not save: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Manual adjustment'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Wrap(spacing: 8, children: [
              ChoiceChip(label: const Text('Reduce balance'), selected: !_increase, onSelected: (_) => setState(() => _increase = false)),
              ChoiceChip(label: const Text('Increase balance'), selected: _increase, onSelected: (_) => setState(() => _increase = true)),
            ]),
            const SizedBox(height: 8),
            TextFormField(controller: _amountCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount (₹)'), validator: _amountValidator),
            TextFormField(controller: _byCtrl, decoration: const InputDecoration(labelText: 'Authorised by'), validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the approver’s name' : null),
            TextFormField(controller: _reasonCtrl, decoration: const InputDecoration(labelText: 'Reason'), validator: (v) => (v ?? '').trim().length < 5 ? 'Give a short reason' : null),
            if (_error != null)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: AppColors.dangerText(context), fontWeight: FontWeight.w600))),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Apply')),
      ],
    );
  }
}
