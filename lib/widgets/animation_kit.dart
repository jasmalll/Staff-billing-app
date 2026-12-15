import 'dart:ui' show FontFeature;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// Shared motion constants. Every animation in the redesign goes through
/// these so reduced-motion settings are honoured in one place.
class Motion {
  Motion._();
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration medium = Duration(milliseconds: 280);
  static const Duration slow = Duration(milliseconds: 600);
  static const Curve curve = Curves.easeOutCubic;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  static Duration of(BuildContext context, Duration d) =>
      reduced(context) ? Duration.zero : d;
}

/// Lightweight haptics wrapper (no-ops on platforms without a vibrator).
class Haptics {
  Haptics._();
  static void tap() => HapticFeedback.selectionClick();
  static void success() => HapticFeedback.lightImpact();
  static void error() => HapticFeedback.mediumImpact();
}

/// Fade + small upward slide. [index] staggers siblings without timers, by
/// delaying the start inside a single controller (so nothing is left pending).
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int index;
  final double dy;
  const FadeSlideIn({super.key, required this.child, this.index = 0, this.dy = 14});

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _t;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final step = math.min(widget.index, 8);
    const base = 320;
    final delay = step * 45;
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: base + delay));
    _t = CurvedAnimation(
      parent: _c,
      curve: Interval(delay / (base + delay), 1, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _t.value.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, (1 - _t.value) * widget.dy), child: child),
      ),
    );
  }
}

/// Scale-down press feedback for any tappable surface.
class PressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool haptic;
  final BorderRadius? borderRadius;
  const PressScale({super.key, required this.child, this.onTap, this.onLongPress, this.haptic = false, this.borderRadius});

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null && widget.onLongPress == null) return;
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) Haptics.tap();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: Motion.of(context, const Duration(milliseconds: 110)),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Surface used for every card in the redesign.
class PremiumCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Gradient? gradient;
  final double radius;
  const PremiumCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.gradient,
    this.radius = 22,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? scheme.surface : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .30 : .05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) return box;
    return PressScale(onTap: onTap, haptic: true, child: box);
  }
}

/// Counts smoothly to [value]. Re-targets from the current value on change.
class AnimatedCounter extends StatelessWidget {
  final double value;
  final String prefix;
  final TextStyle? style;
  final bool currency;
  final Duration duration;
  const AnimatedCounter({
    super.key,
    required this.value,
    this.prefix = '',
    this.style,
    this.currency = false,
    this.duration = const Duration(milliseconds: 800),
  });

  static final NumberFormat _money = NumberFormat('#,##,##0.##');
  static final NumberFormat _whole = NumberFormat('#,##,##0');

  @override
  Widget build(BuildContext context) {
    final hasFraction = (value - value.roundToDouble()).abs() > 0.004;
    final base = DefaultTextStyle.of(context).style.merge(style);
    final textStyle = base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: Motion.of(context, duration),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        final settled = (v - value).abs() < 0.005;
        final f = (hasFraction && settled) ? _money : _whole;
        final shown = settled ? v : v.roundToDouble();
        return Text('$prefix${f.format(shown)}', maxLines: 1, softWrap: false, style: textStyle);
      },
    );
  }
}

/// Horizontal progress bar whose fill animates to [value] (0..1).
class AnimatedProgressBar extends StatelessWidget {
  final double value;
  final Color? color;
  final double height;
  const AnimatedProgressBar({super.key, required this.value, this.color, this.height = 7});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = color ?? scheme.primary;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
          duration: Motion.of(context, Motion.slow),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => FractionallySizedBox(
            widthFactor: v,
            child: Container(decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(height))),
          ),
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  const StatusBadge({super.key, required this.label, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .28)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 4)],
        Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .2)),
      ]),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const SectionHeader(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.2))),
      if (trailing != null) trailing!,
    ]);
  }
}

/// Shimmer-free pulsing placeholder (a single opacity animation is much
/// cheaper than a gradient shader on low-end phones).
class SkeletonBox extends StatefulWidget {
  final double height;
  final double? width;
  final double radius;
  const SkeletonBox({super.key, this.height = 16, this.width, this.radius = 12});

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!Motion.reduced(context)) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.surfaceContainerHighest;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          color: base.withValues(alpha: .45 + .4 * _c.value),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Empty state whose icon eases in. Used wherever real data is absent.
class AnimatedEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  const AnimatedEmptyState({super.key, required this.icon, required this.title, required this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.6, end: 1),
          duration: Motion.of(context, Motion.slow),
          curve: Curves.elasticOut,
          builder: (context, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            width: 56, height: 56,
            decoration: BoxDecoration(color: scheme.primary.withValues(alpha: .10), shape: BoxShape.circle),
            child: Icon(icon, size: 28, color: scheme.primary),
          ),
        ),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 4),
        Text(message, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, height: 1.4, color: scheme.onSurfaceVariant)),
      ]),
    );
  }
}

/// One bar of [BarChartData].
class BarChartData {
  final String label;
  final double value;
  const BarChartData(this.label, this.value);
}

/// Compact animated bar chart drawn with CustomPaint (no chart dependency).
class AnimatedBarChart extends StatelessWidget {
  final List<BarChartData> data;
  final double height;
  const AnimatedBarChart({super.key, required this.data, this.height = 120});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Motion.of(context, const Duration(milliseconds: 900)),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _BarPainter(
            data: data,
            progress: t,
            bar: scheme.primary,
            track: scheme.onSurface.withValues(alpha: .08),
            label: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  final List<BarChartData> data;
  final double progress;
  final Color bar;
  final Color track;
  final Color label;
  _BarPainter({required this.data, required this.progress, required this.bar, required this.track, required this.label});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    final maxV = data.fold<double>(0, (m, e) => math.max(m, e.value));
    const labelH = 18.0;
    final chartH = size.height - labelH;
    final slot = size.width / data.length;
    final barW = math.min(26.0, slot * .5);
    final paint = Paint();
    for (var i = 0; i < data.length; i++) {
      final cx = slot * i + slot / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - barW / 2, 0, barW, chartH), const Radius.circular(8));
      paint.color = track;
      canvas.drawRRect(rect, paint);
      final ratio = maxV <= 0 ? 0.0 : data[i].value / maxV;
      final h = math.max(ratio > 0 ? 4.0 : 0.0, chartH * ratio * progress);
      if (h > 0) {
        final fill = RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - barW / 2, chartH - h, barW, h), const Radius.circular(8));
        paint.color = bar.withValues(alpha: i == data.length - 1 ? 1 : .55);
        canvas.drawRRect(fill, paint);
      }
      final tp = TextPainter(
        text: TextSpan(text: data[i].label, style: TextStyle(color: label, fontSize: 10, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: slot);
      tp.paint(canvas, Offset(cx - tp.width / 2, chartH + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) =>
      old.progress != progress || old.data != data || old.bar != bar || old.track != track;
}
