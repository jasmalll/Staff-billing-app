class StaffItem {
  final int index;
  String name;
  String phone;
  final String role; // 'boy', 'sp', 'cp', 'hosting', 'housekeeping'
  String attendance; // '' (blank) -> '✅' -> '🔴'
  double baseTa;
  double minusAmount;
  double wage; // Default 430, editable per staff
  double? suggestedWage; // Master directory suggestion; applied only after supervisor taps
  String outingStatus; // '' -> '✅' -> '❎'
  bool isManual; // Added through a form rather than a pasted list

  StaffItem({
    required this.index,
    required this.name,
    required this.phone,
    required this.role,
    this.attendance = '',
    this.baseTa = 0.0,
    this.minusAmount = 0.0,
    this.wage = 430.0,
    this.suggestedWage,
    this.outingStatus = '',
    this.isManual = false,
  });

  /// Same category and name; phones must agree when both are present.
  bool samePerson(StaffItem other) {
    String n(String v) => v.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    String p(String v) {
      final d = v.replaceAll(RegExp(r'\D'), '');
      return d.length > 10 ? d.substring(d.length - 10) : d;
    }
    if (role != other.role || n(name) != n(other.name)) return false;
    return p(phone).isEmpty || p(other.phone).isEmpty || p(phone) == p(other.phone);
  }

  bool get isPresent => attendance == '✅';

  double getCalculatedTa(double multiplier) => isPresent ? (baseTa * multiplier) : 0.0;

  double getEffectiveWage() {
    if (!isPresent) return 0.0;
    double eff = wage - minusAmount;
    return eff > 0 ? eff : 0.0;
  }

  double getTotal(double multiplier) {
    if (!isPresent) return 0.0;
    return getEffectiveWage() + getCalculatedTa(multiplier);
  }

  Map<String, dynamic> toMap() => {
        'index': index,
        'name': name,
        'phone': phone,
        'role': role,
        'attendance': attendance,
        'baseTa': baseTa,
        'minusAmount': minusAmount,
        'wage': wage,
        'suggestedWage': suggestedWage,
        'outingStatus': outingStatus,
        'isManual': isManual,
      };

  factory StaffItem.fromMap(Map<String, dynamic> map) => StaffItem(
        index: map['index'] ?? 0,
        name: map['name'] ?? '',
        phone: map['phone'] ?? '',
        role: map['role'] ?? 'boy',
        attendance: map['attendance'] ?? '',
        baseTa: (map['baseTa'] as num?)?.toDouble() ?? 0.0,
        minusAmount: (map['minusAmount'] as num?)?.toDouble() ?? 0.0,
        wage: (map['wage'] as num?)?.toDouble() ?? 430.0,
        suggestedWage: (map['suggestedWage'] as num?)?.toDouble(),
        outingStatus: map['outingStatus'] ?? '',
        isManual: map['isManual'] == true,
      );
}