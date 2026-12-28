import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rebuildcop/rebuildcop.dart';
import 'package:rebuildcop/src/domain/baseline_origin.dart';
import 'package:rebuildcop/src/io/baseline_file.dart';

import 'support/fixtures.dart';
import 'support/tile_a.dart' as a;
import 'support/tile_b.dart' as b;

void main() {
  late Directory dir;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('rebuild_baseline_');
    path = '${dir.path}/budgets.json';
  });
  tearDown(() {
    dir.deleteSync(recursive: true);
    RebuildWindow.updateBaselines = false;
  });

  Future<RebuildWindow> bumpOnce(WidgetTester tester) async {
    final screen = await showScreen(tester);
    final window = RebuildWindow.open();
    screen.bump();
    await tester.pump();
    window.close();
    return window;
  }

  Matcher baseline({String key = 'bump'}) => matchesRebuildBaseline(
        path,
        key: key,
        types: [CountLabel, Footer],
        named: ['Ornament'],
      );

  void writeJson(Object json) => File(path).writeAsStringSync(jsonEncode(json));

  testWidgets('update mode writes the measured counts, sorted', (tester) async {
    final window = await bumpOnce(tester);
    writeJson({
      'zzz other test': {'Footer': 0},
    });

    RebuildWindow.updateBaselines = true;
    expect(window, baseline());

    final flutter = runningFlutterVersion;
    expect(
      File(path).readAsStringSync(),
      '{\n'
      '  "\$meta": {\n'
      '    "schema": 1,\n'
      '${flutter == null ? '' : '    "flutter": "$flutter",\n'}'
      '    "dart": "${Platform.version.split(' ').first}"\n'
      '  },\n'
      '  "bump": {\n'
      '    "CountLabel": 2,\n'
      '    "Footer": 0,\n'
      '    "Ornament": 1\n'
      '  },\n'
      '  "zzz other test": {\n'
      '    "Footer": 0\n'
      '  }\n'
      '}\n',
    );
  });

  testWidgets('update mode creates the file and its directory', (tester) async {
    final window = await bumpOnce(tester);
    path = '${dir.path}/nested/deeper/budgets.json';

    RebuildWindow.updateBaselines = true;
    expect(window, baseline());

    expect(File(path).existsSync(), isTrue);
  });

  testWidgets('passes within the stored budgets', (tester) async {
    final window = await bumpOnce(tester);
    writeJson({
      'bump': {'CountLabel': 2, 'Footer': 0, 'Ornament': 3},
    });

    expect(window, baseline());
  });

  testWidgets('fails over a stored budget, with the busiest table',
      (tester) async {
    final window = await bumpOnce(tester);
    writeJson({
      'bump': {'CountLabel': 1, 'Footer': 0, 'Ornament': 1},
    });

    final message = mismatchOf(baseline(), window);
    expect(message,
        contains('- CountLabel rebuilt 2 times, budget 1 (over by 1)'));
    expect(message, contains('2  CountLabel  budget 1, over by 1'));
    expect(message, contains('1  Ornament    budget 1'));
  });

  testWidgets('fails when the file, the key or a type is missing',
      (tester) async {
    final window = await bumpOnce(tester);

    expect(mismatchOf(baseline(), window), contains('does not exist'));

    writeJson({'other': <String, int>{}});
    expect(mismatchOf(baseline(), window), contains('has no entry "bump"'));

    writeJson({
      'bump': {'CountLabel': 2, 'Ornament': 1},
    });
    expect(
      mismatchOf(baseline(), window),
      contains('Footer is tracked but has no budget'),
    );
  });

  testWidgets('fails when the file stores a type the test no longer tracks',
      (tester) async {
    final window = await bumpOnce(tester);
    writeJson({
      'bump': {'CountLabel': 2, 'Footer': 0, 'Ornament': 1, 'Gone': 4},
    });

    expect(
      mismatchOf(baseline(), window),
      contains('stores a budget for Gone, which this test no longer tracks'),
    );
  });

  group('the versions that recorded the file', () {
    const upgrade = 'If the app did not change, re-measure in a separate '
        'commit.';

    testWidgets('are named when a count goes over on another one',
        (tester) async {
      final window = await bumpOnce(tester);
      writeJson({
        r'$meta': {'schema': 1, 'flutter': '1.2.3', 'dart': '0.9.0'},
        'bump': {'CountLabel': 1, 'Footer': 0, 'Ornament': 1},
      });

      final running = runningFlutterVersion;
      expect(
        mismatchOf(baseline(), window),
        contains(
          running == null
              ? 'Baseline recorded on Dart 0.9.0, this run is '
                  '${Platform.version.split(' ').first}. $upgrade'
              : 'Baseline recorded on Flutter 1.2.3, this run is $running. '
                  '$upgrade',
        ),
      );
    });

    testWidgets('do not matter within the budgets', (tester) async {
      final window = await bumpOnce(tester);
      writeJson({
        r'$meta': {'schema': 1, 'flutter': '1.2.3'},
        'bump': {'CountLabel': 2, 'Footer': 0, 'Ornament': 1},
      });

      expect(window, baseline());
    });

    testWidgets('are not blamed for a problem in the test', (tester) async {
      final window = await bumpOnce(tester);
      writeJson({
        r'$meta': {'schema': 1, 'flutter': '1.2.3', 'dart': '0.9.0'},
        'bump': {'CountLabel': 2, 'Footer': 0, 'Ornament': 1, 'Gone': 4},
      });

      expect(mismatchOf(baseline(), window), isNot(contains('recorded on')));
    });

    testWidgets('are replaced when the file is recorded again', (tester) async {
      final window = await bumpOnce(tester);
      writeJson({
        r'$meta': {'schema': 1, 'flutter': '1.2.3', 'dart': '0.9.0'},
      });

      RebuildWindow.updateBaselines = true;
      expect(window, baseline());

      expect(File(path).readAsStringSync(), isNot(contains('1.2.3')));
      expect(File(path).readAsStringSync(), isNot(contains('0.9.0')));
    });

    test('compare Flutter first, and say nothing without two versions', () {
      const old = BaselineOrigin(flutter: '3.47.7', dart: '3.13.5');
      String? note(String? flutter, String? dart) =>
          old.noteFor(BaselineOrigin(flutter: flutter, dart: dart));

      expect(note('3.47.7', '3.14.4'), isNull);
      expect(
        note('3.50.4', '3.14.4'),
        'Baseline recorded on Flutter 3.47.7, this run is 3.50.4. $upgrade',
      );
      expect(
        note(null, '3.14.4'),
        'Baseline recorded on Dart 3.13.5, this run is 3.14.4. $upgrade',
      );
      expect(note(null, null), isNull);
      for (final json in [
        null,
        3,
        <String, Object?>{'flutter': 3}
      ]) {
        expect(BaselineOrigin.fromJson(json).noteFor(old), isNull);
      }
    });

    test(r'are stored under $meta, which no test can use as its key', () {
      expect(
        () => matchesRebuildBaseline('x.json', key: r'$meta', types: [Footer]),
        throwsArgumentError,
      );
    });
  });

  testWidgets('rejects a malformed file', (tester) async {
    final window = await bumpOnce(tester);

    File(path).writeAsStringSync('{not json');
    expect(() => baseline().matches(window, {}), throwsFormatException);

    writeJson({
      'bump': {'CountLabel': 'two'},
    });
    expect(() => baseline().matches(window, {}), throwsFormatException);

    writeJson({
      'bump': {'CountLabel': -1},
    });
    expect(() => baseline().matches(window, {}), throwsFormatException);
  });

  testWidgets('fails for a tracked type that never appeared', (tester) async {
    final window = await bumpOnce(tester);
    Matcher tracking({bool allowAbsent = false}) => matchesRebuildBaseline(
          path,
          key: 'bump',
          types: [CountLabel, ListRow],
          named: ['_Gone'],
          allowAbsent: allowAbsent,
        );
    writeJson({
      'bump': {'CountLabel': 2, 'ListRow': 0, '_Gone': 0},
    });

    final message = mismatchOf(tracking(), window);
    expect(
      message,
      contains('- no ListRow element existed during the rebuild window, so '
          'this budget could never fail.'),
    );
    expect(
      message,
      contains('- no widget type named _Gone existed during the rebuild '
          'window'),
    );
    expect(window, tracking(allowAbsent: true));
  });

  testWidgets('update mode does not write a budget that could never fail',
      (tester) async {
    final window = await bumpOnce(tester);

    RebuildWindow.updateBaselines = true;
    final message = mismatchOf(
      matchesRebuildBaseline(path, key: 'bump', types: [ListRow]),
      window,
    );

    expect(message, contains('no ListRow element existed'));
    expect(message, contains('nothing was written to $path'));
    expect(File(path).existsSync(), isFalse);
  });

  testWidgets('tells two same-named types apart', (tester) async {
    final window = await tickTiles(tester, withA: true, withB: true);
    writeJson({
      'tick': {'Tile': 1},
    });

    // By type, only that type is counted.
    expect(
      window,
      matchesRebuildBaseline(path, key: 'tick', types: [a.Tile]),
    );
    // By name, the two would be added up.
    expect(
      mismatchOf(
        matchesRebuildBaseline(path, key: 'tick', named: ['Tile']),
        window,
      ),
      contains('- 2 different types named Tile rebuilt during window "tick"'),
    );
  });

  testWidgets('says when a tracked type was replaced by a same-named one',
      (tester) async {
    final window = await tickTiles(tester, withB: true);
    writeJson({
      'tick': {'Tile': 1},
    });

    expect(
      mismatchOf(
        matchesRebuildBaseline(path, key: 'tick', types: [a.Tile]),
        window,
      ),
      contains('A different type with the same name, Tile, was present'),
    );
  });

  test('rejects two tracked entries with the same name', () {
    expect(
      () => matchesRebuildBaseline('x.json', key: 'k', types: [a.Tile, b.Tile]),
      throwsArgumentError,
    );
    expect(
      () => matchesRebuildBaseline(
        'x.json',
        key: 'k',
        types: [a.Tile],
        named: ['Tile'],
      ),
      throwsArgumentError,
    );
    // The same type twice is just one entry.
    expect(
      () => matchesRebuildBaseline('x.json', key: 'k', types: [a.Tile, a.Tile]),
      returnsNormally,
    );
  });

  test('needs at least one tracked type', () {
    expect(
        () => matchesRebuildBaseline('x.json', key: 'k'), throwsArgumentError);
  });

  test('a relative path resolves next to the test file, like a golden', () {
    final resolved = locateBaselineFile('rebuild_budgets/home.json');
    final testDir = (goldenFileComparator as LocalFileComparator).basedir;
    expect(resolved, testDir.resolve('rebuild_budgets/home.json').toFilePath());
    expect(resolved, endsWith('test/rebuild_budgets/home.json'));
  });

  test('an absolute path is used as is', () {
    expect(locateBaselineFile(path), path);
  });

  test('update mode is off unless UPDATE_REBUILD_BUDGETS is defined', () {
    expect(
      RebuildWindow.updateBaselines,
      const bool.fromEnvironment('UPDATE_REBUILD_BUDGETS'),
    );
  });
}
