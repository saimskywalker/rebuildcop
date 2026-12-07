import 'dart:convert';
import 'dart:io';

import '../domain/guard_scan.dart';

export 'display_path.dart' show displayPackageRoot, displayPath;

/// The nearest directory at or above [start] that has a `pubspec.yaml`,
/// or `null` if there is none.
String? findPackageRoot(String start) {
  if (!Directory(start).existsSync()) return null;
  var dir = Directory(Directory(start).resolveSymbolicLinksSync());
  while (true) {
    if (File('${dir.path}/pubspec.yaml').existsSync()) return dir.path;
    final parent = dir.parent;
    if (parent.path == dir.path) return null;
    dir = parent;
  }
}

/// Checks the package at [root]: its `pubspec.yaml`, and every `.dart` file
/// under its `lib/`.
///
/// Only `lib/` is compiled into the app, so `test/`, `integration_test/`,
/// `tool/` and the rest are not read. Files and directories that `lib/`
/// reaches through a symbolic link are read too, because the compiler
/// follows them. Throws a [StateError] when [root] has no `pubspec.yaml`,
/// and a [GuardReadError] when a file cannot be read.
List<GuardFinding> checkPackage(String root) {
  final pubspec = File('$root/pubspec.yaml');
  if (!pubspec.existsSync()) {
    throw StateError('No pubspec.yaml in $root, so it is not a package root.');
  }
  final findings = [...checkPubspec(_read(pubspec, 'pubspec.yaml'))];
  final lib = Directory('$root/lib');
  if (lib.existsSync()) {
    final List<File> files;
    try {
      files = lib
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
    } on FileSystemException catch (e) {
      throw GuardReadError(
        e.path == null ? 'lib' : _relative(root, e.path!),
        e.osError?.message ?? e.message,
      );
    }
    // A linked directory can reach the same file twice; read it once, under
    // its shortest path.
    final byIdentity = <String, String>{};
    for (final file in files) {
      final relative = _relative(root, file.path);
      final identity = _identity(file, relative);
      final known = byIdentity[identity];
      if (known == null || relative.length < known.length) {
        byIdentity[identity] = relative;
      }
    }
    for (final relative in byIdentity.values.toList()..sort()) {
      final file = File('$root/$relative');
      findings.addAll(checkLibSource(_read(file, relative), relative));
    }
  }
  return findings;
}

/// [path] relative to [root], with `/` separators.
String _relative(String root, String path) => path
    .substring(path.startsWith(root) ? root.length : 0)
    .replaceAll(r'\', '/')
    .replaceFirst(RegExp('^/+'), '');

/// The real path of [file], so a file reached twice is read once.
String _identity(File file, String name) {
  try {
    return file.resolveSymbolicLinksSync();
  } on FileSystemException catch (e) {
    throw GuardReadError(name, e.osError?.message ?? e.message);
  }
}

/// The text of [file], shown as [name] in errors.
///
/// Bytes that are not UTF-8 are replaced rather than rejected: a directive
/// is plain ASCII, so a stray Latin-1 comment must not stop the check.
String _read(File file, String name) {
  try {
    return utf8.decode(file.readAsBytesSync(), allowMalformed: true);
  } on FileSystemException catch (e) {
    throw GuardReadError(name, e.osError?.message ?? e.message);
  }
}
