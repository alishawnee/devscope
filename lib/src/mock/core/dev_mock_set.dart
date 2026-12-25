import 'dart:convert';

import 'package:devscope/src/mock/core/dev_mock_endpoint.dart';
import 'package:devscope/src/mock/core/dev_mock_issue.dart';
import 'package:devscope/src/mock/core/dev_mock_manifest.dart';
import 'package:devscope/src/mock/core/dev_mock_parser.dart';
import 'package:devscope/src/mock/core/dev_mock_privacy_check.dart';
import 'package:devscope/src/mock/core/dev_mock_scenario.dart';

/// A whole set of mocks: dev_mocks.yaml, its endpoints, scenarios and body
/// files, with every issue found reading them.
///
/// ```dart
/// final set = DevMockSet.load({
///   'mocks/dev_mocks.yaml': 'version: 1',
///   'mocks/endpoints/health.yaml': healthYaml,
/// });
/// for (final issue in set.issues) print(issue);
/// final engine = DevMockEngine(set);
/// ```
///
/// A file with an error is left out (the rest still works); privacy
/// findings are reported but leave the file in.
final class DevMockSet {
  /// A set of these parts; [load] builds one from files.
  DevMockSet({
    DevMockManifest? manifest,
    List<DevMockEndpoint> endpoints = const [],
    List<DevMockScenario> scenarios = const [],
    Map<String, String> files = const {},
    List<DevMockIssue> issues = const [],
    this.root = '',
  }) : manifest = manifest ?? DevMockManifest(),
       endpoints = List.unmodifiable(endpoints),
       scenarios = List.unmodifiable(scenarios),
       files = Map.unmodifiable(files),
       issues = List.unmodifiable(issues);

  /// The name of the settings file at the root of a mocks folder.
  static const String manifestFile = 'dev_mocks.yaml';

  /// The other accepted names of the settings file.
  static const List<String> manifestFileNames = [
    manifestFile,
    'dev_mocks.yml',
    'dev_mocks.json',
  ];

  /// File extensions read as endpoints and scenarios.
  static const List<String> dataExtensions = ['.yaml', '.yml', '.json'];

  /// The folders of a mocks folder: endpoints, scenarios, and the body
  /// files `bodyFile` reads. Any other file is not part of the mocks.
  static const List<String> folders = ['endpoints/', 'scenarios/', 'bodies/'];

  /// The key of the entry `mock export dart` writes first in the generated
  /// map: not a file; [load] ignores it.
  static const String sentinelKey = '__dev_mocks_sentinel__';

  /// The value of [sentinelKey]: a fixed text a release check
  /// (`tool/check_release_excludes_debug_kit.sh`) looks for, as finding it
  /// in a release build means the generated mocks shipped.
  static const String sentinelValue = 'devscope mock data';

  /// Whether [path] (relative to the root) is part of the mocks: the
  /// settings file, or a file under one of [folders] other than Markdown
  /// (a README).
  static bool isMockFile(String path) =>
      manifestFileNames.contains(path) ||
      (folders.any(path.startsWith) && !path.toLowerCase().endsWith('.md'));

  /// Reads a set from [files]: path to content.
  ///
  /// Paths may carry a prefix (`mocks/dev_mocks.yaml`, as in assets): the
  /// folder holding dev_mocks.yaml is the root, and files outside it are
  /// ignored. Under the root: `endpoints/**` are endpoints, `scenarios/**`
  /// scenarios, and `bodies/**` the files `bodyFile` reads. Any other file
  /// is left out of the set: Markdown (a README) silently, others with an
  /// info issue. Dot folders such as `.generated/` and the [sentinelKey]
  /// entry are skipped.
  ///
  /// Files are read in path order, so the result does not depend on the
  /// map's order. Real-looking personal data is reported as the manifest's
  /// `redaction:` says, through [privacyCheck] (pass null to skip it).
  static DevMockSet load(
    Map<String, String> files, {
    DevMockPrivacyCheck? privacyCheck = const DevMockPrivacyCheck(),
  }) => _DevMockSetLoader(files, privacyCheck).load();

  /// The root's folder in the paths given to [load] (`mocks/`), or empty.
  final String root;

  /// dev_mocks.yaml.
  final DevMockManifest manifest;

  /// Endpoints without errors, in file path order.
  final List<DevMockEndpoint> endpoints;

  /// Scenarios without errors, in file path order.
  final List<DevMockScenario> scenarios;

  /// Every file under the root, by path relative to it.
  final Map<String, String> files;

  /// Everything found while reading, errors first by file.
  final List<DevMockIssue> issues;

  /// Whether any issue is an error.
  bool get hasErrors => issues.any((issue) => issue.isError);

  /// The errors of [issues].
  Iterable<DevMockIssue> get errors => issues.where((issue) => issue.isError);

  /// Throws a [DevMockException] when any issue is an error.
  void throwIfInvalid() {
    if (hasErrors) throw DevMockException(errors.toList());
  }

  /// The endpoint with id [key], or that answers [key] written as
  /// `METHOD /path` (`GET /v1/products/{id}`).
  DevMockEndpoint? endpoint(String key) {
    for (final endpoint in endpoints) {
      if (endpoint.id == key) return endpoint;
    }
    for (final endpoint in endpoints) {
      if (endpoint.keys.contains(key)) return endpoint;
    }
    return null;
  }

  /// The scenario with id (or name) [id].
  DevMockScenario? scenario(String id) =>
      scenarios.where((scenario) => scenario.id == id).firstOrNull ??
      scenarios.where((scenario) => scenario.name == id).firstOrNull;

  /// The set written back as files, relative to the root: dev_mocks.yaml,
  /// each endpoint and scenario as YAML (at its own file, or
  /// `endpoints/<id>.yaml` and `scenarios/<id>.yaml`), and the other
  /// [files] as they are. Reading the result gives the same set.
  Map<String, String> toFiles() {
    final output = <String, String>{};
    for (final entry in files.entries) {
      if (!_isDataFile(entry.key)) output[entry.key] = entry.value;
    }
    output[manifestFile] = manifest.toYaml();
    for (final endpoint in endpoints) {
      output[_yamlPath(endpoint.file, 'endpoints/${endpoint.id}')] = endpoint
          .toYaml();
    }
    for (final scenario in scenarios) {
      output[_yamlPath(scenario.file, 'scenarios/${scenario.id}')] = scenario
          .toYaml();
    }
    return output;
  }

  /// The whole set as JSON: manifest, endpoints, scenarios.
  Map<String, Object?> toJson() => {
    'manifest': manifest.toJson(),
    'endpoints': [for (final endpoint in endpoints) endpoint.toJson()],
    'scenarios': {
      for (final scenario in scenarios) scenario.id: scenario.toJson(),
    },
  };

  static String _yamlPath(String file, String fallback) {
    final path = file.isEmpty ? fallback : file;
    final dot = path.lastIndexOf('.');
    final slash = path.lastIndexOf('/');
    final stem = dot > slash ? path.substring(0, dot) : path;
    return '$stem.yaml';
  }

  static bool _isDataFile(String path) =>
      manifestFileNames.contains(path) ||
      ((path.startsWith('endpoints/') || path.startsWith('scenarios/')) &&
          dataExtensions.any(path.endsWith));
}

final class _DevMockSetLoader {
  _DevMockSetLoader(this.input, this.privacyCheck);

  final Map<String, String> input;
  final DevMockPrivacyCheck? privacyCheck;
  final List<DevMockIssue> issues = [];
  final List<({String file, String keyPath, int? line, String text})>
  writtenNumbers = [];

  DevMockSet load() {
    final normalized = <String, String>{
      for (final entry in input.entries) _normalize(entry.key): entry.value,
    };
    normalized.remove(DevMockSet.sentinelKey);
    final root = _findRoot(normalized.keys);
    final files = <String, String>{};
    for (final path in normalized.keys.toList()..sort()) {
      if (!path.startsWith(root)) continue;
      final relative = path.substring(root.length);
      if (relative.split('/').any((part) => part.startsWith('.'))) continue;
      if (!DevMockSet.isMockFile(relative)) {
        _reportOtherFile(relative);
        continue;
      }
      files[relative] = normalized[path]!;
    }

    final manifest = _manifest(files);
    final fakeKeys = manifest.fake.keys.toSet();

    final endpoints = <DevMockEndpoint>[];
    final scenarios = <DevMockScenario>[];
    for (final entry in files.entries) {
      final path = entry.key;
      if (DevMockSet.manifestFileNames.contains(path)) continue;
      final isData = DevMockSet.dataExtensions.any(path.endsWith);
      if (path.startsWith('endpoints/') && isData) {
        final result = DevMockParser.endpoint(
          entry.value,
          file: path,
          fakeKeys: fakeKeys,
        );
        issues.addAll(result.issues);
        _keepWrittenNumbers(path, result);
        final endpoint = result.value;
        if (endpoint != null &&
            _checkEndpoint(endpoint, endpoints, files, fakeKeys)) {
          endpoints.add(endpoint);
        }
      } else if (path.startsWith('scenarios/') && isData) {
        final result = DevMockParser.scenario(entry.value, file: path);
        issues.addAll(result.issues);
        _keepWrittenNumbers(path, result);
        final scenario = result.value;
        if (scenario != null) scenarios.add(scenario);
      }
    }

    final checkedScenarios = [
      for (final scenario in scenarios)
        if (_checkScenario(scenario, scenarios, endpoints)) scenario,
    ];

    var set = DevMockSet(
      manifest: manifest,
      endpoints: endpoints,
      scenarios: checkedScenarios,
      files: files,
      root: root,
    );
    final privacy = _privacyIssues(set);
    final all = [...issues, ...privacy];
    // Stable: by file, then line, keeping the reading order otherwise.
    final indexed = all.indexed.toList()
      ..sort((a, b) {
        final byFile = a.$2.file.compareTo(b.$2.file);
        if (byFile != 0) return byFile;
        final byLine = (a.$2.line ?? 0).compareTo(b.$2.line ?? 0);
        return byLine != 0 ? byLine : a.$1.compareTo(b.$1);
      });
    set = DevMockSet(
      manifest: manifest,
      endpoints: endpoints,
      scenarios: checkedScenarios,
      files: files,
      issues: [for (final (_, issue) in indexed) issue],
      root: root,
    );
    return set;
  }

  /// A file that is not part of the mocks: left out, with an info issue
  /// (none for Markdown, such as a README).
  List<DevMockIssue> _privacyIssues(DevMockSet set) {
    final check = privacyCheck;
    final manifest = set.manifest;
    if (check == null || manifest.redaction == DevMockRedactionMode.off) {
      return const [];
    }
    // Scanned once: it reads every text of the mocks, while the app waits.
    final findings = check.findings(set);
    final found = [
      for (final finding in findings)
        DevMockPrivacyCheck.issueOf(finding, manifest.redaction),
    ];
    final reported = {for (final issue in found) (issue.file, issue.keyPath)};
    final allowed = {...manifest.fake.values, ...manifest.allow};
    // What follows a `#` in a value reported already: not a comment.
    final reportedTails = {
      for (final finding in findings)
        for (final line in finding.value.split('\n'))
          if (_comment.firstMatch(line)?.group(1)?.trim() case final tail?
              when tail.isNotEmpty)
            (finding.file, tail),
    };
    bool isReported(String file, String comment) => reportedTails.any(
      (tail) => tail.$1 == file && comment.trimLeft().startsWith(tail.$2),
    );
    return [
      ...found,
      // `phone: 07701234567` is read as 7701234567, which looks like
      // nothing: what is written is checked.
      for (final (:file, :keyPath, :line, :text) in writtenNumbers)
        if (!reported.contains((file, keyPath)))
          for (final finding in check.scanText(
            text,
            file: file,
            keyPath: keyPath,
            allowed: allowed,
          ))
            DevMockPrivacyCheck.issueOf(
              finding,
              manifest.redaction,
              line: line,
            ),
      // Comments are committed and exported with the mocks.
      for (final MapEntry(key: file, value: content) in set.files.entries)
        if (file.endsWith('.yaml') || file.endsWith('.yml'))
          for (final (index, line) in content.split('\n').indexed)
            if (_comment.firstMatch(line)?.group(1) case final comment?
                when !isReported(file, comment))
              for (final finding in check.scanText(
                comment,
                file: file,
                keyPath: '#',
                allowed: allowed,
              ))
                DevMockPrivacyCheck.issueOf(
                  finding,
                  manifest.redaction,
                  line: index + 1,
                ),
    ];
  }

  static final RegExp _comment = RegExp(r'(?:^|\s)#([^\r]*)\r?$');

  void _keepWrittenNumbers(String file, DevMockParseResult<Object> result) {
    for (final (:keyPath, :line, :text) in result.writtenNumbers) {
      writtenNumbers.add((
        file: file,
        keyPath: keyPath,
        line: line,
        text: text,
      ));
    }
  }

  void _reportOtherFile(String path) {
    if (path.toLowerCase().endsWith('.md')) return;
    final isData = DevMockSet.dataExtensions.any(path.endsWith);
    issues.add(
      DevMockIssue.info(
        path,
        '',
        isData
            ? 'is not read: endpoint files go under endpoints/ and scenarios '
                  'under scenarios/.'
            : 'is not part of the mocks and is left out: body files go '
                  'under bodies/.',
      ),
    );
  }

  static String _normalize(String path) {
    var result = path.replaceAll(r'\', '/');
    while (result.startsWith('./')) {
      result = result.substring(2);
    }
    while (result.startsWith('/')) {
      result = result.substring(1);
    }
    return result;
  }

  /// The folder of the shallowest dev_mocks.yaml, with a trailing `/`; empty
  /// when it is at the top or missing.
  static String _findRoot(Iterable<String> paths) {
    String? best;
    for (final path in paths) {
      final name = path.split('/').last;
      if (!DevMockSet.manifestFileNames.contains(name)) continue;
      final folder = path.substring(0, path.length - name.length);
      if (best == null || folder.length < best.length) best = folder;
    }
    return best ?? '';
  }

  DevMockManifest _manifest(Map<String, String> files) {
    final names = DevMockSet.manifestFileNames.where(files.containsKey);
    if (names.isEmpty) {
      issues.add(
        const DevMockIssue.error(
          DevMockSet.manifestFile,
          '',
          'is missing. Create dev_mocks.yaml at the root of the mocks folder '
              'with `version: 1` (`dart run devscope:mock init` writes one).',
        ),
      );
      return DevMockManifest();
    }
    if (names.length > 1) {
      issues.add(
        DevMockIssue.error(
          names.last,
          '',
          'there are several settings files (${names.join(', ')}). '
              'Keep one.',
        ),
      );
    }
    final result = DevMockParser.manifest(
      files[names.first]!,
      file: names.first,
    );
    issues.addAll(result.issues);
    return result.value ?? DevMockManifest();
  }

  bool _checkEndpoint(
    DevMockEndpoint endpoint,
    List<DevMockEndpoint> accepted,
    Map<String, String> files,
    Set<String> fakeKeys,
  ) {
    final errorsBefore = issues.where((issue) => issue.isError).length;
    final file = endpoint.file;
    for (final other in accepted) {
      if (other.id == endpoint.id) {
        issues.add(
          DevMockIssue.error(
            file,
            'id',
            'the id "${endpoint.id}" is already used by ${other.file}. '
                'Ids must be unique: set a different `id:`.',
          ),
        );
      } else if (other.request.shape != null &&
          other.request.shape == endpoint.request.shape &&
          other.request.sharesMethod(endpoint.request)) {
        issues.add(
          DevMockIssue.warning(
            file,
            'request',
            'answers the same method and path as ${other.file}, which is '
                'read first: this one only answers when none of its responses '
                'match. Merge them, or make their methods differ.',
          ),
        );
      }
    }
    for (final (index, response) in endpoint.responses.indexed) {
      final bodyFile = response.bodyFile;
      if (bodyFile == null) continue;
      final keyPath = 'responses[$index].bodyFile';
      final content = files[bodyFile];
      if (content == null) {
        issues.add(
          DevMockIssue.error(
            file,
            keyPath,
            bodyFile.startsWith('bodies/')
                ? '"$bodyFile" does not exist. Create it under the mocks '
                      'folder (paths are relative to dev_mocks.yaml), or fix the '
                      'path.'
                : '"$bodyFile" is not under bodies/. Body files go under '
                      'bodies/ (bodies/$bodyFile), relative to dev_mocks.yaml.',
          ),
        );
        continue;
      }
      if (!response.isTemplated) continue;
      _collectTemplates(bodyFile, content, (text, path) {
        DevMockParser.checkTemplateText(
          text,
          file: bodyFile,
          keyPath: path,
          issues: issues,
          fakeKeys: fakeKeys,
        );
      });
    }
    return issues.where((issue) => issue.isError).length == errorsBefore;
  }

  /// Calls [check] for each template text of a body file: each string of
  /// a JSON file, or the whole text otherwise.
  static void _collectTemplates(
    String file,
    String content,
    void Function(String text, String keyPath) check,
  ) {
    if (file.endsWith('.json')) {
      try {
        void walk(Object? value, String path) {
          switch (value) {
            case final String text:
              check(text, path);
            case final Map<Object?, Object?> map:
              for (final entry in map.entries) {
                final key = '${entry.key}';
                walk(entry.value, path.isEmpty ? key : '$path.$key');
              }
            case final List<Object?> list:
              for (final (index, item) in list.indexed) {
                walk(item, '$path[$index]');
              }
          }
        }

        walk(jsonDecode(content), '');
        return;
      } on FormatException {
        // Not JSON after all: checked as text.
      }
    }
    check(content, '');
  }

  bool _checkScenario(
    DevMockScenario scenario,
    List<DevMockScenario> all,
    List<DevMockEndpoint> endpoints,
  ) {
    var ok = true;
    final first = all.firstWhere((other) => other.id == scenario.id);
    if (!identical(first, scenario)) {
      issues.add(
        DevMockIssue.error(
          scenario.file,
          '',
          'the scenario id "${scenario.id}" is also ${first.file}. Rename '
              'one file.',
        ),
      );
      ok = false;
    }
    final probe = DevMockSet(endpoints: endpoints);
    for (final entry in scenario.force.entries) {
      final endpoint = probe.endpoint(entry.key);
      if (endpoint == null) {
        final suggestion = DevMockParser.suggest(entry.key, [
          for (final endpoint in endpoints) endpoint.id,
        ]);
        issues.add(
          DevMockIssue.error(
            scenario.file,
            'force.${entry.key}',
            'no endpoint has the id or route "${entry.key}". '
                '${suggestion == null ? 'Use an endpoint id or "METHOD /path".' : 'Did you mean "$suggestion"?'}',
          ),
        );
        ok = false;
      } else if (endpoint.response(entry.value) == null) {
        issues.add(
          DevMockIssue.error(
            scenario.file,
            'force.${entry.key}',
            '${endpoint.id} has no response named "${entry.value}". Use one '
                'of: ${endpoint.responses.map((r) => r.name).join(', ')}.',
          ),
        );
        ok = false;
      }
    }
    return ok;
  }
}
