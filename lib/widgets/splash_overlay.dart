import 'package:flutter/material.dart';
import 'animation_kit.dart';

/// Shows the app shell immediately (so it can initialise behind the scenes)
/// and covers it with an animated CaterPro splash that fades away. Uses a
/// single AnimationController (no Timers) and removes itself when finished.
class SplashOverlay extends StatefulWidget {
  final Widget child;
  const SplashOverlay({super.key, required this.child});

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  bool _started = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _done = true;
      return;
    }
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _done = true);
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return Stack(children: [
      widget.child,
      Positioned.fill(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final fadeOut = 1 - Curves.easeIn.transform(((t - .72) / .28).clamp(0.0, 1.0));
            final logoT = Curves.easeOutBack.transform((t / .5).clamp(0.0, 1.0));
            final textT = Curves.easeOut.transform(((t - .25) / .35).clamp(0.0, 1.0));
            return IgnorePointer(
              ignoring: fadeOut < .05,
              child: Opacity(
                opacity: fadeOut,
                child: _SplashBody(logo: logoT, text: textT),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

class _SplashBody extends StatelessWidget {
  final double logo;
  final double text;
  const _SplashBody({required this.logo, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -.2),
          radius: 1.0,
          colors: [Color(0xFF0E2A26), Color(0xFF000000)],
        ),
      ),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Opacity(
            opacity: logo.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: .7 + .3 * logo,
              child: Container(
                width: 92, height: 92,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft, end: Alignment.bottomRight,
                    colors: [Color(0xFF8CE6C1), Color(0xFF1E9E76)],
                  ),
                  boxShadow: [BoxShadow(color: const Color(0xFF34D399).withValues(alpha: .35), blurRadius: 36, offset: const Offset(0, 12))],
                ),
                child: const Icon(Icons.restaurant_menu_rounded, size: 46, color: Color(0xFF04211A)),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Opacity(
            opacity: text,
            child: Transform.translate(
              offset: Offset(0, (1 - text) * 10),
              child: const Column(children: [
                Text('CaterPro', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -.8, decoration: TextDecoration.none)),
                SizedBox(height: 6),
                Text('Staff billing & management', style: TextStyle(color: Color(0xFF9FB8B0), fontSize: 13, fontWeight: FontWeight.w500, decoration: TextDecoration.none)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
