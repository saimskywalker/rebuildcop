/// One-line rebuild windows for changes that come from the device: the
/// keyboard, the text size, dark mode, the language and the screen size.
///
/// ```dart
/// import 'package:rebuildcop/rebuildcop.dart';
/// import 'package:rebuildcop/scenarios.dart';
///
/// final window = await RebuildScenarios.keyboardOpens(tester);
/// expect(window, rebuiltAtMost(0, of: OrderSummary));
/// ```
///
/// Import this library from tests only: it depends on `flutter_test`.
library;

export 'src/scenarios/rebuild_scenarios.dart' show RebuildScenarios;
