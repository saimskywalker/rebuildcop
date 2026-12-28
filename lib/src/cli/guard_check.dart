import 'dart:io';

import '../domain/guard_scan.dart';
import '../domain/workflow_commands.dart';
import '../io/package_files.dart';
import '../report/guard_report.dart';

/// Runs [checkPackage] for the command-line check and returns its exit code:
/// 0 when the package is clean (or for `--help`), 1 when something was
/// found, 2 on a usage error or a file it cannot read.
///
/// [args] is empty (check the package the command runs in, found by walking
/// up from the working directory) or one package directory.
int runGuardCheck(List<String> args, {StringSink? out, StringSink? err}) {
  out ??= stdout;
  err ??= stderr;
  final help = args.length == 1 && (args[0] == '-h' || args[0] == '--help');
  if (help || args.length > 1 || args.any((arg) => arg.startsWith('-'))) {
    (help ? out : err)
      ..writeln('Usage: dart run $guardedPackage:check [package directory]')
      ..writeln()
      ..writeln('Fails if the package lists $guardedPackage under '
          'dependencies or imports it from lib/.');
    return help ? 0 : 2;
  }
  final root = args.isEmpty ? findPackageRoot('.') : args.single;
  if (root == null || !File('$root/pubspec.yaml').existsSync()) {
    err.writeln(
      args.isEmpty
          ? 'No pubspec.yaml in this directory or any directory above it.'
          : withoutWorkflowCommands('No pubspec.yaml in $root.'),
    );
    return 2;
  }
  final List<GuardFinding> findings;
  try {
    findings = checkPackage(root);
  } on GuardReadError catch (e) {
    err.writeln(e);
    return 2;
  }
  final shown = withoutWorkflowCommands(displayPackageRoot(root));
  if (findings.isEmpty) {
    out.writeln(
      '$shown: $guardedPackage is a dev dependency only and is not imported '
      'from lib/.',
    );
    return 0;
  }
  err.writeln(describeFindings(shown, findings));
  return 1;
}
