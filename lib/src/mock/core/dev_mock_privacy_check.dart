import 'dart:convert';

import 'package:devscope/src/mock/core/dev_mock_issue.dart';
import 'package:devscope/src/mock/core/dev_mock_manifest.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/mock/core/dev_mock_set.dart';
import 'package:devscope/src/redaction/debug_credential_headers.dart';
import 'package:devscope/src/redaction/debug_email_name.dart';
import 'package:devscope/src/redaction/debug_escaped_text.dart';
import 'package:devscope/src/redaction/debug_linear_scan.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/shared/debug_uri_text.dart';
import 'package:meta/meta.dart' show internal;

/// What kind of real-looking data a [DevMockPrivacyFinding] is.
enum DevMockPrivacyKind {
  /// A phone number.
  phone,

  /// An email address outside the reserved test domains.
  email,

  /// A card number (Luhn-valid) or an IBAN (valid check digits).
  cardOrIban,

  /// A bearer token or JWT.
  token,

  /// A personal field (`phone`, `iban`, `nationalId`…) holding a long
  /// number.
  personalField,

  /// A secret field (`token`, `apiKey`…) holding a long random-looking
  /// value.
  secretValue,
}

/// One real-looking value found in mocks.
final class DevMockPrivacyFinding {
  /// A finding of [kind] in [file] at [keyPath].
  const DevMockPrivacyFinding({
    required this.kind,
    required this.file,
    required this.keyPath,
    required this.value,
    required this.masked,
  });

  /// What it looks like.
  final DevMockPrivacyKind kind;

  /// The file, relative to the mocks root.
  final String file;

  /// Where in the file.
  final String keyPath;

  /// The value found, unmasked: what an importer replaces. Never print it.
  final String value;

  /// [value] masked, safe to show.
  final String masked;

  @override
  String toString() => '${kind.name} at $file $keyPath: $masked';
}

/// Finds real-looking personal data in mocks, with the rules of
/// [SensitiveDataRedactor]: phone numbers, card numbers, IBANs, emails,
/// tokens, and personal or secret fields holding real-looking values.
///
/// Mocks must hold fake data only. Values of `fake:` and `allow:` in
/// dev_mocks.yaml are never reported, nor emails at the reserved test
/// domains (`example.com`, `.test`, `.invalid`…), nor `{{…}}` templates.
final class DevMockPrivacyCheck {
  /// A check with [redactor]'s rules, also reporting matches of
  /// [extraPhonePatterns] (local formats such as
  /// [SensitiveDataRedactor.iraqiMobilePattern]).
  const DevMockPrivacyCheck({
    this.redactor = SensitiveDataRedactor.standard,
    this.extraPhonePatterns = const [],
  });

  /// The rules: what counts as sensitive.
  final SensitiveDataRedactor redactor;

  /// Phone formats reported besides the redactor's.
  final List<RegExp> extraPhonePatterns;

  static final RegExp _reservedEmail = RegExp(
    '$debugEmailName'
    r'(?:@|%40)(?:[A-Za-z0-9\-]+\.)*'
    r'(?:example\.(?:com|org|net)|example|test|invalid|localhost)\b',
    caseSensitive: false,
  );

  static final RegExp _shortBearer = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]{0,19}=*(?![A-Za-z0-9\-._~+/])',
    caseSensitive: false,
  );

  static final RegExp _email = RegExp(
    r'[A-Za-z0-9._%+\-](?:@|%40)[A-Za-z0-9\-.]',
  );

  static final RegExp _token = RegExp(
    r'(?:Bearer\s+\S|APA91b[\w\-]{20})',
    caseSensitive: false,
  );

  static bool _holdsToken(String text) =>
      _token.hasMatch(text) || debugHoldsJwtHead(text);

  static final RegExp _fakeWords = RegExp(
    r'fake|test|example|dummy|mock|sample|xxxx|0000000|1234567',
    caseSensitive: false,
  );

  /// `1990-05-01`, with or without a time, and `01/05/1990`.
  static final RegExp _date = RegExp(
    r'^(?:\d{4}[-/.](?:0?[1-9]|1[0-2])[-/.](?:0?[1-9]|[12]\d|3[01])(?:[T ].*)?'
    r'|(?:0?[1-9]|[12]\d|3[01])[-/.](?:0?[1-9]|[12]\d|3[01])[-/.]\d{4})$',
  );

  static final RegExp _decimal = RegExp(
    r'^\s*-?\d+\.\d+(?:[eE][+\-]?\d+)?\s*$',
  );

  static final RegExp _randomLooking = RegExp(r'^[A-Za-z0-9_\-+/=.]{24,}$');

  /// Issues for every finding in [set], as errors (`redaction: strict`) or
  /// warnings (`warn`); none for `off`.
  List<DevMockIssue> check(DevMockSet set) {
    final mode = set.manifest.redaction;
    if (mode == DevMockRedactionMode.off) return const [];
    return [for (final finding in findings(set)) issueOf(finding, mode)];
  }

  /// [finding] as an issue: an error with [DevMockRedactionMode.strict],
  /// else a warning.
  @internal
  static DevMockIssue issueOf(
    DevMockPrivacyFinding finding,
    DevMockRedactionMode mode, {
    int? line,
  }) => DevMockIssue(
    severity: mode == DevMockRedactionMode.strict
        ? DevMockIssueSeverity.error
        : DevMockIssueSeverity.warning,
    file: finding.file,
    keyPath: finding.keyPath,
    message: _message(finding),
    line: line,
  );

  static String _message(DevMockPrivacyFinding finding) {
    final what = switch (finding.kind) {
      DevMockPrivacyKind.phone => 'a real phone number',
      DevMockPrivacyKind.email => 'a real email address',
      DevMockPrivacyKind.cardOrIban => 'a real card number or IBAN',
      DevMockPrivacyKind.token => 'a real token',
      DevMockPrivacyKind.personalField => 'real personal data',
      DevMockPrivacyKind.secretValue => 'a real secret',
    };
    return 'looks like $what (${finding.masked}). Mocks must hold fake data '
        'only: replace it with a made-up value or {{fake.<key>}}, use an '
        'example.com email, or, for a published test value, add it to '
        '`allow:` in dev_mocks.yaml.';
  }

  /// Every real-looking value in [set]: request paths, response bodies and
  /// headers, body files, the values `when` compares with, and state.
  List<DevMockPrivacyFinding> findings(DevMockSet set) {
    final allowed = {...set.manifest.fake.values, ...set.manifest.allow};
    final found = <DevMockPrivacyFinding>[];
    final scannedFiles = <String>{};
    for (final endpoint in set.endpoints) {
      final file = endpoint.file;
      final request = endpoint.request;
      found
        // An id made from a name has `_` where a number had blanks.
        ..addAll(
          _scanNote(endpoint.id.replaceAll('_', ' '), file, 'id', allowed),
        )
        ..addAll(_scanNote(endpoint.description, file, 'description', allowed))
        ..addAll(_scanPath(request.path, file, 'request.path', allowed))
        ..addAll(
          _scanPath(request.pathPattern, file, 'request.pathPattern', allowed),
        )
        ..addAll(
          _scanState(endpoint.initialState, file, 'initialState', allowed),
        );
      for (final (index, response) in endpoint.responses.indexed) {
        final path = 'responses[$index]';
        found
          ..addAll(_scanNote(response.name, file, '$path.name', allowed))
          ..addAll(
            _scanNote(response.description, file, '$path.description', allowed),
          )
          ..addAll(
            scanValue(
              response.body,
              file: file,
              keyPath: '$path.body',
              allowed: allowed,
            ),
          )
          ..addAll(
            scanValue(
              response.headers,
              file: file,
              keyPath: '$path.headers',
              allowed: allowed,
            ),
          );
        final when = response.when;
        for (final (section, conditions) in [
          ('query', when.query),
          ('headers', when.headers),
          ('body', when.body),
          ('pathParams', when.pathParams),
        ]) {
          for (final condition in conditions) {
            final keyFindings = _scanNote(
              condition.key,
              file,
              '$path.when.$section.<key>',
              allowed,
            );
            final name = keyFindings.isEmpty ? condition.key : '<key>';
            found
              ..addAll(keyFindings)
              ..addAll(
                _scanCondition(
                  condition,
                  file: file,
                  keyPath: '$path.when.$section.$name',
                  allowed: allowed,
                ),
              );
          }
        }
        for (final matcher in when.bodyText) {
          if (_isExpression(matcher)) continue;
          found.addAll(
            scanValue(
              matcher.expected,
              file: file,
              keyPath: '$path.when.bodyText',
              allowed: allowed,
            ),
          );
        }
        for (final condition in when.state) {
          for (final matcher in condition.matchers) {
            if (_isExpression(matcher)) continue;
            found.addAll(
              _scanState(
                matcher.expected,
                file,
                '$path.when.state.${condition.key}',
                allowed,
              ),
            );
          }
        }
        for (final MapEntry(:key, :value) in response.setState.entries) {
          if (value.op != DevMockStateOp.set) continue;
          found.addAll(
            _scanState(value.value, file, '$path.setState.$key', allowed),
          );
        }
        final bodyFile = response.bodyFile;
        if (bodyFile != null && scannedFiles.add(bodyFile)) {
          final content = set.files[bodyFile];
          if (content != null) {
            found.addAll(_scanFile(bodyFile, content, allowed));
          }
        }
      }
    }
    // Exported and served with the mocks, whether one uses them or not.
    for (final MapEntry(key: path, value: content) in set.files.entries) {
      if (path.startsWith('bodies/') && scannedFiles.add(path)) {
        found.addAll(_scanFile(path, content, allowed));
      }
    }
    for (final scenario in set.scenarios) {
      found
        ..addAll(_scanNote(scenario.name, scenario.file, 'name', allowed))
        ..addAll(
          _scanNote(
            scenario.description,
            scenario.file,
            'description',
            allowed,
          ),
        );
      for (final MapEntry(:key, :value) in scenario.state.entries) {
        found.addAll(_scanState(value, scenario.file, 'state.$key', allowed));
      }
    }
    return found;
  }

  /// Findings in the segments of a request [path] or path pattern.
  List<DevMockPrivacyFinding> _scanNote(
    String? text,
    String file,
    String keyPath,
    Set<String> allowed,
  ) => text == null
      ? const []
      : scanText(text, file: file, keyPath: keyPath, allowed: allowed);

  List<DevMockPrivacyFinding> _scanPath(
    String? path,
    String file,
    String keyPath,
    Set<String> allowed,
  ) => [
    if (path != null)
      for (final segment in path.split('/'))
        ...scanText(segment, file: file, keyPath: keyPath, allowed: allowed),
  ];

  /// Findings in a state [value]: by its text only, its key is the mocks'
  /// own name.
  List<DevMockPrivacyFinding> _scanState(
    Object? value,
    String file,
    String keyPath,
    Set<String> allowed,
  ) => value is String || value is num
      ? scanText('$value', file: file, keyPath: keyPath, allowed: allowed)
      : const [];

  static bool _isExpression(DevMockMatcher matcher) =>
      matcher.op == DevMockMatchOp.matches ||
      matcher.op == DevMockMatchOp.notMatches;

  List<DevMockPrivacyFinding> _scanCondition(
    DevMockCondition condition, {
    required String file,
    required String keyPath,
    required Set<String> allowed,
  }) => [
    for (final matcher in condition.matchers)
      if (!_isExpression(matcher))
        ...scanValue(
          {condition.key.split('.').last: matcher.expected},
          file: file,
          keyPath: keyPath,
          allowed: allowed,
          parentPath: true,
        ),
  ];

  List<DevMockPrivacyFinding> _scanFile(
    String file,
    String content,
    Set<String> allowed,
  ) {
    if (file.endsWith('.json')) {
      try {
        return scanValue(
          jsonDecode(content),
          file: file,
          keyPath: '',
          allowed: allowed,
        );
      } on FormatException {
        // Checked as text.
      }
    }
    return scanText(content, file: file, keyPath: '', allowed: allowed);
  }

  /// Findings in a decoded JSON [value]: every string, long number, map
  /// key, and personal or secret field. With [parentPath], map keys are not
  /// added to [keyPath].
  List<DevMockPrivacyFinding> scanValue(
    Object? value, {
    String file = '',
    String keyPath = '',
    Set<String> allowed = const {},
    bool parentPath = false,
  }) {
    final found = <DevMockPrivacyFinding>[];
    void walk(Object? key, Object? value, String path) {
      switch (value) {
        case final Map<Object?, Object?> map:
          for (final entry in map.entries) {
            if (parentPath) {
              walk(entry.key, entry.value, path);
              continue;
            }
            // A key can be data too: balances by phone number. It is named
            // `<key>`, never written, in what is reported.
            final keyFindings = scanText(
              '${entry.key}',
              file: file,
              keyPath: path.isEmpty ? '<key>' : '$path.<key>',
              allowed: allowed,
            );
            found.addAll(keyFindings);
            final name = keyFindings.isEmpty ? '${entry.key}' : '<key>';
            final childPath = path.isEmpty ? name : '$path.$name';
            walk(entry.key, entry.value, childPath);
          }
        case final List<Object?> list:
          for (final (index, item) in list.indexed) {
            walk(key, item, '$path[$index]');
          }
        case String() || num():
          final text = '$value';
          final textFindings = scanText(
            text,
            file: file,
            keyPath: path,
            allowed: allowed,
          );
          if (textFindings.isNotEmpty) {
            found.addAll(textFindings);
          } else if (key != null) {
            final field = _scanField('$key', debugDecodeUriText(text), allowed);
            if (field != null) {
              found.add(
                DevMockPrivacyFinding(
                  kind: field,
                  file: file,
                  keyPath: path,
                  value: text,
                  masked: SensitiveDataRedactor.maskKeepingTail(text),
                ),
              );
            }
          }
      }
    }

    walk(null, value, keyPath);
    return found;
  }

  DevMockPrivacyKind? _scanField(String key, String text, Set<String> allowed) {
    final cleaned = SensitiveDataRedactor.westernDigits(_clean(text, allowed));
    if (cleaned.trim().isEmpty || _fakeWords.hasMatch(cleaned)) return null;
    if (redactor.isPartialKey(key)) {
      // A birth date is no number of a person: a made-up one looks the same.
      if (_date.hasMatch(cleaned.trim())) return null;
      final digits = cleaned.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 7) return DevMockPrivacyKind.personalField;
    } else if (redactor.isSecretKey(key) ||
        DebugCredentialHeaders.tokenHeaders.contains(key.toLowerCase())) {
      final trimmed = cleaned.trim();
      if (_randomLooking.hasMatch(trimmed) &&
          RegExp(r'\d').hasMatch(trimmed) &&
          RegExp('[A-Za-z]').hasMatch(trimmed)) {
        return DevMockPrivacyKind.secretValue;
      }
    }
    return null;
  }

  /// The value of a field in a text: one word, or a number with blanks. A
  /// sentence after `phone:` is no value.
  static final RegExp _fieldValue = RegExp(r'^(?:[\w%+/=.\-]+|[\d ()+.\-]+)$');

  /// [text] with the real-looking value of each personal or secret field in
  /// it (an XML element, a form field, a `key: value` pair) replaced by
  /// what [fake] gives.
  @internal
  String replaceFields(
    String text,
    String Function(DevMockPrivacyKind kind, String key, String value) fake, {
    Set<String> allowed = const {},
  }) => redactor.mapSensitiveFields(text, (key, value, {required isSecret}) {
    final written = value.trim();
    if (!_fieldValue.hasMatch(written)) return value;
    final kind = _scanField(key, debugDecodeUriText(written), allowed);
    return kind == null ? value : fake(kind, key, written);
  });

  /// Findings in free [text]: at most one, the first kind found. Data that
  /// is escaped in it is found too: encoded inside a link or a form
  /// (`to=https%3A%2F%2F…token%3D…`), or in JSON or HTML kept as text.
  List<DevMockPrivacyFinding> scanText(
    String text, {
    String file = '',
    String keyPath = '',
    Set<String> allowed = const {},
  }) {
    final inner = _scanEscaped(text, allowed, 0);
    return [
      if (inner != null)
        DevMockPrivacyFinding(
          kind: inner.kind,
          file: file,
          keyPath: keyPath,
          // As written: its line in the file is looked for by it.
          value: text,
          masked: inner.masked,
        ),
    ];
  }

  /// How many times a value may be encoded over.
  static const int _maxEncodings = 3;

  DevMockPrivacyFinding? _scanEscaped(
    String text,
    Set<String> allowed,
    int encodings,
  ) {
    var found = _scanWritten(text, allowed: allowed).firstOrNull;
    if (found != null) return found;
    final plain = debugWithoutHidingEscapes(text);
    if (plain != text) {
      found = _scanWritten(plain, allowed: allowed).firstOrNull;
    }
    if (encodings == _maxEncodings || !plain.contains('%')) return found;
    debugMaskEncodedValues(plain, (decoded) {
      found ??= _scanEscaped(decoded, allowed, encodings + 1);
      return decoded;
    });
    return found;
  }

  /// Findings in [text] as it is written, no escape read.
  List<DevMockPrivacyFinding> _scanWritten(
    String text, {
    String file = '',
    String keyPath = '',
    Set<String> allowed = const {},
  }) {
    if (!_mayHoldData(text)) return const [];
    // A rate or a coordinate: its decimals can look like a card number.
    if (_decimal.hasMatch(text)) return const [];
    final cleaned = SensitiveDataRedactor.westernDigits(_clean(text, allowed));
    if (cleaned.trim().isEmpty) return const [];
    final masked = redactor.redactPatterns(cleaned);
    final extraPhone = extraPhonePatterns.any((p) => p.hasMatch(cleaned));
    if (masked == cleaned && !extraPhone) {
      DevMockPrivacyFinding? field;
      replaceFields(text, allowed: allowed, (kind, _, value) {
        field ??= DevMockPrivacyFinding(
          kind: kind,
          file: file,
          keyPath: keyPath,
          value: text,
          masked: SensitiveDataRedactor.maskKeepingTail(value),
        );
        return value;
      });
      return [?field];
    }
    final kind = extraPhone || _isPhone(cleaned)
        ? DevMockPrivacyKind.phone
        : _holdsToken(cleaned) || SensitiveDataRedactor.holdsLinkSecret(cleaned)
        ? DevMockPrivacyKind.token
        : _email.hasMatch(cleaned)
        ? DevMockPrivacyKind.email
        : DevMockPrivacyKind.cardOrIban;
    var preview = masked == cleaned
        ? SensitiveDataRedactor.maskKeepingTail(cleaned)
        : masked;
    if (preview.length > 80) preview = '${preview.substring(0, 77)}...';
    return [
      DevMockPrivacyFinding(
        kind: kind,
        file: file,
        keyPath: keyPath,
        value: text,
        masked: preview,
      ),
    ];
  }

  /// Whether [text] can hold anything to find: a number of six digits or
  /// more, an email, a field with its value, or a token. Most texts of the
  /// mocks are names and short words, which need no pattern.
  static bool _mayHoldData(String text) {
    var digits = 0;
    for (var index = 0; index < text.length; index++) {
      final codeUnit = text.codeUnitAt(index);
      if (codeUnit >= 0x30 && codeUnit <= 0x39 ||
          codeUnit >= 0x660 && codeUnit <= 0x669 ||
          codeUnit >= 0x6F0 && codeUnit <= 0x6F9) {
        if (++digits >= 6) return true;
      } else if (codeUnit == 0x3A ||
          codeUnit == 0x3C ||
          codeUnit == 0x3D ||
          codeUnit == 0x40 ||
          codeUnit == 0x25) {
        // `:`, `<`, `=`, `@` and `%` (an escaped `@`).
        return true;
      }
    }
    return text.length >= 8 && _holdsToken(text);
  }

  bool _isPhone(String text) {
    final patterns = redactor.includesAppRules
        ? SensitiveDataRedactor.phonePatterns
        : SensitiveDataRedactor.defaultPhonePatterns;
    return patterns.any((pattern) => pattern.hasMatch(text));
  }

  /// [text] without templates, allowed values, test emails and short
  /// placeholder bearer tokens.
  ///
  /// An allowed value counts only as a whole: `count: "1234"` under `fake:`
  /// must not hide a real card number that holds those digits.
  static String _clean(String text, Set<String> allowed) {
    if (allowed.contains(text)) return '';
    var cleaned = debugWithoutTemplateTags(text);
    for (final value in allowed) {
      // Nothing this short is ever reported by itself.
      if (value.length < _minAllowedLength || !cleaned.contains(value)) {
        continue;
      }
      cleaned = cleaned.replaceAll(_wholeValue(value), ' ');
    }
    if (cleaned.contains('@') || cleaned.contains('%40')) {
      cleaned = cleaned.replaceAll(_reservedEmail, ' ');
    }
    return cleaned.replaceAll(_shortBearer, ' ');
  }

  static const int _minAllowedLength = 6;

  /// Digits fewer than this may be one group of a number written with
  /// spaces or dashes (`4111 111111 11111`).
  static const int _maxGroupDigits = 7;

  static final RegExp _onlyDigits = RegExp(r'^\d+$');

  /// Matches [value] standing alone in a text: not a part of a longer word
  /// or number, nor of an email's name.
  static RegExp _wholeValue(String value) {
    final isGroup =
        value.length <= _maxGroupDigits && _onlyDigits.hasMatch(value);
    return RegExp(
      '(?<![A-Za-z0-9])${isGroup ? r'(?<!\d[ \-])' : ''}'
      '${RegExp.escape(value)}'
      '(?![A-Za-z0-9])${isGroup ? r'(?![ \-]\d)' : ''}'
      '${value.contains('@') ? '' : r'(?![A-Za-z0-9._%+\-]*(?:@|%40))'}',
    );
  }
}
