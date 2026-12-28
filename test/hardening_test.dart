// Broken or unusual input: the guard must report it, never crash or miss a
// file the compiler would see, and no message may carry the absolute path of
// the user's checkout.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rebuildcop/guard.dart';
import 'package:rebuildcop/rebuildcop.dart';
import 'package:rebuildcop/src/cli/guard_check.dart';

import 'support/fixtures.dart';
import 'support/package_fixture.dart';

const _import = "import 'package:rebuildcop/rebuildcop.dart';\n";

/// Runs the command-line check and returns its exit code and output.
({int code, String out, String err}) _check(List<String> args) {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = runGuardCheck(args, out: out, err: err);
  return (code: code, out: '$out', err: '$err');
}

/// Makes [directory] the working directory until the test ends.
void _workIn(String directory) {
  final previous = Directory.current;
  Directory.current = directory;
  addTearDown(() => Directory.current = previous);
}

/// Makes [path] unreadable until the test ends; false when that has no
/// effect (Windows, or running as root), so the test can be skipped.
bool _makeUnreadable(String path) {
  if (Platform.isWindows) return false;
  Process.runSync('chmod', ['000', path]);
  addTearDown(() => Process.runSync('chmod', ['755', path]));
  try {
    File(path).readAsBytesSync();
    return false;
  } on FileSystemException {
    return true;
  }
}

void main() {
  group('the guard reads every file the compiler would', () {
    test('a file under lib/ that is a symbolic link', () {
      final root = writePackage({
        'pubspec.yaml': 'name: shop\n',
        'shared/debug_menu.dart': _import,
      });
      Link('$root/lib/debug_menu.dart')
          .createSync('../shared/debug_menu.dart', recursive: true);

      final result = _check([root]);

      expect(result.code, 1, reason: result.out);
      expect(result.err, contains('  lib/debug_menu.dart:1: imports '));
    });

    test('a linked directory, read once even when a link loops back', () {
      final root = writePackage({
        'pubspec.yaml': 'name: shop\n',
        'shared/menus/debug.dart': _import,
      });
      Link('$root/lib/menus').createSync('../shared/menus', recursive: true);
      Link('$root/shared/menus/again').createSync('.');

      final result = _check([root]);

      expect(result.code, 1);
      expect(
        RegExp('imports package:rebuildcop/').allMatches(result.err).length,
        1,
        reason: result.err,
      );
      expect(result.err, contains('  lib/menus/debug.dart:1: imports '));
    });

    test('a file that is not UTF-8 is still checked', () {
      final root = writePackage({'pubspec.yaml': 'name: shop\n'});
      File('$root/lib/legacy.dart')
        ..createSync(recursive: true)
        // "// café" in Latin-1, then the import.
        ..writeAsBytesSync([
          ...'// caf'.codeUnits,
          0xe9,
          0x0a,
          ..._import.codeUnits,
        ]);

      final result = _check([root]);

      expect(result.code, 1, reason: result.err);
      expect(result.err, contains('  lib/legacy.dart:2: imports '));
    });

    test('a pubspec with a byte order mark and CRLF line endings', () {
      final root = writePackage({'pubspec.yaml': ''});
      File('$root/pubspec.yaml').writeAsBytesSync([
        0xef,
        0xbb,
        0xbf,
        ...'dependencies:\r\n  rebuildcop: ^0.3.0\r\nname: shop\r\n'.codeUnits,
      ]);

      final result = _check([root]);

      expect(result.code, 1);
      expect(result.err, contains('  pubspec.yaml:2: rebuildcop is under'));
    });
  });

  group('a file the guard cannot read', () {
    test('stops the command with exit code 2 and no stack trace', () {
      final root = writePackage({
        'pubspec.yaml': 'name: shop\n',
        'lib/a.dart': _import,
      });
      if (!_makeUnreadable('$root/lib/a.dart')) {
        markTestSkipped('file permissions have no effect here');
        return;
      }

      final result = _check([root]);

      expect(result.code, 2);
      expect(
        result.err,
        startsWith('Cannot read lib/a.dart (Permission denied), so '
            'rebuildcop could not check the package.'),
      );
    });

    test('an unreadable pubspec.yaml too', () {
      final root = writePackage({'pubspec.yaml': 'name: shop\n'});
      if (!_makeUnreadable('$root/pubspec.yaml')) {
        markTestSkipped('file permissions have no effect here');
        return;
      }

      final result = _check([root]);

      expect(result.code, 2);
      expect(result.err, startsWith('Cannot read pubspec.yaml '));
    });

    test('fails expectRebuildBudgetIsTestOnly with the same message', () {
      final root = writePackage({
        'pubspec.yaml': 'name: shop\n',
        'lib/a.dart': _import,
      });
      if (!_makeUnreadable('$root/lib/a.dart')) {
        markTestSkipped('file permissions have no effect here');
        return;
      }

      expect(
        () => expectRebuildBudgetIsTestOnly(packageRoot: root),
        throwsA(
          isA<TestFailure>().having(
            (e) => e.message,
            'message',
            startsWith('Cannot read lib/a.dart (Permission denied)'),
          ),
        ),
      );
    });
  });

  group('messages show paths relative to the working directory', () {
    test('the command, given a package inside it', () {
      final root = writePackage({
        'apps/shop/pubspec.yaml': 'name: shop\n',
        'apps/shop/lib/a.dart': _import,
      });
      _workIn(root);

      final result = _check(['$root/apps/shop']);

      expect(
        result.err,
        startsWith('rebuildcop must stay out of the app in apps/shop: it '),
      );
      expect(result.err, isNot(contains(root)));
    });

    test('the command, run inside the package without arguments', () {
      final root = writePackage({
        'shop/pubspec.yaml': 'name: shop\n',
        'shop/lib/a.dart': '',
      });
      _workIn('$root/shop/lib');

      final result = _check([]);

      expect(result.code, 0);
      expect(
        result.out,
        'shop: rebuildcop is a dev dependency only and is not imported '
        'from lib/.\n',
      );
    });

    test('expectRebuildBudgetIsTestOnly', () {
      final root = writePackage({
        'shop/pubspec.yaml': 'name: shop\n',
        'shop/lib/a.dart': _import,
      });
      _workIn('$root/shop');

      expect(
        () => expectRebuildBudgetIsTestOnly(packageRoot: '$root/shop'),
        throwsA(
          isA<TestFailure>().having(
            (e) => e.message,
            'message',
            allOf(
              startsWith('rebuildcop must stay out of the app in shop: '),
              isNot(contains(root)),
            ),
          ),
        ),
      );
    });

    testWidgets('matchesRebuildBaseline', (tester) async {
      final root = writePackage({'pubspec.yaml': 'name: shop\n'});
      final screen = await showScreen(tester);
      final window = RebuildWindow.open();
      screen.bump();
      await tester.pump();
      window.close();
      _workIn(root);

      final matcher = matchesRebuildBaseline(
        '$root/test/budgets/home.json',
        key: 'bump',
        types: [CountLabel],
      );
      final state = <dynamic, dynamic>{};
      expect(matcher.matches(window, state), isFalse);
      final message = matcher
          .describeMismatch(window, StringDescription(), state, false)
          .toString();

      expect(
        message,
        'test/budgets/home.json does not exist; record it with flutter test '
        '--dart-define=UPDATE_REBUILD_BUDGETS=true.',
      );
    });
  });

  group('no output holds a GitHub Actions command from', () {
    // `::command::` runs at the start of a line, `##[command]` anywhere.
    const hostile = 'x ##[error]a\n::error::b ::error::c';
    final harmless = allOf(
      contains('error'),
      isNot(contains('##[')),
      isNot(contains(RegExp(r'(^|\s)::', multiLine: true))),
    );

    test('a file name under lib/', () {
      if (Platform.isWindows) return;
      final root = writePackage({
        'pubspec.yaml': 'name: shop\n',
        'lib/$hostile.dart': _import,
      });

      final result = _check([root]);

      expect(result.code, 1);
      expect(result.err, harmless);
      expect(
        () => expectRebuildBudgetIsTestOnly(packageRoot: root),
        throwsA(
            isA<TestFailure>().having((e) => e.message, 'message', harmless)),
      );
    });

    test('a file name that cannot be read', () {
      final root = writePackage({
        'pubspec.yaml': 'name: shop\n',
        'lib/x ##[error]a.dart': _import,
      });
      if (!_makeUnreadable('$root/lib/x ##[error]a.dart')) return;

      expect(_check([root]).err, harmless);
    });

    test('a package directory', () {
      if (Platform.isWindows) return;
      final parent = writePackage({'$hostile/pubspec.yaml': 'name: shop\n'});

      expect(_check(['$parent/$hostile']).out, harmless);
      expect(_check(['$parent/no $hostile']).err, harmless);
    });

    testWidgets('a baseline file, its path or its key', (tester) async {
      final dir = Directory.systemTemp.createTempSync('rebuild_hostile_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/x ##[error]a.json');
      final screen = await showScreen(tester);
      final window = RebuildWindow.open(label: hostile);
      screen.bump();
      await tester.pump();
      window.close();
      final matcher = matchesRebuildBaseline(
        file.path,
        key: hostile,
        types: [CountLabel],
      );

      file.writeAsStringSync(jsonEncode({
        hostile: {'CountLabel': 0, hostile: 1},
      }));
      expect(mismatchOf(matcher, window), harmless);
      expect(matcher.describe(StringDescription()).toString(), harmless);
      expect('$window', harmless);

      for (final broken in [
        '{"##[error]a": 3}',
        '{\n::error::a\n}',
        '{"##[error]a" 3}',
      ]) {
        file.writeAsStringSync(broken);
        expect(
          () => matcher.matches(window, {}),
          throwsA(isA<FormatException>()
              .having((e) => '$e', 'toString()', harmless)),
        );
      }
    });

    testWidgets('a label in print mode', (tester) async {
      await showScreen(tester);
      final printed = <String>[];
      RebuildWindow.printCounts = true;
      addTearDown(() => RebuildWindow.printCounts = false);
      runZoned(
        () {
          final window = RebuildWindow.open(label: hostile)..close();
          rebuiltAtMost(0, of: CountLabel).matches(window, {});
        },
        zoneSpecification: ZoneSpecification(
          print: (_, __, ___, line) => printed.add(line),
        ),
      );

      expect(printed, hasLength(2));
      expect(printed, everyElement(harmless));
    });
  });
}
