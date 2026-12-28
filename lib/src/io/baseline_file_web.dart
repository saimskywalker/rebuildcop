Never _unsupported() => throw UnsupportedError(
      'matchesRebuildBaseline needs a file system, which flutter test '
      '--platform chrome does not have.',
    );

/// Where [path] points: unsupported without a file system.
String locateBaselineFile(String path) => _unsupported();

/// The contents of [path]: unsupported without a file system.
String? readBaselineFile(String path) => _unsupported();

/// Writes [path]: unsupported without a file system.
void writeBaselineFile(String path, String contents) => _unsupported();

/// [path] unchanged: without a file system there is no working directory.
String showBaselineFile(String path) => path;

/// The Dart version: not known without `dart:io`.
String? runningDartVersion() => null;
