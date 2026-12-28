# rebuildcop

**Turn unnecessary Flutter widget rebuilds into failing `flutter test` runs.**

Open a window around an interaction in a widget test, close it, and assert
how often each widget rebuilt. A screen that starts rebuilding too much is
caught in CI, with a table of what rebuilt, instead of showing up later as
jank on a mid-range phone. A rebuild count is deterministic: the same code
gives the same number on a laptop and on a slow CI runner.

[![pub version](https://img.shields.io/pub/v/rebuildcop)](https://pub.dev/packages/rebuildcop)
[![pub points](https://img.shields.io/pub/points/rebuildcop)](https://pub.dev/packages/rebuildcop/score)
[![CI](https://github.com/saimskywalker/rebuildcop/actions/workflows/ci.yml/badge.svg)](https://github.com/saimskywalker/rebuildcop/actions/workflows/ci.yml)
[![Flutter](https://img.shields.io/badge/flutter-%E2%89%A5%203.27-02569B?logo=flutter)](https://docs.flutter.dev/release/archive)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/saimskywalker/rebuildcop/blob/main/LICENSE)

![runs in flutter test](https://img.shields.io/badge/runs%20in-flutter%20test-02569B)
![no device needed](https://img.shields.io/badge/device-not%20needed-lightgrey)
![network: none](https://img.shields.io/badge/network-none-success)
![status: maintenance](https://img.shields.io/badge/status-maintenance-yellow)

![A failing flutter test: ProductTile rebuilt 15 times against a budget of 0, with the busiest widget types listed](https://raw.githubusercontent.com/saimskywalker/rebuildcop/main/doc/images/terminal.png)

<sub>Part of the `flutter test` output for a clock that ticks with `setState` at the root of a shop screen
([`example/lib/set_state/ticking_shop.dart`](https://github.com/saimskywalker/rebuildcop/blob/main/example/lib/set_state/ticking_shop.dart)),
three ticks, budget zero, Flutter 3.47.7. The screen itself rebuilt three times and took the product list with it.</sub>

**Status:** in maintenance. Bug reports and pull requests are reviewed; new
features are on hold.

[Install](#install) · [What it does](#what-it-does) · [Budgets and baselines](#budgets-and-baselines) · [CI](#run-it-in-ci) · [Your data](#your-data) · [Upgrading](#upgrading) · [Contributing](#contributing)

## Install

Needs Flutter 3.27 (Dart 3.6) or newer. CI runs the suite on Flutter 3.27.4
and 3.47.7 on Linux.

```sh
flutter pub add --dev rebuildcop
```

Keep it in `dev_dependencies` and import it only from tests: it depends on
`flutter_test`, and anything imported from `lib/` is compiled into release
builds. A window refuses to open outside `flutter test`. Add one test to the
app's suite that fails, naming the file and line, if the package is listed
under `dependencies` or imported from `lib/`:

```dart
// test/rebuild_budget_guard_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:rebuildcop/guard.dart';

void main() =>
    test('rebuild budgets stay out of the app', expectRebuildBudgetIsTestOnly);
```

`dart run rebuildcop:check` runs the same check without `flutter test`:

```text
$ dart run rebuildcop:check
rebuildcop must stay out of the app in shop: it depends on flutter_test, and every dependency and every import from lib/ is compiled into release builds.
  lib/debug_menu.dart:3: imports package:rebuildcop/rebuildcop.dart. Import it only from test/ or integration_test/.
```

| Exit code | Meaning |
|:---:|---|
| `0` | The package is a dev dependency only and is not imported from `lib/` |
| `1` | It is under `dependencies`, or a file under `lib/` imports or exports it |
| `2` | Bad arguments, no `pubspec.yaml`, or a file that cannot be read |

Leave the `depend_on_referenced_packages` lint on (`flutter_lints` enables
it); it flags a `lib/` import of a dev dependency.

## What it does

Open a window, run one interaction, close the window, assert:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:rebuildcop/rebuildcop.dart';

void main() {
  testWidgets('scrolling the feed never rebuilds the tab bar', (tester) async {
    await tester.pumpWidget(const MyApp());

    final window = RebuildWindow.open(label: 'scroll the feed');
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    window.close();

    expect(window, interactionHappened(scrollOffsetMoved: find.byType(ListView)));
    expect(window, rebuiltAtMost(0, of: TabBar));
  });
}
```

The window listens to Flutter's
[`debugOnRebuildDirtyWidget`](https://api.flutter.dev/flutter/widgets/debugOnRebuildDirtyWidget.html)
hook, the one DevTools' "Track widget rebuilds" uses, so there is nothing to
add to the app's widgets.

| Matcher | Fails when |
|---|---|
| `rebuiltAtMost(n, of: T)` | widgets of exactly type `T` rebuilt more than `n` times; `named: '_Private'` for private types, neither for every rebuild |
| `subtreeRebuiltAtMost(n, under: finder)` | the subtree under what the finder finds rebuilt more than `n` times, optionally only type `of:` |
| `mountedAtMost(n, of: T)` | more than `n` elements were built for the first time: a `UniqueKey()` in `build`, or a subtree that remounts and loses its `State` |
| `interactionHappened(...)` | the interaction left no trace: the scroll offset did not move, a fake was not called, or a type never rebuilt |
| `matchesRebuildBaseline(path, key:)` | a count is over the budget stored in a JSON file |

A budget for a type that never appeared in the window fails instead of
passing, because it could never fail (a renamed widget, or a test importing
a same-named widget from another library). Pass `allowAbsent: true` to keep
one anyway. Pair every budget with `interactionHappened`: a drag that missed
also rebuilds nothing.

For rebuilds that no tap causes, `package:rebuildcop/scenarios.dart` opens a
window around a change of the keyboard, text size, brightness, language or
screen size, and throws if the change never reached the app:

```dart
final window = await RebuildScenarios.keyboardOpens(tester);
expect(window, rebuiltAtMost(0, of: OrderSummary));
```

![known gap](https://img.shields.io/badge/known%20gap-render--object%20widgets-bf8700)
Render-object widgets (`Padding`, `ColoredBox`, `Column`, ...) are mostly not
counted: Flutter updates them without calling the hook
([flutter/flutter#71626](https://github.com/flutter/flutter/issues/71626)).
Budget the widget that builds them.
[The FAQ](https://github.com/saimskywalker/rebuildcop/blob/main/doc/faq.md)
has the details.

## Budgets and baselines

Never guess a budget. Run the test in print mode and every window prints
its counts when it closes, and every matcher its measurement:

```text
$ flutter test --dart-define=PRINT_REBUILDS=true test/set_state_test.dart \
    --plain-name "BEFORE: at the screen root"
[rebuildcop] window "three clock ticks": 42 rebuilds, 0 mounts
  18  Text
  15  ProductTile
   3  ClockText
   3  ProductList
   3  TickingShopSlow
[rebuildcop] ProductTile rebuilt in "three clock ticks": measured 15, budget 0 (OVER)
```

For a screen with several hot spots, keep the budgets in a JSON file next to
the test, like a golden file, so every increase is a one-line diff in
review:

```dart
expect(
  window,
  matchesRebuildBaseline(
    'rebuild_budgets/feed.json',
    key: 'scroll the feed',
    types: [FeedTile, TabBar],
    named: ['_FeedHeader'],
  ),
);
```

```sh
flutter test --dart-define=UPDATE_REBUILD_BUDGETS=true test/feed_test.dart
```

| `--dart-define` | Effect |
|---|---|
| `PRINT_REBUILDS=true` | Print every window's per-type counts and every measurement beside its budget |
| `UPDATE_REBUILD_BUDGETS=true` | Write measured counts into baseline files instead of comparing. Never in CI. |

[Measuring budgets](https://github.com/saimskywalker/rebuildcop/blob/main/doc/budgets.md),
[the full API](https://github.com/saimskywalker/rebuildcop/blob/main/doc/api.md) and
[examples for setState, keys, Riverpod, Provider and Bloc](https://github.com/saimskywalker/rebuildcop/blob/main/doc/examples.md)
go further.

## Run it in CI

It is plain `flutter test`: no device, emulator or `integration_test`.

```yaml
jobs:
  test:
    runs-on: ubuntu-latest
    permissions:
      contents: read
    steps:
      - uses: actions/checkout@v7
        with:
          persist-credentials: false
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
      - run: flutter pub get
      - run: dart run rebuildcop:check   # optional: fails fast, before the tests
      - run: flutter test
```

Under `flutter test --platform chrome` the window and the budget matchers
work; baseline files and the guard need a file system and throw
`UnsupportedError`.

## Your data

rebuildcop runs inside your tests and keeps everything on the machine:

- **No network.** No requests, no telemetry, no update check.
  `test/architecture_test.dart` fails if code that opens a connection is
  added.
- **Reads** only the widget tree in memory, the baseline files you name,
  and, for the guard, the app's `pubspec.yaml` and the `.dart` files under
  its `lib/`.
- **Writes** only baseline files, only with `UPDATE_REBUILD_BUDGETS=true`,
  at the path you pass.
- **No private paths in messages.** Failures show paths relative to the
  working directory, so a pasted failure does not carry your home directory
  or user name.
- **No hook left behind.** The rebuild hook is taken only while a window is
  open, and a hook that was there before is put back.

Report a problem privately, as
[SECURITY.md](https://github.com/saimskywalker/rebuildcop/blob/main/SECURITY.md)
describes.

## Upgrading

Upgrading Flutter can move counts that include Flutter's own widgets.
Baseline files remember the version that recorded them, and
[Upgrading Flutter](https://github.com/saimskywalker/rebuildcop/blob/main/doc/budgets.md#upgrading-flutter)
says what to do.

0.4.0 adds to the API and changes nothing in it. Baseline files are read as
they are; the next recording adds a `$meta` entry, which rebuildcop 0.3.x
rejects, so upgrade everyone who runs the tests first. From older versions:

- **From 0.2.x:** the window class is `RebuildWindow` and print mode is
  `--dart-define=PRINT_REBUILDS=true`. Baseline files are read as they are.
- **From `imaji_rebuild_budget`:** replace the dev dependency with
  `rebuildcop`, change `package:imaji_rebuild_budget/` imports to
  `package:rebuildcop/`, and run `dart run rebuildcop:check`.

Details in the
[CHANGELOG](https://github.com/saimskywalker/rebuildcop/blob/main/CHANGELOG.md).

## Contributing

The package is in maintenance, so the work that helps most is bug reports,
tests and docs. You do not need to know Flutter's internals to start: the
issues below say what to change, where, and how to tell you are done.

[![good first issue](https://img.shields.io/github/issues/saimskywalker/rebuildcop/good%20first%20issue?label=good%20first%20issue&color=7057ff)](https://github.com/saimskywalker/rebuildcop/issues?q=is%3Aopen+label%3A%22good+first+issue%22+label%3Aaccepted)
[![help wanted](https://img.shields.io/github/issues/saimskywalker/rebuildcop/help%20wanted?label=help%20wanted&color=008672)](https://github.com/saimskywalker/rebuildcop/issues?q=is%3Aopen+label%3A%22help+wanted%22+label%3Aaccepted)
[![documentation](https://img.shields.io/github/issues/saimskywalker/rebuildcop/documentation?label=documentation&color=0075ca)](https://github.com/saimskywalker/rebuildcop/issues?q=is%3Aopen+label%3Adocumentation+label%3Aaccepted)

### Pick something

| Label | What it means |
|---|---|
| `good first issue` | Small and self-contained. The issue lists the files to touch and a "Done when" checklist. |
| `help wanted` | Bigger, or needs some Flutter framework background. Ask in the issue if anything is unclear. |
| `documentation` | Docs, examples and FAQ answers. |
| `bug` | Something does not work as documented. A failing test is the best start. |
| `accepted` | Ready to work on. Only issues with this label can be closed by a pull request. |

Comment on the issue before you start, so two people do not do the same
work. Found a rebuild the window misses, or a wrong count? Open an issue
with the smallest `testWidgets` that shows it and your `flutter --version`.

### Make the change

```sh
git clone https://github.com/<you>/rebuildcop && cd rebuildcop
flutter pub get --no-example
dart format bin lib test && flutter analyze bin lib test && flutter test
(cd example && flutter pub get && flutter analyze && flutter test)
```

### What a pull request needs

The `PR rules` check enforces the first four:

- **`Closes #N`** pointing at an `accepted` issue, one issue per pull
  request.
- **A test** for every change under `lib/`, `bin/` or `example/lib/`. A bug
  fix comes with a test that fails without it.
- **At most 400 changed lines**, and no `// ignore:` or changes to
  `analysis_options.yaml`.
- **At most 2 open pull requests** per person.
- **Measured, not guessed.** Rebuild counts in tests and docs come from a
  print-mode run.
- **AI use is fine.** Say which tool and model in the template's "AI use"
  section, write the description yourself, and make sure you understand
  every line you submit.

[CONTRIBUTING.md](https://github.com/saimskywalker/rebuildcop/blob/main/CONTRIBUTING.md)
has the details, and
[AGENTS.md](https://github.com/saimskywalker/rebuildcop/blob/main/AGENTS.md)
is the brief to give a coding agent.

### What you can expect

A reply on new issues and pull requests within 3 days, and a review within
7 days of the checks going green. If that slips, a comment pinging the
maintainer is welcome.

Please follow the
[code of conduct](https://github.com/saimskywalker/rebuildcop/blob/main/CODE_OF_CONDUCT.md).

## Trademarks

Flutter and Dart are trademarks of Google LLC. This project is not
affiliated with or endorsed by Google.

## License

MIT © saimskywalker. See [LICENSE](https://github.com/saimskywalker/rebuildcop/blob/main/LICENSE).
