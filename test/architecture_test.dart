// The layer rules from AGENTS.md, checked on the import directives.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The layers under lib/src, in order: a folder may import from itself and
/// from folders listed before it, never from one listed after it.
const _layers = [
  'domain',
  'report',
  'counting',
  'scenarios',
  'io',
  'matchers',
  'cli',
];

/// The only folders whose code may import dart:io.
const _io = {'io', 'cli'};

final _directive = RegExp(
  r'''^(?:import|export)\s+'([^']+)'(?:\s+if\s*\([^)]*\)\s*'([^']+)')?''',
  multiLine: true,
);

/// Every Dart file under [dir], as a path relative to the package root.
List<String> _dartFiles(String dir) => [
      for (final file in Directory(dir).listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          file.path.replaceAll(r'\', '/'),
    ]..sort();

/// The URIs [file] imports or exports, conditional ones included.
List<String> _uris(String file) => [
      for (final m in _directive.allMatches(File(file).readAsStringSync()))
        for (final uri in [m.group(1), m.group(2)])
          if (uri != null) uri,
    ];

/// The file a relative or `package:rebuildcop/` [uri] in [from] points at,
/// or null for another package or a `dart:` library.
String? _target(String from, String uri) {
  if (uri.startsWith('package:rebuildcop/')) {
    return 'lib/${uri.substring('package:rebuildcop/'.length)}';
  }
  if (uri.contains(':')) return null;
  return Uri.parse(from).resolve(uri).path;
}

/// The layer of a file under lib/src, or null for anything else.
String? _layerOf(String file) {
  const prefix = 'lib/src/';
  if (!file.startsWith(prefix)) return null;
  final parts = file.substring(prefix.length).split('/');
  return parts.length > 1 ? parts.first : null;
}

void main() {
  final files = _dartFiles('lib');

  test('every folder under lib/src is a known layer', () {
    final unknown = {
      for (final file in files)
        if (file.startsWith('lib/src/'))
          _layerOf(file) ?? 'a file directly in lib/src: $file',
    }.difference(_layers.toSet());
    expect(unknown, isEmpty);
  });

  test('layers only import from the layers before them', () {
    final violations = [
      for (final file in files)
        if (_layerOf(file) case final from?)
          for (final uri in _uris(file))
            if (_layerOf(_target(file, uri) ?? '') case final to?)
              if (_layers.indexOf(to) > _layers.indexOf(from))
                '$file imports $uri',
    ];
    expect(violations, isEmpty);
  });

  test('only io/ and cli/ touch the file system', () {
    final violations = [
      for (final file in files)
        if (!_io.contains(_layerOf(file)))
          for (final uri in _uris(file))
            if (uri == 'dart:io') file,
    ];
    expect(violations, isEmpty);
  });

  test('bin/check.dart runs on the plain Dart VM: no Flutter behind it', () {
    final reached = <String>{};
    final flutter = <String>[];
    void visit(String file) {
      if (!reached.add(file)) return;
      for (final uri in _uris(file)) {
        if (uri.startsWith('package:flutter')) flutter.add('$file: $uri');
        final target = _target(file, uri);
        if (target != null) visit(target);
      }
    }

    visit('bin/check.dart');
    expect(reached, contains('lib/src/domain/guard_scan.dart'));
    expect(flutter, isEmpty);
  });

  test('nothing opens a network connection', () {
    final network = RegExp(
      r'\b(HttpClient|Socket|RawSocket|WebSocket|HttpServer|'
      r'RawDatagramSocket)\b|package:http/',
    );
    final hits = [
      for (final file in [...files, ..._dartFiles('bin')])
        if (network.hasMatch(File(file).readAsStringSync())) file,
    ];
    expect(hits, isEmpty);
  });
}
