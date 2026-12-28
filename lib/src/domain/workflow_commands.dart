final _lineStart = RegExp('((?:^|[\\s\u0085])):(?=:)', multiLine: true);

/// [text] with nothing in it that a GitHub Actions runner would run.
///
/// The runner reads two kinds of workflow command from a job's output:
/// `::command::` at the start of a line and `##[command]` anywhere in one. A
/// pull request could put either into a file name or a baseline file. A zero-width space breaks
/// both up. A `::` after a space goes too, because a line that Flutter wraps
/// could start there.
String withoutWorkflowCommands(String text) => text
    .replaceAllMapped(_lineStart, (m) => '${m[1]}:\u200b')
    .replaceAll('##[', '##\u200b[');
