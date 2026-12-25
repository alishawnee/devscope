import 'package:devscope/src/mock/core/dev_mock_yaml.dart';
import 'package:yaml/yaml.dart';

/// [content], an endpoint file in YAML, with the responses of [replaced]
/// (by index) written anew and [added] put after the last one. Every other
/// line stays as it was: comments, blank lines, quotes and order.
///
/// Null when the file is not written in a way this can edit (flow style, a
/// dash alone on its line, …). The caller checks that the result reads as
/// it should, and writes the whole file again when it does not.
String? devMockMergeResponsesIntoYaml(
  String content, {
  required Map<int, Map<String, Object?>> replaced,
  required List<Map<String, Object?>> added,
}) {
  final YamlNode root;
  try {
    root = loadYamlNode(content);
  } on YamlException {
    return null;
  }
  if (root is! YamlMap || root.style != CollectionStyle.BLOCK) return null;
  final responses = root.nodes['responses'];
  if (responses is! YamlList ||
      responses.style != CollectionStyle.BLOCK ||
      responses.nodes.isEmpty) {
    return null;
  }

  // Each line with its own ending: a file edited on Windows and on a Mac
  // may hold both.
  final lines = [
    for (final match in RegExp(
      r'[^\r\n]*(?:\r\n|\n|\r)|[^\r\n]+$',
    ).allMatches(content))
      match.group(0)!,
  ];
  final newline = RegExp(r'\r\n|\n|\r').stringMatch(content) ?? '\n';
  if (!RegExp(r'[\r\n]$').hasMatch(lines.last)) lines.last += newline;
  final starts = [for (final item in responses.nodes) item.span.start.line];
  final dash = RegExp(r'^( *)- +\S').firstMatch(lines[starts.first]);
  if (dash == null) return null;
  final pad = dash.group(1)!;
  if (starts.any((line) => !lines[line].startsWith('$pad- '))) return null;

  // The list ends where the next top-level key starts, or with the file.
  var end = lines.length;
  for (final key in root.nodes.keys.cast<YamlNode>()) {
    final line = key.span.start.line;
    if (line > starts.last && line < end) end = line;
  }
  // Blank lines and unindented comments there belong to what follows.
  while (end > starts.last + 1 &&
      (lines[end - 1].trim().isEmpty || lines[end - 1].startsWith('#'))) {
    end--;
  }

  List<String> written(Map<String, Object?> response) => [
    for (final line in DevMockYaml.encode([response]).trimRight().split('\n'))
      '$pad$line$newline',
  ];

  lines.insertAll(end, [for (final response in added) ...written(response)]);
  final indexes = replaced.keys.toList()..sort((a, b) => b.compareTo(a));
  for (final index in indexes) {
    var stop = end;
    if (index + 1 < starts.length) {
      stop = starts[index + 1];
      // Comments above the next response are the next response's.
      while (stop > starts[index] + 1 && _isBlankOrComment(lines[stop - 1])) {
        stop--;
      }
    }
    lines.replaceRange(starts[index], stop, written(replaced[index]!));
  }
  return lines.join();
}

bool _isBlankOrComment(String line) {
  final trimmed = line.trimLeft();
  return trimmed.isEmpty || trimmed.startsWith('#');
}
