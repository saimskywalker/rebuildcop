import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rebuildcop/rebuildcop.dart';
import 'package:rebuildcop/scenarios.dart';
import 'package:rebuildcop_example/environment/checkout.dart';

Widget _host(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

void main() {
  group('the keyboard slides in over a checkout form', () {
    testWidgets('BEFORE: MediaQuery.of rebuilds the summary every frame', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const CheckoutSlow()));

      final window = await RebuildScenarios.keyboardOpens(tester, steps: 5);

      // Caught: one rebuild per frame, though the summary shows nothing new.
      expect(window, isNot(rebuiltAtMost(0, of: OrderSummary)));
      expect(window.countOf(OrderSummary), 5);
    });

    testWidgets('AFTER: MediaQuery.sizeOf leaves it alone', (tester) async {
      await tester.pumpWidget(_host(const CheckoutFast()));

      // `reaches` proves the screen could have seen the keyboard.
      final window = await RebuildScenarios.keyboardOpens(
        tester,
        steps: 5,
        reaches: find.byType(CheckoutFast),
      );

      expect(window, rebuiltAtMost(0, of: OrderSummary));
    });

    testWidgets('AFTER: it still follows a rotation', (tester) async {
      await tester.pumpWidget(_host(const CheckoutFast()));

      final window = await RebuildScenarios.rotates(tester);

      expect(window, interactionHappened(rebuilt: OrderSummary));
    });
  });
}
