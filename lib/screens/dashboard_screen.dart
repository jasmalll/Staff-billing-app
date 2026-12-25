import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/catering_bill.dart';
import '../services/storage_service.dart';
import '../widgets/animation_kit.dart';
import 'settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onOpenEvents;
  final VoidCallback? onOpenManage;
  final VoidCallback? onOpenCalendar;
  const DashboardScreen({super.key, this.onOpenEvents, this.onOpenManage, this.onOpenCalendar});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<CateringBill> _bills = [];
  bool _loading = true;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _load();
    StorageService.dataRevision.addListener(_load);
  }

  @override
  void dispose() {
    StorageService.dataRevision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final bills = await StorageService.getAllBills();
    if (!mounted) return;
    setState(() { _bills = bills; _loading = false; });
  }

  String _money(num value) => '₹${NumberFormat('#,##,##0.##').format(value)}';
  bool _sameMonth(DateTime d) => d.year == _month.year && d.month == _month.month;
  List<CateringBill> get _monthly => _bills.where((b) => _sameMonth(b.date)).toList();
  double _sum(List<CateringBill> bills, double Function(CateringBill) value) => bills.fold(0, (s, b) => s + value(b));
  double _billingFor(DateTime m) => _sum(
        _bills.where((b) => b.date.year == m.year && b.date.month == m.month).toList(),
        (b) => b.getAllTotalBill(b.taMultiplier),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final monthly = _monthly;
    final now = DateTime.now();
    final present = monthly.fold<int>(0, (s, b) => s + b.staffList.where((x) => x.isPresent).length);
    final billing = _sum(monthly, (b) => b.getAllTotalBill(b.taMultiplier));
    final wages = _sum(monthly, (b) => b.staffList.fold<double>(0, (s, x) => s + x.getEffectiveWage()));
    final ta = _sum(monthly, (b) => b.staffList.fold<double>(0, (s, x) => s + x.getCalculatedTa(b.taMultiplier)));
    final other = _sum(monthly, (b) => b.otherExpenses);
    final setting = _sum(monthly, (b) => b.settingExpenses);
    final previousMonth = DateTime(_month.year, _month.month - 1);
    final previousBilling = _billingFor(previousMonth);
    final change = previousBilling <= 0 ? null : ((billing - previousBilling) / previousBilling) * 100;
    final recent = [..._bills]..sort((a, b) => b.date.compareTo(a.date));
    final trend = [
      for (var i = 5; i >= 0; i--)
        () {
          final m = DateTime(_month.year, _month.month - i);
          return BarChartData(DateFormat('MMM').format(m), _billingFor(m));
        }(),
    ];
    final hasTrend = trend.any((e) => e.value > 0);

    return Scaffold(
      appBar: AppBar(
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Cater Pro', style: TextStyle(fontWeight: FontWeight.w800)),
          Text('Business overview', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Colors.white70)),
        ]),
        actions: [
          IconButton(tooltip: 'Settings', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())), icon: const Icon(Icons.settings_outlined)),
          IconButton(tooltip: 'Manage staff', onPressed: widget.onOpenManage, icon: const Icon(Icons.groups_rounded)),
          IconButton(tooltip: 'Calendar', onPressed: widget.onOpenCalendar, icon: const Icon(Icons.calendar_month_rounded)),
          IconButton(tooltip: 'Refresh dashboard', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading ? const _DashboardSkeleton() : RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            FadeSlideIn(index: 0, child: _hero(scheme, billing, monthly.length, present, change)),
            const SizedBox(height: 16),
            FadeSlideIn(index: 1, child: PremiumCard(
              onTap: widget.onOpenEvents,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  _iconTile(scheme.primary, Icons.event_available_rounded),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Event Management', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    Text('${_bills.length} saved events · Staff counts & Total TA', style: theme.textTheme.bodySmall),
                  ])),
                  Icon(Icons.arrow_forward_ios_rounded, size: 16, color: scheme.primary),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: _quickCount('Boys', _bills.fold<int>(0, (v, b) => v + b.boys.length))),
                  Expanded(child: _quickCount('SP', _bills.fold<int>(0, (v, b) => v + b.spList.length))),
                  Expanded(child: _quickCount('CP', _bills.fold<int>(0, (v, b) => v + b.cpList.length))),
                  Expanded(child: _quickCount('Hosting', _bills.fold<int>(0, (v, b) => v + b.hostingHeadCount))),
                ]),
              ]),
            )),
            const SizedBox(height: 22),
            FadeSlideIn(index: 2, child: Row(children: [
              Expanded(child: Text('Monthly analytics', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
              IconButton(tooltip: 'Previous month', onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)), icon: const Icon(Icons.chevron_left_rounded)),
              AnimatedSwitcher(
                duration: Motion.of(context, Motion.fast),
                child: Text(DateFormat('MMM yyyy').format(_month), key: ValueKey<String>(DateFormat('yyyyMM').format(_month)), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              IconButton(tooltip: 'Next month', onPressed: _month.year == now.year && _month.month == now.month ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)), icon: const Icon(Icons.chevron_right_rounded)),
            ])),
            const SizedBox(height: 10),
            FadeSlideIn(index: 3, child: Row(children: [
              Expanded(child: _metric('Staff wages', wages, Icons.groups_2_rounded, const Color(0xFF3B82F6))),
              const SizedBox(width: 12),
              Expanded(child: _metric('Staff TA', ta, Icons.directions_car_rounded, const Color(0xFF14B8A6))),
            ])),
            const SizedBox(height: 12),
            FadeSlideIn(index: 4, child: Row(children: [
              Expanded(child: _metric('Other expenses', other, Icons.receipt_long_rounded, const Color(0xFFF59E0B))),
              const SizedBox(width: 12),
              Expanded(child: _metric('Setting bill', setting, Icons.tune_rounded, const Color(0xFF8B5CF6))),
            ])),
            const SizedBox(height: 14),
            FadeSlideIn(index: 5, child: PremiumCard(
              padding: const EdgeInsets.all(15),
              child: Row(children: [
                Icon(change == null || change >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                    color: change == null || change >= 0 ? const Color(0xFF16A36A) : const Color(0xFFDC4545)),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Compared with previous month', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  Text(change == null ? 'No previous month data' : '${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)}% billing',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                ])),
                Text(_money(previousBilling), style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
              ]),
            )),
            const SizedBox(height: 22),
            FadeSlideIn(index: 6, child: const SectionHeader('Billing trend · last 6 months')),
            const SizedBox(height: 10),
            FadeSlideIn(index: 6, child: hasTrend
                ? PremiumCard(child: AnimatedBarChart(data: trend))
                : const AnimatedEmptyState(icon: Icons.bar_chart_rounded, title: 'No billing history yet', message: 'Saved events will build your monthly billing chart.')),
            const SizedBox(height: 22),
            const SectionHeader('Monthly breakdown'),
            const SizedBox(height: 10),
            PremiumCard(child: Column(children: [
              _breakdown('Staff wages', wages, billing),
              _breakdown('TA', ta, billing),
              _breakdown('Other expenses', other, billing),
              _breakdown('Setting bill', setting, billing, last: true),
            ])),
            const SizedBox(height: 22),
            SectionHeader('Recent events', trailing: Text('${_bills.length} total', style: theme.textTheme.bodySmall)),
            const SizedBox(height: 10),
            if (recent.isEmpty)
              const AnimatedEmptyState(icon: Icons.event_available_rounded, title: 'No saved events yet', message: 'Create an event in Outing and it will appear here.')
            else
              ...[
                for (var i = 0; i < recent.take(5).length; i++)
                  FadeSlideIn(index: i, child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _recentTile(recent[i], scheme),
                  )),
              ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: scheme.surfaceContainerHighest.withValues(alpha: .55), borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                Icon(Icons.cloud_done_outlined, color: scheme.primary),
                const SizedBox(width: 10),
                const Expanded(child: Text('Your billing data is stored locally first. Cloud sync continues through the existing sync queue.', style: TextStyle(fontSize: 12, height: 1.4))),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hero(ColorScheme scheme, double billing, int events, int present, double? change) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: dark ? const [Color(0xFF16302A), Color(0xFF0A0F0E)] : const [Color(0xFF103B43), Color(0xFF0B5D4B)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white.withValues(alpha: .08)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('TOTAL BILLING', style: TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
          const Spacer(),
          if (change != null) StatusBadge(
            label: '${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)}%',
            color: change >= 0 ? const Color(0xFF6EE7B7) : const Color(0xFFFCA5A5),
            icon: change >= 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
          ),
        ]),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedCounter(value: billing, prefix: '₹', style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1)),
        ),
        const SizedBox(height: 16),
        Row(children: [
          _heroMetric('Events', events),
          const SizedBox(width: 26),
          _heroMetric('Present entries', present),
        ]),
      ]),
    );
  }

  Widget _heroMetric(String label, int value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AnimatedCounter(value: value.toDouble(), style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
      ]);

  Widget _iconTile(Color color, IconData icon) => Container(
        width: 42, height: 42,
        decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(13)),
        child: Icon(icon, color: color),
      );

  Widget _quickCount(String label, int value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AnimatedCounter(value: value.toDouble(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ]);

  Widget _metric(String title, double value, IconData icon, Color accent) => PremiumCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _iconTile(accent, icon),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedCounter(value: value, prefix: '₹', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -.3)),
          ),
          const SizedBox(height: 2),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall),
        ]),
      );

  Widget _breakdown(String label, double value, double total, {bool last = false}) {
    final ratio = total <= 0 ? 0.0 : (value / total).clamp(0.0, 1.0);
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 14),
      child: Column(children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
          Text(_money(value), style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 7),
        AnimatedProgressBar(value: ratio),
      ]),
    );
  }

  Widget _recentTile(CateringBill bill, ColorScheme scheme) {
    final title = bill.eventName.isNotEmpty ? bill.eventName : (bill.auditoriumName.isEmpty ? 'Untitled event' : bill.auditoriumName);
    return PremiumCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        _iconTile(scheme.primary, Icons.event_note_rounded),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(DateFormat('dd MMM yyyy').format(bill.date), style: Theme.of(context).textTheme.bodySmall),
        ])),
        const SizedBox(width: 8),
        Text(_money(bill.getAllTotalBill(bill.taMultiplier)), style: const TextStyle(fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class _DashboardSkeleton extends StatelessWidget {
  const _DashboardSkeleton();
  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      children: const [
        SkeletonBox(height: 140, radius: 26),
        SizedBox(height: 16),
        SkeletonBox(height: 96, radius: 22),
        SizedBox(height: 22),
        Row(children: [Expanded(child: SkeletonBox(height: 100, radius: 22)), SizedBox(width: 12), Expanded(child: SkeletonBox(height: 100, radius: 22))]),
        SizedBox(height: 12),
        Row(children: [Expanded(child: SkeletonBox(height: 100, radius: 22)), SizedBox(width: 12), Expanded(child: SkeletonBox(height: 100, radius: 22))]),
      ],
    );
  }
}
