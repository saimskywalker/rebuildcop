import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rebuildcop/rebuildcop.dart';
import 'package:rebuildcop_example/main.dart' as app;
import 'package:rebuildcop_example/set_state/ticking_shop.dart';

void main() {
  testWidgets('the app shows the fixed shop screen', (tester) async {
    app.main();
    await tester.pump();

    final window = RebuildWindow.open(label: 'one clock tick');
    await tester.pump(const Duration(seconds: 1));
    window.close();

    expect(find.text('Lamp'), findsOneWidget);
    expect(window, interactionHappened(rebuilt: ClockText));
    expect(window, rebuiltAtMost(0, of: ProductList));
    await tester.pumpWidget(const SizedBox());
  });
}
