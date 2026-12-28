# Measuring budgets and baseline files

## Measuring a budget (print mode)

Never guess a budget. Run the interaction, read the count, write that number
down:

```sh
flutter test --dart-define=PRINT_REBUILDS=true test/feed_test.dart
```

```
[rebuildcop] window "three clock ticks": 42 rebuilds, 0 mounts
  18  Text
  15  ProductTile
   3  ClockText
   3  ProductList
   3  TickingShopSlow
[rebuildcop] ProductTile rebuilt in "three clock ticks": measured 15, budget 0 (OVER)
```

Every window prints its per-type counts when it closes, and every budget
matcher prints its measurement beside its budget. A budget set above what the
code does today hides the next regression up to the slack; raising one is a
decision to accept more rebuilds, to be made in review, not the fix for a red
test.

## Baseline files

For screens with several hot spots, keep the budgets in a JSON file next to
the test, like a golden file:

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

Write (or rewrite) it from the measured counts:

```sh
flutter test --dart-define=UPDATE_REBUILD_BUDGETS=true test/feed_test.dart
```

```json
{
  "$meta": {
    "schema": 1,
    "flutter": "3.47.7",
    "dart": "3.13.5"
  },
  "scroll the feed": {
    "FeedTile": 12,
    "TabBar": 0,
    "_FeedHeader": 1
  }
}
```

Commit the file. From then on, a budget increase is a one-line diff a reviewer
sees. A missing file, key or type fails with the command to record it, and a
budget for a type the test no longer tracks fails too, so the file always
matches the test. A tracked type that never appeared in the window fails as
well, in update mode too, so a renamed widget cannot leave a budget behind
that always passes; pass `allowAbsent: true` if one may be missing. Keep one baseline file per test file (test files run in
parallel), and never enable update mode in CI.

`$meta` says which SDK recorded the file. It is not a budget and cannot fail
a test. Files from before 0.4.0 have none and stay valid; the entry is added
the next time you record. Flutter 3.27 does not tell a test its version, so
there only `dart` is written.

## Upgrading Flutter

A new Flutter version can rebuild its own widgets differently, so a count can
change although the app did not. Budgets on your own widget types rarely
move; totals and subtree budgets include Flutter's widgets and may.

1. Run the suite on the new version, with no other change in the commit.
2. A failed baseline from another version says so:
   `Baseline recorded on Flutter 3.47.7, this run is 3.50.4. If the app did
   not change, re-measure in a separate commit.`
3. Look at the table in the failure. If your own widgets rebuild more often,
   find out why before you touch a budget.
4. Record the baselines again with `UPDATE_REBUILD_BUDGETS=true`, in a commit
   that contains nothing else, so the review shows which counts moved.

`test/hook_contract_test.dart` in this repository checks the Flutter
behaviour the counts rest on. If it fails on a version, counts are different
there for everyone.
