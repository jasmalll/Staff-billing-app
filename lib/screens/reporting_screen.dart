import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../models/staff_item.dart';
import '../widgets/staff_row_item.dart';
import '../services/storage_service.dart';
import 'settings_screen.dart';

class ReportingScreen extends StatefulWidget {
  final List<StaffItem> boysList;
  final List<StaffItem> spList;
  final List<StaffItem> cpList;
  final List<StaffItem> hostingList;
  final List<StaffItem> houseKeepingList;
  final Function(List<StaffItem>, List<StaffItem>, List<StaffItem>, List<StaffItem>, List<StaffItem>) onListParsed;
  final VoidCallback onDataChanged;
  final VoidCallback onStartNewWork;
  final VoidCallback onSubmitToOuting;
  final Map<String, int>? retiredNumbers;

  const ReportingScreen({
    Key? key,
    required this.boysList,
    required this.spList,
    required this.cpList,
    required this.hostingList,
    required this.houseKeepingList,
    required this.onListParsed,
    required this.onDataChanged,
    required this.onStartNewWork,
    required this.onSubmitToOuting,
    this.retiredNumbers,
  }) : super(key: key);

  @override
  State<ReportingScreen> createState() => _ReportingScreenState();
}

class _ReportingScreenState extends State<ReportingScreen> {
  late final Map<String, int> _retired = widget.retiredNumbers ?? {};

  Future<void> _parseListInput(String text) async {
    List<StaffItem> bList = [];
    List<StaffItem> sList = [];
    List<StaffItem> cList = [];
    List<StaffItem> hList = [];
    List<StaffItem> kList = [];

    final lines = text.split('\n');
    String currentRole = 'boy';

    int bIdx = 1;
    int sIdx = 1;
    int cIdx = 1;

    for (var rawLine in lines) {
      String line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.toLowerCase() == 'sp' || line.toLowerCase().startsWith('sp ')) {
        currentRole = 'sp';
        continue;
      }
      if (line.toLowerCase() == 'cp' || line.toLowerCase().startsWith('cp ')) {
        currentRole = 'cp';
        continue;
      }

      final header = RegExp(r'^\*?\s*(hosting|house[\s-]*keeping)\s*(staff)?\s*[:\-]?\s*\*?\s*[:\-]?$', caseSensitive: false)
          .firstMatch(line);
      if (header != null) {
        currentRole = header.group(1)!.toLowerCase() == 'hosting' ? 'hosting' : 'housekeeping';
        continue;
      }

      line = line.replaceAll('👉🏻', '').replaceAll('👉', '').trim();

      if (currentRole == 'boy' || currentRole == 'hosting' || currentRole == 'housekeeping') {
        final target = currentRole == 'boy' ? bList : (currentRole == 'hosting' ? hList : kList);
        String clean = line;
        if (RegExp(r'^\d+[\.\)]').hasMatch(clean)) {
          clean = clean.replaceFirst(RegExp(r'^\d+[\.\)]'), '').trim();
        }

        String name = clean;
        String phone = '';

        final phoneMatch = RegExp(r'(\+?\d[\d\s-]{7,}\d)').firstMatch(clean);
        if (phoneMatch != null) {
          phone = phoneMatch.group(0)!.trim();
          name = clean.replaceFirst(phone, '').replaceAll(';', '').trim();
        } else {
          name = clean.replaceAll(';', '').trim();
        }

        final index = currentRole == 'boy' ? bIdx++ : target.length + 1;
        target.add(StaffItem(
          index: index,
          name: name.isEmpty ? 'Staff ${index + 1}' : name,
          phone: phone,
          role: currentRole,
          attendance: '',
        ));
      } else if (currentRole == 'sp') {
        sList.add(StaffItem(
          index: sIdx++,
          name: line.replaceAll(';', '').trim(),
          phone: '',
          role: 'sp',
          attendance: '',
        ));
      } else if (currentRole == 'cp') {
        cList.add(StaffItem(
          index: cIdx++,
          name: line.replaceAll(';', '').trim(),
          phone: '',
          role: 'cp',
          attendance: '',
        ));
      }
    }

    // Directory wage matching: Boys require both name and phone; SP/CP
    // require a case-insensitive name match within the same category.
    final directory = await StorageService.getMasterStaffDirectory();
    String normName(String value) => value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    String normCategory(String value) {
      final v = value.trim().toLowerCase();
      if (v == 'sp') return 'sp';
      if (v == 'cp') return 'cp';
      if (v == 'hosting' || v == 'housekeeping') return v;
      return 'boy';
    }
    for (final staff in [...bList, ...sList, ...cList, ...hList, ...kList]) {
      final role = normCategory(staff.role);
      final match = directory.where((saved) {
        if (normCategory(saved['category']?.toString() ?? 'boy') != role) return false;
        if (normName(saved['name']?.toString() ?? '') != normName(staff.name)) return false;
        if (role == 'boy') {
          return StorageService.normalizePhone(saved['phone']?.toString() ?? '') ==
              StorageService.normalizePhone(staff.phone) && staff.phone.trim().isNotEmpty;
        }
        return true;
      }).toList();
      // Never apply an ambiguous match (duplicate SP/CP names).
      if (match.length == 1) {
        final wage = (match.first['defaultWage'] as num?)?.toDouble();
        if (wage != null) staff.suggestedWage = wage;
      }
    }
    if (!mounted) return;
    widget.onListParsed(bList, sList, cList, hList, kList);
    setState(() {});
  }

  Future<void> _showManpowerDirectory() async {
    final staff = await StorageService.getMasterStaffDirectory();
    if (!mounted) return;
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text('Manpower directory'),
      content: SizedBox(width: 380, child: staff.isEmpty
        ? Text('No saved manpower yet. Add staff in Other → Overview → Manpower.')
        : ListView.separated(shrinkWrap: true, itemCount: staff.length, separatorBuilder: (_, __) => Divider(height: 1), itemBuilder: (ctx, i) {
          final row = staff[i];
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(row['name']?.toString() ?? '', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${row['category'] ?? 'BOY'} · ${row['phone'] ?? ''}'),
            trailing: Text('₹${((row['defaultWage'] as num?) ?? 430).toStringAsFixed(0)}', style: TextStyle(fontWeight: FontWeight.w800)),
          );
        })),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Close')),
        ElevatedButton(
          onPressed: () {
            var updated = 0;
            for (final item in [...widget.boysList, ...widget.spList, ...widget.cpList, ...widget.hostingList, ...widget.houseKeepingList]) {
              final wage = item.suggestedWage;
              if (wage != null) {
                item.wage = wage;
                item.suggestedWage = null;
                updated++;
              }
            }
            Navigator.pop(ctx);
            widget.onDataChanged();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(updated == 0
                  ? 'No matching staff wages found. Existing wages were unchanged.'
                  : 'Updated wages for $updated matching staff.'),
              ));
            }
          },
          child: Text('Done'),
        ),
      ],
    ));
  }

  void _showAddListDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Paste WhatsApp List', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        content: TextField(
          controller: ctrl,
          maxLines: 9,
          style: TextStyle(fontSize: 13, height: 1.4),
          decoration: InputDecoration(
            hintText: 'Paste staff list from WhatsApp here...',
            hintStyle: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 13),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryColor(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                _parseListInput(ctrl.text.trim());
              }
              Navigator.pop(ctx);
            },
            child: Text('Load List', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  static const Map<String, String> _categories = {
    'boy': 'BOYS',
    'sp': 'SP',
    'cp': 'CP',
    'hosting': 'HOSTING',
    'housekeeping': 'HOUSE KEEPING',
  };

  List<StaffItem> _listFor(String role) => switch (role) {
        'sp' => widget.spList,
        'cp' => widget.cpList,
        'hosting' => widget.hostingList,
        'housekeeping' => widget.houseKeepingList,
        _ => widget.boysList,
      };

  Future<void> _showCategoryPicker() async {
    final role = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Add Staff'),
        children: _categories.entries
            .map((e) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, e.key),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  child: Text(e.value, style: const TextStyle(fontWeight: FontWeight.w700)),
                ))
            .toList(),
      ),
    );
    if (role != null && mounted) _showAddExtraStaffDialog(role);
  }

  void _showAddExtraStaffDialog(String role) {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Add ${_categories[role]} Staff',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: 'Name',
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Phone (optional)',
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryColor(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isNotEmpty) {
                final list = _listFor(role);
                final added = StaffItem(
                  // Above every current and deleted number.
                  index: list.fold<int>(_retired[role] ?? 0, (top, s) => s.index > top ? s.index : top) + 1,
                  name: name,
                  phone: phoneCtrl.text.trim(),
                  role: role,
                  isManual: true,
                );
                if (list.any(added.samePerson)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('$name is already in ${_categories[role]}.')),
                  );
                  Navigator.pop(ctx);
                  return;
                }
                setState(() => list.add(added));
                widget.onDataChanged();
              }
              Navigator.pop(ctx);
            },
            child: Text('Add Staff', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _editNamePhoneDialog(StaffItem item) {
    final nameCtrl = TextEditingController(text: item.name);
    final phoneCtrl = TextEditingController(text: item.phone);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Edit #${item.index} Details', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: 'Name',
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Phone',
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryColor(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              if (nameCtrl.text.trim().isNotEmpty) {
                setState(() {
                  item.name = nameCtrl.text.trim();
                  item.phone = phoneCtrl.text.trim();
                });
                widget.onDataChanged();
              }
              Navigator.pop(ctx);
            },
            child: Text('Save', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // Quick Select Boxes: 440, 450, 460
  void _editStaffWageDialog(StaffItem item) {
    final wageCtrl = TextEditingController(text: item.wage.toInt().toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Wage for #${item.index} ${item.name}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quick Select:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            // 3 Quick Options: 440, 450, 460
            Row(
              children: [440, 450, 460].map((quickWage) {
                final bool isSelected = item.wage.toInt() == quickWage;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        setState(() {
                          item.wage = quickWage.toDouble();
                        });
                        widget.onDataChanged();
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: isSelected ? AppColors.primaryColor(context) : Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected ? AppColors.primaryColor(context) : Theme.of(context).colorScheme.outlineVariant,
                            width: 1.2,
                          ),
                        ),
                        child: Text(
                          '₹$quickWage',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: isSelected ? Colors.white : AppColors.primaryText(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Text(
              'Or Custom Wage:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: wageCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: 'Enter wage amount',
                prefixText: '₹ ',
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryColor(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              final w = double.tryParse(wageCtrl.text.trim());
              if (w != null && w >= 0) {
                setState(() {
                  item.wage = w;
                });
                widget.onDataChanged();
              }
              Navigator.pop(ctx);
            },
            child: Text('Update', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteStaff(StaffItem item) async {
    FocusScope.of(context).unfocus();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('#${item.index} ${item.name}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        content: Text(
          'Are you sure you want to remove this staff member?',
          style: TextStyle(fontSize: 13, color: Theme.of(ctx).colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // Event roster only: the staff directory and advance ledger are not touched.
    final list = _listFor(item.role);
    final at = list.indexWhere((s) => s.id == item.id);
    if (at < 0) return;
    setState(() {
      if (item.index > (_retired[item.role] ?? 0)) _retired[item.role] = item.index;
      list.removeAt(at);
    });
    widget.onDataChanged();
  }

  void _confirmNewWorkDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Start New Work?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        content: Text(
          'Existing bills are securely archived in the Calendar. Ready to start a fresh staff roster?',
          style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              widget.onStartNewWork();
            },
            child: Text('Start Fresh', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasData = widget.boysList.isNotEmpty || widget.spList.isNotEmpty || widget.cpList.isNotEmpty ||
        widget.hostingList.isNotEmpty || widget.houseKeepingList.isNotEmpty;
    final int totalStaff = widget.boysList.length + widget.spList.length + widget.cpList.length +
        widget.hostingList.length + widget.houseKeepingList.length;
    final int presentCount = [
      ...widget.boysList,
      ...widget.spList,
      ...widget.cpList,
      ...widget.hostingList,
      ...widget.houseKeepingList,
    ].where((s) => s.isPresent).length;

    // Tighter app bar spacing on phones so the title keeps its room.
    final bool narrow = MediaQuery.sizeOf(context).width < 420;
    final ButtonStyle? compactIcon = narrow
        ? IconButton.styleFrom(minimumSize: const Size(36, 48), padding: EdgeInsets.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap)
        : null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        titleSpacing: narrow ? 12 : null,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Reporting',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Colors.white),
              ),
            ),
            Row(
              children: const [
                Icon(Icons.check_circle_rounded, color: Color(0xFF4ADE80), size: 10),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Auto-saving changes',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            style: compactIcon,
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
            icon: const Icon(Icons.settings_outlined, color: Colors.white, size: 21),
          ),
          IconButton(
            style: compactIcon,
            icon: Icon(Icons.groups_2_outlined, color: Colors.white, size: 21),
            tooltip: 'Manpower directory and saved wages',
            onPressed: _showManpowerDirectory,
          ),
          if (hasData)
            IconButton(
              style: compactIcon,
              icon: Icon(Icons.refresh_rounded, color: Colors.white70, size: 20),
              tooltip: 'New Work',
              onPressed: _confirmNewWorkDialog,
            ),
          Padding(
            padding: EdgeInsets.only(right: narrow ? 8 : 12),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primarySurfaceColor(context),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: EdgeInsets.symmetric(horizontal: narrow ? 8 : 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                ),
              ),
              icon: Icon(Icons.paste_rounded, size: 15),
              label: Text(
                hasData ? 'New List' : 'Add List',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              onPressed: _showAddListDialog,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: !hasData
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4)),
                          ],
                        ),
                        child: Icon(Icons.groups_rounded, size: 48, color: AppColors.primaryText(context)),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'No Staff Roster Loaded',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Paste your staff list directly from WhatsApp to get started with attendance and calculations.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
                      ),
                      const SizedBox(height: 22),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryColor(context),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: Icon(Icons.paste_rounded, color: Colors.white, size: 17),
                        label: Text(
                          'Add WhatsApp Staff List',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        onPressed: _showAddListDialog,
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                        label: const Text('Add Staff'),
                        onPressed: _showCategoryPicker,
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 7, 14, 7),
                    child: Row(children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(children: [
                            _attendancePill(context, Icons.check_circle_rounded, '$presentCount Present', const Color(0xFF16A36A)),
                            const SizedBox(width: 8),
                            _attendancePill(context, Icons.event_busy_rounded, '${totalStaff - presentCount} Absent', const Color(0xFFDC4545)),
                          ]),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('$totalStaff staff', style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            '$totalStaff Staff Members',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Theme.of(context).colorScheme.onSurface),
                          ),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                          label: const Text('Add Staff'),
                          onPressed: _showCategoryPicker,
                        ),
                      ],
                    ),
                  ),

                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            'STAFF NAME & PHONE',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant, letterSpacing: 0.3),
                          ),
                        ),
                        SizedBox(
                          width: 34,
                          child: Center(
                            child: Text(
                              'ATT',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ),
                        SizedBox(width: 8),
                        SizedBox(
                          width: 48,
                          child: Center(
                            child: Text(
                              'TA (₹)',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 10, color: AppColors.successText(context)),
                            ),
                          ),
                        ),
                        SizedBox(width: 8),
                        SizedBox(
                          width: 48,
                          child: Center(
                            child: Text(
                              'WAGE',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 10, color: AppColors.primaryText(context)),
                            ),
                          ),
                        ),
                        SizedBox(width: 8),
                        SizedBox(
                          width: 52,
                          child: Center(
                            child: Text(
                              'DEDUCT',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 10, color: AppColors.dangerText(context)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        if (widget.boysList.isNotEmpty) ...[
                          _buildSectionHeader('BOYS (${widget.boysList.length})', AppColors.primaryText(context), 'Tap name to edit details'),
                          _buildStaffCard(widget.boysList),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _showAddExtraStaffDialog('boy'),
                              icon: Icon(Icons.add_rounded, size: 16, color: AppColors.primaryText(context)),
                              label: Text(
                                '+ Add Extra Boy',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.primaryText(context)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        if (widget.spList.isNotEmpty) ...[
                          _buildSectionHeader('SUPERVISORS (SP)', AppColors.roleSp, null),
                          _buildStaffCard(widget.spList),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _showAddExtraStaffDialog('sp'),
                              icon: Icon(Icons.add_rounded, size: 16, color: AppColors.roleSp),
                              label: Text(
                                '+ Add Extra SP',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.roleSp),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        if (widget.cpList.isNotEmpty) ...[
                          _buildSectionHeader('CAPTAINS (CP)', AppColors.roleCp, null),
                          _buildStaffCard(widget.cpList),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _showAddExtraStaffDialog('cp'),
                              icon: Icon(Icons.add_rounded, size: 16, color: AppColors.roleCp),
                              label: Text(
                                '+ Add Extra CP',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.roleCp),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                        if (widget.hostingList.isNotEmpty) ...[
                          _buildSectionHeader('HOSTING', AppColors.roleSp, null),
                          _buildStaffCard(widget.hostingList),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _showAddExtraStaffDialog('hosting'),
                              icon: Icon(Icons.add_rounded, size: 16, color: AppColors.roleSp),
                              label: Text(
                                '+ Add Extra Hosting',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.roleSp),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                        if (widget.houseKeepingList.isNotEmpty) ...[
                          _buildSectionHeader('HOUSE KEEPING', AppColors.roleCp, null),
                          _buildStaffCard(widget.houseKeepingList),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _showAddExtraStaffDialog('housekeeping'),
                              icon: Icon(Icons.add_rounded, size: 16, color: AppColors.roleCp),
                              label: Text(
                                '+ Add Extra House Keeping',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.roleCp),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ],
                    ),
                  ),

                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 10,
                          offset: const Offset(0, -3),
                        ),
                      ],
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          side: const BorderSide(color: Color(0xFF333333)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
                        label: Text(
                          'Proceed to Outing Billing',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        onPressed: () {
                          FocusScope.of(context).unfocus();
                          widget.onSubmitToOuting();
                        },
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color color, String? subtitle) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: color, letterSpacing: 0.3),
          ),
          if (subtitle != null)
            Expanded(
              child: Text(
                subtitle,
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: 10.5, color: Theme.of(context).colorScheme.outline),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStaffCard(List<StaffItem> list) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          children: list
              .map((item) => StaffRowItem(
                    key: ObjectKey(item),
                    item: item,
                    onDataChanged: () {
                      if (mounted) setState(() {}); // Recalculate Present/Absent immediately.
                      widget.onDataChanged();
                    },
                    onEditDetails: () => _editNamePhoneDialog(item),
                    onEditWage: () => _editStaffWageDialog(item),
                    onDelete: () => _confirmDeleteStaff(item),
                  ))
              .toList(),
        ),
      ),
    );
  }

  Widget _attendancePill(BuildContext context, IconData icon, String label, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: accent),
        const SizedBox(width: 5),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
          child: Text(label, key: ValueKey<String>(label), style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }


}