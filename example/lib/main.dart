import 'package:flutter/widgets.dart';

import 'set_state/ticking_shop.dart';

/// Runs the fixed shop screen. The interesting part of this example is in
/// `test/`: each file pairs an over-rebuilding widget (BEFORE) with its fix
/// (AFTER) and shows rebuildcop telling them apart.
void main() {
  runApp(
    WidgetsApp(
      color: const Color(0xFFFFFFFF),
      textStyle: const TextStyle(color: Color(0xFF000000)),
      builder: (_, _) => const ColoredBox(
        color: Color(0xFFFFFFFF),
        child: SafeArea(child: TickingShopFast()),
      ),
    ),
  );
}
