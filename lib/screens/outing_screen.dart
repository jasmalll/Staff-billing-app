import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../constants/app_colors.dart';
import '../models/staff_item.dart';
import '../services/pdf_service.dart';
import '../widgets/outing_row_item.dart';

class OutingScreen extends StatefulWidget {
  final String billId;
  final String auditoriumName;
  final String eventName;
  final int hostingCount;
  final DateTime eventDate;
  final double otherExpenses;
  final double settingExpenses; // Settings column
  final List<Map<String, dynamic>> otherExpenseItems;
  final double multiplier;
  final int groupSize; // 10, 11, 12, 13, 14, 15
  final Map<int, String> groupGpay;
  final List<StaffItem> boysList;
  final List<StaffItem> hostingList;
  final List<StaffItem> houseKeepingList;
  final List<StaffItem> spList;
  final List<StaffItem> cpList;
  final ValueChanged<String> onUpdateAuditorium;
  final ValueChanged<DateTime> onUpdateDate;
  final ValueChanged<double> onUpdateOtherExp;
  final ValueChanged<double> onUpdateSettingExp;
  final ValueChanged<List<Map<String, dynamic>>> onUpdateOtherExpenseItems;
  final ValueChanged<double> onUpdateMultiplier;
  final ValueChanged<int> onUpdateGroupSize;
  final VoidCallback onDataChanged;

  const OutingScreen({
    Key? key,
    required this.billId,
    required this.auditoriumName,
    required this.eventName,
    required this.hostingCount,
    required this.eventDate,
    required this.otherExpenses,
    required this.settingExpenses,
    required this.otherExpenseItems,
    required this.multiplier,
    required this.groupSize,
    required this.groupGpay,
    required this.boysList,
    required this.spList,
    required this.cpList,
    required this.hostingList,
    required this.houseKeepingList,
    required this.onUpdateAuditorium,
    required this.onUpdateDate,
    required this.onUpdateOtherExp,
    required this.onUpdateSettingExp,
    required this.onUpdateOtherExpenseItems,
    required this.onUpdateMultiplier,
    required this.onUpdateGroupSize,
    required this.onDataChanged,
  }) : super(key: key);

  @override
  State<OutingScreen> createState() => _OutingScreenState();
}

class _OutingScreenState extends State<OutingScreen> {
  late TextEditingController _auditoriumCtrl;
  late TextEditingController _otherExpCtrl;
  late TextEditingController _settingExpCtrl;
  late TextEditingController _multiplierCtrl;
  final Map<int, TextEditingController> _gpayControllers = {};

  @override
  void initState() {
    super.initState();
    _auditoriumCtrl = TextEditingController(text: widget.auditoriumName);
    _otherExpCtrl = TextEditingController(text: widget.otherExpenses > 0 ? widget.otherExpenses.toInt().toString() : '');
    _settingExpCtrl = TextEditingController(text: widget.settingExpenses > 0 ? widget.settingExpenses.toInt().toString() : '');
    _multiplierCtrl = TextEditingController(
      text: (widget.multiplier % 1 == 0) ? widget.multiplier.toInt().toString() : widget.multiplier.toString(),
    );

    widget.groupGpay.forEach((k, v) {
      _gpayControllers[k] = TextEditingController(text: v);
    });
  }

  @override
  void didUpdateWidget(covariant OutingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.auditoriumName != _auditoriumCtrl.text) {
      _auditoriumCtrl.text = widget.auditoriumName;
    }
    if (widget.otherExpenses != oldWidget.otherExpenses) {
      _otherExpCtrl.text = widget.otherExpenses > 0 ? widget.otherExpenses.toInt().toString() : '';
    }
    if (widget.settingExpenses != oldWidget.settingExpenses) {
      _settingExpCtrl.text = widget.settingExpenses > 0 ? widget.settingExpenses.toInt().toString() : '';
    }
    if (widget.multiplier != oldWidget.multiplier) {
      _multiplierCtrl.text = (widget.multiplier % 1 == 0) ? widget.multiplier.toInt().toString() : widget.multiplier.toString();
    }
    if (widget.billId != oldWidget.billId) {
      // Another event: drop every controller. Dispose after the fields detach.
      final stale = _gpayControllers.values.toList();
      _gpayControllers.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final c in stale) {
          c.dispose();
        }
      });
    }
    // The same event may have been reloaded (e.g. backup restore).
    _gpayControllers.forEach((k, c) {
      final saved = widget.groupGpay[k] ?? '';
      if (c.text.trim() != saved.trim()) c.text = saved;
    });
    widget.groupGpay.forEach((k, v) {
      _gpayControllers.putIfAbsent(k, () => TextEditingController(text: v));
    });
  }

  @override
  void dispose() {
    _auditoriumCtrl.dispose();
    _otherExpCtrl.dispose();
    _settingExpCtrl.dispose();
    _multiplierCtrl.dispose();
    for (var c in _gpayControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<StaffItem> get _allStaff => [
        ...widget.boysList,
        ...widget.spList,
        ...widget.cpList,
        ...widget.hostingList,
        ...widget.houseKeepingList,
      ];

  double get allStaffTa => _allStaff.fold(0.0, (t, s) => t + s.getCalculatedTa(widget.multiplier));

  double get allStaffBill => _allStaff.fold(0.0, (t, s) => t + s.getTotal(widget.multiplier));

  // TA-il settings koodilla
  double get grandTotalTa => allStaffTa;
  // Final bill-il settings expenses koodum
  double get grandTotalBill => allStaffBill + widget.otherExpenses + widget.settingExpenses;

  Future<void> _editOtherExpense({Map<String, dynamic>? existing, int? index}) async {
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final amountCtrl = TextEditingController(text: existing?['amount']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add other expense' : 'Edit other expense'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, autofocus: true, decoration: InputDecoration(labelText: 'Expense name', hintText: 'Reporting charge')),
            TextField(controller: amountCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Amount (鈧�)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Save')),
        ],
      ),
    );
    final name = nameCtrl.text.trim();
    final amount = double.tryParse(amountCtrl.text.trim());
    nameCtrl.dispose();
    amountCtrl.dispose();
    if (ok != true || name.isEmpty || amount == null || amount < 0) return;
    final items = widget.otherExpenseItems.map((e) => Map<String, dynamic>.from(e)).toList();
    if (items.isEmpty && widget.otherExpenses > 0 && existing == null) {
      items.add({'name': 'Existing other expenses', 'amount': widget.otherExpenses});
    }
    final value = <String, dynamic>{'name': name, 'amount': amount};
    if (index != null && index >= 0 && index < items.length) {
      items[index] = value;
    } else {
      items.add(value);
    }
    widget.onUpdateOtherExpenseItems(items);
    if (mounted) setState(() {});
  }

  void _deleteOtherExpense(int index) {
    final items = widget.otherExpenseItems.map((e) => Map<String, dynamic>.from(e)).toList();
    if (index < 0 || index >= items.length) return;
    items.removeAt(index);
    widget.onUpdateOtherExpenseItems(items);
    setState(() {});
  }

  void _editWageDialog(StaffItem item) {
    final wageCtrl = TextEditingController(text: item.wage.toInt().toString());
    final taCtrl = TextEditingController(text: item.getCalculatedTa(widget.multiplier).toInt().toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Edit Wage for #${item.index} ${item.name}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quick Select:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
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
                          '$quickWage',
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
              'Manual TA (final Outing amount):',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: taCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: 'Enter final TA amount', prefixText: '₹', filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Or Custom Wage:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: wageCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: 'Enter wage',
                prefixText: '₹',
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
              final ta = double.tryParse(taCtrl.text.trim());
              if (w != null && w >= 0 && ta != null && ta >= 0) {
                setState(() {
                  item.wage = w;
                  item.baseTa = widget.multiplier > 0 ? (ta / widget.multiplier) : ta;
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

  // Compact roster-only WhatsApp copy: Boys use the same dynamic groups as
  // the Outing screen; SP and CP are kept as separate lists.
  String _generateWhatsAppNameOnlyText() {
    final sb = StringBuffer();
    final dateStr = DateFormat('dd/MM/yyyy').format(widget.eventDate);

    if (_auditoriumCtrl.text.trim().isNotEmpty) {
      sb.writeln('*${_auditoriumCtrl.text.trim().toUpperCase()}*');
      sb.writeln('Date: $dateStr\n');
    }

    sb.writeln('*BOYS*');
    final size = widget.groupSize > 0 ? widget.groupSize : 10;
    for (int i = 0; i < widget.boysList.length; i += size) {
      final end = (i + size < widget.boysList.length) ? i + size : widget.boysList.length;
      final batch = widget.boysList.sublist(i, end);
      final groupIndex = (i ~/ size) + 1;
      sb.writeln('*GROUP $groupIndex (${batch.first.index}-${batch.last.index})*');
      for (final boy in batch) {
        final phone = boy.phone.trim();
        sb.writeln('${boy.index}. ${boy.name.trim()}${phone.isNotEmpty ? '  $phone' : ''}');
      }
      final gpay = (_gpayControllers[groupIndex]?.text ?? widget.groupGpay[groupIndex] ?? '').trim();
      if (gpay.isNotEmpty) sb.writeln('$groupIndex Gpay :- $gpay');
      sb.writeln();
    }

    if (widget.spList.isNotEmpty) {
      sb.writeln('*SP*');
      for (final staff in widget.spList) {
        final phone = staff.phone.trim();
        sb.writeln('${staff.index}. ${staff.name.trim()}${phone.isNotEmpty ? '  $phone' : ''}');
      }
      sb.writeln();
    }
    if (widget.cpList.isNotEmpty) {
      sb.writeln('*CP*');
      for (final staff in widget.cpList) {
        final phone = staff.phone.trim();
        sb.writeln('${staff.index}. ${staff.name.trim()}${phone.isNotEmpty ? '  $phone' : ''}');
      }
      sb.writeln();
    }
    for (final section in {'HOSTING': widget.hostingList, 'HOUSE KEEPING': widget.houseKeepingList}.entries) {
      if (section.value.isEmpty) continue;
      sb.writeln('*${section.key}*');
      for (final staff in section.value) {
        final phone = staff.phone.trim();
        sb.writeln('${staff.index}. ${staff.name.trim()}${phone.isNotEmpty ? '  $phone' : ''}');
      }
      sb.writeln();
    }
    return sb.toString().trim();
  }

  Future<void> _copyWhatsAppText(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.primaryColor(context)),
    );
  }

  Future<void> _showWhatsAppCopyOptions() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          decoration: BoxDecoration(
            color: Theme.of(ctx).colorScheme.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 38, height: 4, decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(8))),
              const SizedBox(height: 14),
              Text('WhatsApp Copy Format', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
              const SizedBox(height: 6),
              Text('Choose what you want to copy', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 14),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                leading: CircleAvatar(backgroundColor: const Color(0xFFE8F7EE), child: Icon(Icons.people_alt_outlined, color: AppColors.successText(context))),
                title: Text('Name Only', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('Number, name, phone and group GPay number'),
                onTap: () => Navigator.pop(ctx, 'names'),
              ),
              const SizedBox(height: 8),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                leading: CircleAvatar(backgroundColor: const Color(0xFFEFF4FF), child: Icon(Icons.receipt_long_outlined, color: AppColors.primaryText(context))),
                title: Text('Name and Wage', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('Existing full billing WhatsApp format'),
                onTap: () => Navigator.pop(ctx, 'billing'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == 'names') {
      await _copyWhatsAppText(_generateWhatsAppNameOnlyText(), 'Name list copied. Paste it into WhatsApp.');
    } else if (choice == 'billing') {
      await _copyWhatsAppText(_generateWhatsAppBillingText(), 'Full billing copied. Paste it into WhatsApp.');
    }
  }

  String _generateWhatsAppBillingText() {
    StringBuffer sb = StringBuffer();
    final dateStr = DateFormat('dd/MM/yyyy').format(widget.eventDate);

    if (_auditoriumCtrl.text.trim().isNotEmpty) {
      sb.writeln('*${_auditoriumCtrl.text.trim().toUpperCase()}*');
      sb.writeln('Date: $dateStr\n');
    }

    // Dynamic Group Batching
    for (int i = 0; i < widget.boysList.length; i += widget.groupSize) {
      int end = (i + widget.groupSize < widget.boysList.length) ? i + widget.groupSize : widget.boysList.length;
      List<StaffItem> batch = widget.boysList.sublist(i, end);
      int gIdx = (i ~/ widget.groupSize) + 1;

      for (var b in batch) {
        if (!b.isPresent) {
          sb.writeln('${b.index}.');
        } else {
          String pStr = b.phone.isNotEmpty ? ' ${b.phone}' : '';
          double calcTa = b.getCalculatedTa(widget.multiplier);
          double total = b.getTotal(widget.multiplier);
          String check = b.outingStatus.isNotEmpty ? ' ${b.outingStatus}' : '';

          String wageDisplay = b.minusAmount > 0
              ? '(${b.wage.toInt()} - ${b.minusAmount.toInt()})'
              : '${b.wage.toInt()}';

          sb.writeln('${b.index}.${b.name}$pStr  $wageDisplay + ${calcTa.toInt()} = ${total.toInt()}$check');
        }
      }

      double bTa = batch.fold(0.0, (sum, b) => sum + b.getCalculatedTa(widget.multiplier));
      double bBill = batch.fold(0.0, (sum, b) => sum + b.getTotal(widget.multiplier));
      String gpay = _gpayControllers[gIdx]?.text.trim() ?? '';

      sb.writeln('\nTotal ta:- ${bTa.toInt()}');
      sb.writeln('Total bill:- ${bBill.toInt()}');
      if (gpay.isNotEmpty) {
        sb.writeln('Gpay :- $gpay');
      }
      sb.writeln('');
    }

    if (widget.spList.isNotEmpty) {
      sb.writeln('Sp');
      for (var s in widget.spList) {
        if (!s.isPresent) {
          sb.writeln(' ${s.name}');
        } else {
          double calcTa = s.getCalculatedTa(widget.multiplier);
          double total = s.getTotal(widget.multiplier);
          String check = s.outingStatus.isNotEmpty ? ' ${s.outingStatus}' : '';
          sb.writeln('${s.name}  ${s.wage.toInt()} + ${calcTa.toInt()} = ${total.toInt()}$check');
        }
      }
      double spTa = widget.spList.fold(0.0, (sum, s) => sum + s.getCalculatedTa(widget.multiplier));
      double spBill = widget.spList.fold(0.0, (sum, s) => sum + s.getTotal(widget.multiplier));
      sb.writeln('\nTotal ta:- ${spTa.toInt()}');
      sb.writeln('Total bill:- ${spBill.toInt()}\n');
    }

    if (widget.cpList.isNotEmpty) {
      sb.writeln('Cp');
      for (var c in widget.cpList) {
        if (!c.isPresent) {
          sb.writeln('${c.name} ');
        } else {
          double calcTa = c.getCalculatedTa(widget.multiplier);
          double total = c.getTotal(widget.multiplier);
          String check = c.outingStatus.isNotEmpty ? ' ${c.outingStatus}' : '';
          sb.writeln(' ${c.name}  ${c.wage.toInt()} + ${calcTa.toInt()} = ${total.toInt()}$check');
        }
      }
      double cpTa = widget.cpList.fold(0.0, (sum, c) => sum + c.getCalculatedTa(widget.multiplier));
      double cpBill = widget.cpList.fold(0.0, (sum, c) => sum + c.getTotal(widget.multiplier));
      sb.writeln('\nTotal ta:- ${cpTa.toInt()}');
      sb.writeln('Total bill:- ${cpBill.toInt()}\n');
    }

    for (final section in {'Hosting': widget.hostingList, 'House Keeping': widget.houseKeepingList}.entries) {
      if (section.value.isEmpty) continue;
      sb.writeln(section.key);
      for (final s in section.value) {
        if (!s.isPresent) {
          sb.writeln(' ${s.name}');
        } else {
          final check = s.outingStatus.isNotEmpty ? ' ${s.outingStatus}' : '';
          final wage = s.minusAmount > 0 ? '(${s.wage.toInt()} - ${s.minusAmount.toInt()})' : '${s.wage.toInt()}';
          sb.writeln('${s.name}  $wage + ${s.getCalculatedTa(widget.multiplier).toInt()} = ${s.getTotal(widget.multiplier).toInt()}$check');
        }
      }
      final ta = section.value.fold<double>(0, (sum, s) => sum + s.getCalculatedTa(widget.multiplier));
      final bill = section.value.fold<double>(0, (sum, s) => sum + s.getTotal(widget.multiplier));
      sb.writeln('\nTotal ta:- ${ta.toInt()}');
      sb.writeln('Total bill:- ${bill.toInt()}\n');
    }

    sb.writeln('\n\n');
    sb.writeln('Other expenses:- ${widget.otherExpenses.toInt()}');
    if (widget.settingExpenses > 0) {
      sb.writeln('Settings expenses:- ${widget.settingExpenses.toInt()}');
    }
    sb.writeln('All total ta:- ${grandTotalTa.toInt()}');
    sb.writeln('All total bill:- ${grandTotalBill.toInt()}');

    return sb.toString();
  }

  @override
  Widget build(BuildContext context) {
    bool hasData = _allStaff.isNotEmpty;

    if (!hasData) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('Outing Billing', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Colors.white)),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                  ),
                  child: Icon(Icons.receipt_long_rounded, size: 48, color: Theme.of(context).colorScheme.outline),
                ),
                const SizedBox(height: 16),
                Text('No Active Roster Found', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurface)),
                const SizedBox(height: 6),
                Text('Please add your staff list in the Reporting tab to perform billing.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      );
    }

    // Dynamic Batching
    List<List<StaffItem>> batches = [];
    for (int i = 0; i < widget.boysList.length; i += widget.groupSize) {
      int end = (i + widget.groupSize < widget.boysList.length) ? i + widget.groupSize : widget.boysList.length;
      batches.add(widget.boysList.sublist(i, end));
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('Outing Billing', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Colors.white)),
            Text('Final Staff & Event Ledger', style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8))),
          ],
        ),
        actions: [
          // Dynamic Group Size Dropdown
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: AppColors.primarySurfaceColor(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: widget.groupSize,
                dropdownColor: AppColors.primarySurfaceColor(context),
                icon: Icon(Icons.arrow_drop_down, color: Colors.white, size: 16),
                items: [10, 11, 12, 13, 14, 15].map((int val) {
                  return DropdownMenuItem<int>(
                    value: val,
                    child: Text(
                      'Grp: $val',
                      style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  );
                }).toList(),
                onChanged: (int? newVal) {
                  if (newVal != null) {
                    widget.onUpdateGroupSize(newVal);
                  }
                },
              ),
            ),
          ),
          const SizedBox(width: 4),

          // TA Multiplier Badge
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.primarySurfaceColor(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('TA:', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                const SizedBox(width: 2),
                SizedBox(
                  width: 32,
                  height: 28,
                  child: TextField(
                    controller: _multiplierCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.w800, fontSize: 12),
                    decoration: InputDecoration(border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero),
                    onChanged: (val) {
                      final m = double.tryParse(val.trim());
                      if (m != null && m > 0) {
                        widget.onUpdateMultiplier(m);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 20),
            tooltip: 'Export PDF',
            onPressed: () {
              Map<int, String> gpayMap = {};
              _gpayControllers.forEach((k, v) => gpayMap[k] = v.text.trim());
              PdfService.exportOutingPdf(
                auditoriumName: _auditoriumCtrl.text.trim(),
                eventName: widget.eventName,
                hostingCount: widget.hostingCount,
                eventDate: widget.eventDate,
                boysList: widget.boysList,
                spList: widget.spList,
                cpList: widget.cpList,
                hostingList: widget.hostingList,
                houseKeepingList: widget.houseKeepingList,
                otherExpenses: widget.otherExpenses,
                settingExpenses: widget.settingExpenses,
                otherExpenseItems: widget.otherExpenseItems,
                multiplier: widget.multiplier,
                groupSize: widget.groupSize,
                groupGpay: gpayMap,
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Event Details Meta Card
            Container(
              margin: const EdgeInsets.fromLTRB(12, 5, 12, 3),
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.015), blurRadius: 4, offset: const Offset(0, 2)),
                ],
              ),
              child: Column(
                children: [
                  // Venue Field
                  TextField(
                    controller: _auditoriumCtrl,
                    onChanged: widget.onUpdateAuditorium,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: Theme.of(context).colorScheme.onSurface),
                    decoration: InputDecoration(
                      hintText: 'Enter Auditorium / Venue Name',
                      hintStyle: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5, fontWeight: FontWeight.normal),
                      isDense: true,
                      prefixIcon: Icon(Icons.location_on_rounded, size: 16, color: Theme.of(context).colorScheme.primary),
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 4),

                  // Date, Other Expenses, Setting Expenses Row
                  Row(
                    children: [
                      // Date Selector
                      Expanded(
                        flex: 4,
                        child: InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: widget.eventDate,
                              firstDate: DateTime(2025),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) widget.onUpdateDate(picked);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.calendar_today_rounded, size: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    DateFormat('dd MMM yy').format(widget.eventDate),
                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5, color: Theme.of(context).colorScheme.onSurface),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Other Expenses
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _otherExpCtrl,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.right,
                          onChanged: (val) {
                            widget.onUpdateOtherExp(double.tryParse(val.trim()) ?? 0.0);
                          },
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5, color: Theme.of(context).colorScheme.onSurface),
                          decoration: InputDecoration(
                            hintText: '0',
                            prefixText: 'Other:',
                            prefixStyle: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            isDense: true,
                            filled: true,
                            fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Setting Expenses Column
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _settingExpCtrl,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.right,
                          onChanged: (val) {
                            widget.onUpdateSettingExp(double.tryParse(val.trim()) ?? 0.0);
                          },
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5, color: Theme.of(context).colorScheme.onSurface),
                          decoration: InputDecoration(
                            hintText: '0',
                            prefixText: 'Setting:',
                            prefixStyle: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            isDense: true,
                            filled: true,
                            fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Collapsible Other Expense Breakdown
            Container(
              margin: const EdgeInsets.fromLTRB(12, 2, 12, 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                // Gives the tile a surface for its ink, inside the card decoration.
                child: Material(
                  type: MaterialType.transparency,
                  borderRadius: BorderRadius.circular(11),
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    initiallyExpanded: false,
                    tilePadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                    childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                    title: Row(
                      children: [
                        Text(
                          'Other expense breakdown',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                        if (widget.otherExpenseItems.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${widget.otherExpenseItems.length}',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => _editOtherExpense(),
                          icon: Icon(Icons.add, size: 15),
                          label: Text('Add', style: TextStyle(fontSize: 11)),
                        ),
                        Icon(Icons.expand_more, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ],
                    ),
                    children: [
                      Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
                      const SizedBox(height: 4),
                      if (widget.otherExpenseItems.isEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text('Add named items such as Reporting charge ', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                          ),
                        )
                      else
                        ...widget.otherExpenseItems.asMap().entries.map((entry) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  Expanded(child: Text(entry.value['name']?.toString() ?? 'Expense', style: TextStyle(fontSize: 12))),
                                  Text('${((entry.value['amount'] as num?)?.toDouble() ?? 0).toStringAsFixed(0)}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                                    onPressed: () => _editOtherExpense(existing: entry.value, index: entry.key),
                                    icon: Icon(Icons.edit_outlined, size: 15),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                                    onPressed: () => _deleteOtherExpense(entry.key),
                                    icon: Icon(Icons.delete_outline, size: 15, color: AppColors.dangerText(context)),
                                  ),
                                ],
                              ),
                            )),
                    ],
                  ),
                ),
              ),
            ),

            // Billing Ledger Groups (Dynamic Grouping)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  ...batches.asMap().entries.map((entry) {
                    int gIdx = entry.key + 1;
                    List<StaffItem> batch = entry.value;

                    _gpayControllers.putIfAbsent(gIdx, () => TextEditingController(text: widget.groupGpay[gIdx] ?? ''));

                    double bTa = batch.fold(0.0, (sum, b) => sum + b.getCalculatedTa(widget.multiplier));
                    double bBill = batch.fold(0.0, (sum, b) => sum + b.getTotal(widget.multiplier));
                    int batchPresent = batch.where((b) => b.isPresent).length;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black,
                              border: Border.all(color: const Color(0xFF333333)),
                              borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'GROUP $gIdx (Boys ${batch.first.index} - ${batch.last.index})',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySurfaceColor(context),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '$batchPresent / ${batch.length} Present',
                                    style: TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.w700, fontSize: 10.5),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          ...batch.map((b) => OutingRowItem(
                                key: ValueKey(b.index),
                                item: b,
                                multiplier: widget.multiplier,
                                onDataChanged: widget.onDataChanged,
                                onEditWage: () => _editWageDialog(b),
                              )),

                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: const BorderRadius.only(
                                bottomLeft: Radius.circular(11),
                                bottomRight: Radius.circular(11),
                              ),
                              border: Border(
                                top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('Total TA: ${bTa.toInt()}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.successText(context))),
                                    Text('Group Total: ${bBill.toInt()}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.primaryText(context))),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _gpayControllers[gIdx],
                                  keyboardType: TextInputType.phone,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface),
                                  onChanged: (val) {
                                    widget.groupGpay[gIdx] = val.trim();
                                    widget.onDataChanged();
                                  },
                                  decoration: InputDecoration(
                                    hintText: 'GPay mobile number only',
                                    hintStyle: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.outline),
                                    isDense: true,
                                    filled: true,
                                    fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                                    prefixIcon: Icon(Icons.account_balance_wallet_outlined, size: 16, color: AppColors.primaryText(context)),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: AppColors.primaryText(context))),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),

                  if (widget.spList.isNotEmpty) ...[
                    _buildSpecialRoleSection('SUPERVISORS (SP)', widget.spList, AppColors.roleSp),
                    const SizedBox(height: 14),
                  ],

                  if (widget.cpList.isNotEmpty) ...[
                    _buildSpecialRoleSection('CAPTAINS (CP)', widget.cpList, AppColors.roleCp),
                    const SizedBox(height: 14),
                  ],

                  if (widget.hostingList.isNotEmpty) ...[
                    _buildSpecialRoleSection('HOSTING', widget.hostingList, AppColors.roleSp),
                    const SizedBox(height: 14),
                  ],

                  if (widget.houseKeepingList.isNotEmpty) ...[
                    _buildSpecialRoleSection('HOUSE KEEPING', widget.houseKeepingList, AppColors.roleCp),
                    const SizedBox(height: 14),
                  ],
                ],
              ),
            ),

            // Grand Total Sticky Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, -3)),
                ],
              ),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('ALL TA: ${grandTotalTa.toInt()}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.successText(context))),
                      Text('ALL TOTAL: ${grandTotalBill.toInt()}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.primaryText(context))),
                    ],
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    icon: Icon(Icons.copy_rounded, color: Colors.white, size: 16),
                    label: Text('WhatsApp Format', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                    onPressed: _showWhatsAppCopyOptions,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecialRoleSection(String title, List<StaffItem> list, Color color) {
    double totalTa = list.fold(0.0, (sum, s) => sum + s.getCalculatedTa(widget.multiplier));
    double totalBill = list.fold(0.0, (sum, s) => sum + s.getTotal(widget.multiplier));

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.vertical(top: Radius.circular(11))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                Text('${list.length} Members', style: TextStyle(color: Colors.white, fontSize: 11)),
              ],
            ),
          ),
          ...list.map((s) => OutingRowItem(
                key: ValueKey(s.index),
                item: s,
                multiplier: widget.multiplier,
                onDataChanged: widget.onDataChanged,
                onEditWage: () => _editWageDialog(s),
              )),
          Padding(
            padding: const EdgeInsets.all(10.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Total TA: ${totalTa.toInt()}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.successText(context))),
                Text('Total Bill: ${totalBill.toInt()}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.primaryText(context))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _outingMetric(String label, String value) => Expanded(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: .5)),
      const SizedBox(height: 3),
      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
    ]),
  );

}
