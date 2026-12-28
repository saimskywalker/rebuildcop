/// The key in a baseline file that says what recorded it.
///
/// Every other key names a test's budgets, so no baseline may use it.
const String baselineMetaKey = r'$meta';

/// The Flutter version of this run, or null when `flutter test` does not
/// tell (it has done so since the version that added `FlutterVersion`).
const String? runningFlutterVersion = bool.hasEnvironment('FLUTTER_VERSION')
    ? String.fromEnvironment('FLUTTER_VERSION')
    : null;

/// The SDK versions a baseline file was recorded with.
class BaselineOrigin {
  /// Creates an origin; a version is null when it is not known.
  const BaselineOrigin({required this.flutter, required this.dart});

  /// Reads the [baselineMetaKey] entry of a baseline file.
  ///
  /// Files from before 0.4.0 have none, and nothing in it can fail a test,
  /// so anything that is not a version is read as unknown.
  factory BaselineOrigin.fromJson(Object? json) {
    String? version(String name) {
      final value = json is Map<String, Object?> ? json[name] : null;
      return value is String ? value : null;
    }

    return BaselineOrigin(flutter: version('flutter'), dart: version('dart'));
  }

  /// The Flutter version.
  final String? flutter;

  /// The Dart version.
  final String? dart;

  /// The entry to store; `schema` is the version of the file format.
  Map<String, Object> toJson() => {
        'schema': 1,
        if (flutter != null) 'flutter': flutter!,
        if (dart != null) 'dart': dart!,
      };

  /// What to tell the reader of a failure when [running] is another SDK
  /// than this one, or null when it is the same or cannot be compared.
  String? noteFor(BaselineOrigin running) {
    final (name, recorded, current) = flutter != null && running.flutter != null
        ? ('Flutter', flutter, running.flutter)
        : ('Dart', dart, running.dart);
    if (recorded == null || current == null || recorded == current) {
      return null;
    }
    return 'Baseline recorded on $name $recorded, this run is $current. If '
        'the app did not change, re-measure in a separate commit.';
  }
}
