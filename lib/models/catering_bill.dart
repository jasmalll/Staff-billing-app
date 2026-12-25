import 'dart:convert';
import 'staff_item.dart';

class CateringBill {
  final String id;
  String auditoriumName;
  String eventName;
  int hostingCount;
  DateTime date;
  DateTime updatedAt;
  double otherExpenses;
  double settingExpenses; // Settings column
  List<Map<String, dynamic>> otherExpenseItems;
  /// Event-local SP/CP wage add-ons; amounts never mutate master expense settings.
  List<Map<String, dynamic>> spCpWageBreakdown;
  double taMultiplier;
  int groupSize; // 10, 11, 12, 13, 14, 15 (Default: 10)
  List<StaffItem> staffList;
  Map<int, String> groupGpay;

  CateringBill({
    required this.id,
    required this.auditoriumName,
    this.eventName = '',
    this.hostingCount = 0,
    required this.date,
    DateTime? updatedAt,
    this.otherExpenses = 0.0,
    this.settingExpenses = 0.0,
    List<Map<String, dynamic>>? otherExpenseItems,
    List<Map<String, dynamic>>? spCpWageBreakdown,
    this.taMultiplier = 3.0,
    this.groupSize = 10,
    required this.staffList,
    required this.groupGpay,
  }) : updatedAt = updatedAt ?? DateTime.now(),
       otherExpenseItems = otherExpenseItems ?? [],
       spCpWageBreakdown = spCpWageBreakdown ?? [];

  List<StaffItem> get boys => staffList.where((s) => s.role == 'boy').toList();
  List<StaffItem> get spList => staffList.where((s) => s.role == 'sp').toList();
  List<StaffItem> get cpList => staffList.where((s) => s.role == 'cp').toList();

  List<StaffItem> get hostingList => staffList.where((s) => s.role == 'hosting').toList();
  List<StaffItem> get houseKeepingList => staffList.where((s) => s.role == 'housekeeping').toList();

  /// Older events stored only [hostingCount]; use it until Hosting records exist.
  int get hostingHeadCount => hostingList.isEmpty ? hostingCount : hostingList.length;

  /// Present staff only.
  int presentFor(String role) => staffList.where((s) => s.role == role && s.isPresent).length;

  /// Sum of (effective wage + TA) for one category.
  double totalFor(String role, double mult) => staffList
      .where((s) => s.role == role)
      .fold(0.0, (sum, s) => sum + s.getTotal(mult));

  /// Text shown and copied from Events > Event Details.
  String eventDetailsText({required String date, required String Function(num) money}) {
    String staff(String role) => '${presentFor(role)} - ${money(totalFor(role, taMultiplier))}';

    var hosting = staff('hosting');
    if (hostingList.isEmpty && hostingCount > 0) {
      // Legacy event: keep its saved count and manually entered amount.
      final saved = spCpWageBreakdown.where((e) => e['staffKey'] == '__hosting__');
      final amount = saved.isEmpty ? 0.0 : (saved.first['manualTotal'] as num?)?.toDouble() ?? 0.0;
      hosting = '$hostingCount - ${money(amount)}';
    }

    String expense(String pattern) {
      final match = RegExp(pattern, caseSensitive: false);
      return money(otherExpenseItems
          .where((e) => match.hasMatch(e['name']?.toString().trim() ?? ''))
          .fold<double>(0, (sum, e) => sum + ((e['amount'] as num?)?.toDouble() ?? 0)));
    }

    return [
      'EVENT DETAILS',
      '',
      'EVENT: $eventName',
      'DATE: $date',
      'VENUE: $auditoriumName',
      '',
      'BOYS: ${staff('boy')}',
      'SP: ${staff('sp')}',
      'CP: ${staff('cp')}',
      'HOSTING: $hosting',
      'HOUSE KEEPING: ${staff('housekeeping')}',
      'SETTINGS: ${money(settingExpenses)}',
      '',
      'WIPING CLOTH: ${expense(r'^wiping\s*cloth(e?s)?$')}',
      'GLOVES: ${expense(r'^(hand\s*)?gloves?$')}',
      'TA: ${money(getAllTotalTa(taMultiplier))}',
      'FOOD: ${expense(r'^food$')}',
    ].join('\n');
  }

  // Total TA includes staff TA only. Other expenses and setting bills are
  // tracked separately and must never be included in staff TA.
  double getAllTotalTa(double mult) {
    return staffList.fold(0.0, (sum, s) => sum + s.getCalculatedTa(mult));
  }

  // Bill-il staff bill + otherExpenses + settingExpenses koodum
  double getAllTotalBill(double mult) {
    double staffBill = staffList.fold(0.0, (sum, s) => sum + s.getTotal(mult));
    return staffBill + otherExpenses + settingExpenses;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'auditoriumName': auditoriumName,
        'eventName': eventName,
        'hostingCount': hostingCount,
        'date': date.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'otherExpenses': otherExpenses,
        'settingExpenses': settingExpenses,
        'otherExpenseItems': otherExpenseItems,
        'spCpWageBreakdown': spCpWageBreakdown,
        'taMultiplier': taMultiplier,
        'groupSize': groupSize,
        'staffList': staffList.map((s) => s.toMap()).toList(),
        'groupGpay': groupGpay.map((k, v) => MapEntry(k.toString(), v)),
      };

  factory CateringBill.fromMap(Map<String, dynamic> map) {
    final Map<int, String> gpay = {};
    final rawGpay = map['groupGpay'];
    if (rawGpay is Map) {
      // Accept JSON maps, typed maps, and legacy Map<dynamic, dynamic> values.
      rawGpay.forEach((key, value) {
        final groupIndex = int.tryParse(key.toString());
        if (groupIndex != null) gpay[groupIndex] = value.toString();
      });
    }
    return CateringBill(
      id: map['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      auditoriumName: map['auditoriumName'] ?? '',
      eventName: map['eventName']?.toString() ?? '',
      hostingCount: (map['hostingCount'] as num?)?.toInt() ?? 0,
      date: DateTime.tryParse(map['date']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(map['updatedAt']?.toString() ?? '') ?? DateTime.tryParse(map['date']?.toString() ?? '') ?? DateTime.now(),
      otherExpenses: (map['otherExpenses'] as num?)?.toDouble() ?? 0.0,
      settingExpenses: (map['settingExpenses'] as num?)?.toDouble() ?? 0.0,
      otherExpenseItems: (map['otherExpenseItems'] as List<dynamic>? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
      spCpWageBreakdown: (map['spCpWageBreakdown'] as List<dynamic>? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
      taMultiplier: (map['taMultiplier'] as num?)?.toDouble() ?? 3.0,
      groupSize: (map['groupSize'] as num?)?.toInt() ?? 10,
      staffList: (map['staffList'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => StaffItem.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      groupGpay: gpay,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory CateringBill.fromJson(String source) => CateringBill.fromMap(jsonDecode(source));
}