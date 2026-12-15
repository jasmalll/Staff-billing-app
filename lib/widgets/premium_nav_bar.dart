import 'package:flutter/material.dart';
import 'animation_kit.dart';

class PremiumNavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  const PremiumNavItem(this.icon, this.selectedIcon, this.label);
}

/// Floating bottom navigation with a sliding active indicator. [selectedIndex]
/// may be -1 when the visible page is not one of the bar's destinations
/// (e.g. Manage or Calendar), in which case the indicator fades out.
class PremiumNavBar extends StatelessWidget {
  final List<PremiumNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  const PremiumNavBar({super.key, required this.items, required this.selectedIndex, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: Container(
        height: 70,
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: scheme.outlineVariant),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .35 : .08), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth / items.length;
          final visible = selectedIndex >= 0 && selectedIndex < items.length;
          return Stack(children: [
            AnimatedPositioned(
              duration: Motion.of(context, const Duration(milliseconds: 320)),
              curve: Curves.easeOutBack,
              left: (visible ? selectedIndex : 0) * w + 6,
              top: 7,
              width: w - 12,
              height: 56,
              child: AnimatedOpacity(
                duration: Motion.of(context, Motion.fast),
                opacity: visible ? 1 : 0,
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: dark ? .16 : .11),
                    borderRadius: BorderRadius.circular(19),
                  ),
                ),
              ),
            ),
            Row(children: [
              for (var i = 0; i < items.length; i++)
                SizedBox(width: w, child: _NavButton(item: items[i], selected: i == selectedIndex, onTap: () {
                  if (i != selectedIndex) Haptics.tap();
                  onSelected(i);
                })),
            ]),
          ]);
        }),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final PremiumNavItem item;
  final bool selected;
  final VoidCallback onTap;
  const _NavButton({required this.item, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            height: 70,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedScale(
                scale: selected ? 1.12 : 1,
                duration: Motion.of(context, Motion.medium),
                curve: Curves.easeOutBack,
                child: AnimatedSwitcher(
                  duration: Motion.of(context, Motion.fast),
                  child: Icon(selected ? item.selectedIcon : item.icon, key: ValueKey<bool>(selected), size: 23, color: color),
                ),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: Motion.of(context, Motion.fast),
                style: TextStyle(fontSize: 10.5, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: color, letterSpacing: .1),
                child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
