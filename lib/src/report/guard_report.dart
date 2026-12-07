import '../domain/guard_scan.dart';

/// The failure message for [findings] in the package at [root], one
/// `file:line` per finding.
String describeFindings(String root, List<GuardFinding> findings) => [
      '$guardedPackage must stay out of the app in $root: it depends on '
          'flutter_test, and every dependency and every import from lib/ is '
          'compiled into release builds.',
      for (final finding in findings) '  $finding',
    ].join('\n');
