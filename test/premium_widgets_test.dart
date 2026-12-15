import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:billing/widgets/animation_kit.dart';
import 'package:billing/widgets/premium_nav_bar.dart';

void main() {
  testWidgets('AnimatedCounter settles on the exact value', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AnimatedCounter(value: 12345, prefix: '₹'))));
    await tester.pumpAndSettle();
    expect(find.text('₹12,345'), findsOneWidget);
  });

  testWidgets('AnimatedCounter keeps fractional values once settled', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AnimatedCounter(value: 99.5, prefix: '₹'))));
    await tester.pumpAndSettle();
    expect(find.text('₹99.5'), findsOneWidget);
  });

  testWidgets('PremiumNavBar reports taps and shows labels', (tester) async {
    int? tapped;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        bottomNavigationBar: PremiumNavBar(
          selectedIndex: 0,
          onSelected: (i) => tapped = i,
          items: const [
            PremiumNavItem(Icons.home_outlined, Icons.home, 'One'),
            PremiumNavItem(Icons.work_outline, Icons.work, 'Two'),
          ],
        ),
      ),
    ));
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    expect(tapped, 1);
  });

  testWidgets('FadeSlideIn shows its child after animating', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: FadeSlideIn(index: 3, child: Text('hello')))));
    await tester.pumpAndSettle();
    expect(find.text('hello'), findsOneWidget);
  });
}
