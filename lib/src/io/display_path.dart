import 'dart:io';

/// [path] the way messages show it: relative to the working directory when
/// one of the two contains the other (`.`, `test/a.json`, `..`), otherwise
/// unchanged.
///
/// Failure messages and command output end up in CI logs and bug reports,
/// so they should not carry the home directory or the user name.
String displayPath(String path) {
  final relative = _relativeSegments(path);
  return relative == null ? path : _join(relative);
}

/// The package directory [root] the way messages show it: like
/// [displayPath], but by its folder name when it is the working directory
/// or above it, which reads better than `.` or `..` in a sentence.
String displayPackageRoot(String root) {
  final relative = _relativeSegments(root);
  if (relative == null) {
    return root;
  }
  if (relative.every((segment) => segment == '..')) {
    final target = _segments(root);
    if (target != null && target.isNotEmpty) {
      return target.last;
    }
  }
  return _join(relative);
}

String _join(List<String> segments) =>
    segments.isEmpty ? '.' : segments.join('/');

/// The segments that lead from the working directory to [path], or null
/// when neither contains the other or a path cannot be resolved.
List<String>? _relativeSegments(String path) {
  final here = _segments(Directory.current.path);
  final target = _segments(File(path).absolute.path);
  if (here == null || target == null) {
    return null;
  }
  var common = 0;
  while (common < here.length &&
      common < target.length &&
      here[common] == target[common]) {
    common++;
  }
  if (common < here.length && common < target.length) {
    return null;
  }
  return [
    for (var i = common; i < here.length; i++) '..',
    ...target.skip(common),
  ];
}

/// The segments of [path] with symbolic links and `..` resolved, also when
/// only part of it exists yet (a baseline file before it is written), or
/// null when not even the file system root can be resolved.
List<String>? _segments(String path) {
  final missing = <String>[];
  var current = path;
  while (true) {
    try {
      final resolved = Directory(current).resolveSymbolicLinksSync();
      return [..._split(resolved), ...missing];
    } on FileSystemException {
      final parent = File(current).parent.path;
      if (parent == current) {
        return null;
      }
      missing.insert(0, current.substring(parent.length));
      missing.removeWhere((segment) => _split(segment).isEmpty);
      if (missing.isNotEmpty) {
        missing[0] = _split(missing[0]).single;
      }
      current = parent;
    }
  }
}

List<String> _split(String path) =>
    path.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).toList();
