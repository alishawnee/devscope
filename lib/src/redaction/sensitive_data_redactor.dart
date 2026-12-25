import 'package:devscope/src/redaction/debug_credential_headers.dart';
import 'package:devscope/src/redaction/debug_escaped_text.dart';
import 'package:meta/meta.dart';

/// Masks secrets and personal data before they reach a log line, the debug
/// panel or an exported log.
///
/// Two passes, both safe to run on anything:
///
/// - [redactValue] walks decoded JSON (maps and lists). A field named in
///   [secretKeys], or whose name ends with one of [secretKeySuffixes]
///   (`X-Api-Key`, `clientSecret`, `X-Auth-Token`), is replaced whole; a field
///   named in [partialKeys] keeps only its last [visibleTailLength] characters.
/// - [redactText] scans free text for values that leak without a field name:
///   bearer tokens, JWTs, email addresses (the part before the `@`), IBANs,
///   card numbers (Luhn-valid runs of 13 to 19 digits starting with 2 to
///   6, or 12-digit Maestro numbers; timestamps excluded) and phone numbers
///   ([phonePatterns]: international numbers by default).
///
/// Key names are compared without case, `_`, `-` or spaces, so
/// `access_token`, `accessToken` and `Access-Token` are the same key.
///
/// The rules come from two places:
///
/// - the instance: its key sets, replaceable through the constructor;
/// - the app's rules, shared by every instance: its own field names and
///   local phone formats, set with [configureAppRules] (in every build)
///   and added to by `DevScopeConfig.redaction` (debug builds): the
///   kit's configuration adds its field names to the ones set before, and
///   replaces the phone formats only when it sets some.
///
/// An instance applies both unless built with `includesAppRules: false`.
/// [standard], the one the kit uses, is the default key sets plus the
/// app's rules: what it masks changes when the app's rules are set.
class SensitiveDataRedactor {
  const SensitiveDataRedactor({
    this.secretKeys = defaultSecretKeys,
    this.partialKeys = defaultPartialKeys,
    this._secretKeySuffixes,
    this._partialKeySuffixes,
    this.includesAppRules = true,
  });

  /// The default key sets plus the app's rules ([configureAppRules]).
  ///
  /// Const, yet what it masks follows the app's rules: they are read when
  /// it masks, so before `DevScope.configure` (an early call, an early
  /// state) it masks with the default sets only.
  static const SensitiveDataRedactor standard = SensitiveDataRedactor();

  /// Whether the app's rules ([configureAppRules]) apply besides this
  /// instance's own key sets; without them, phone numbers are matched with
  /// [defaultPhonePatterns].
  final bool includesAppRules;

  static const String redacted = '(redacted)';

  /// [redacted] without its closing parenthesis: a value read up to a `)`
  /// stops before it.
  static final String _redactedOpening = redacted.substring(
    0,
    redacted.length - 1,
  );

  /// What a partly masked value starts with: `****1234`.
  static const String maskPrefix = '****';

  static const int visibleTailLength = 4;

  /// Replaced whole: credentials and anything that grants access.
  static const Set<String> defaultSecretKeys = {
    'accesstoken',
    'sessiontoken',
    'refreshtoken',
    'idtoken',
    'token',
    // Not a bare `code`: that is how most APIs name an error code, which QA
    // needs to read. An app whose OTP field is `code` adds it through
    // `extraSecretKeys`.
    'authcode',
    'authorizationcode',
    'otpcode',
    'smscode',
    'verificationcode',
    'activationcode',
    'pincode',
    'otp',
    'mpin',
    'newmpin',
    'pin',
    'pinblock',
    'password',
    'secret',
    'apikey',
    'privatekey',
    'passcode',
    'credentials',
    DebugCredentialHeaders.authorization,
    DebugCredentialHeaders.cookie,
    'setcookie',
    'signature',
    'digitalsignature',
    'devicefingerprint',
    'cvv',
    'cvv2',
    'cvc',
    // A whole word that ends in `pin` or `otp`, not after a word boundary.
    'tpin',
    'otpvalue',
    'pinvalue',
    // Time- and counter-based one-time passwords.
    'totp',
    'hotp',
    'sessionid',
    // The session cookies of Java and PHP servers, in links too.
    'jsessionid',
    'phpsessid',
    'sid',
    'csrf',
    'xsrf',
    'nonce',
    'expiry',
    'expirydate',
    'cardexpiry',
    'expdate',
    'expirymonth',
    'expiryyear',
    'expmonth',
    'expyear',
    'bearer',
    'cookies',
    // The magnetic stripe of a card.
    'track1',
    'track2',
    'track1data',
    'track2data',
    // Lists of them. Not `pins`, which are places on a map too.
    'tokens',
    'secrets',
    'credential',
  };

  /// Name endings that mark a credential whatever comes before them:
  /// `xapikey`, `xauthtoken`, `clientsecret`, `adminpassword`.
  static const Set<String> defaultSecretKeySuffixes = {
    'token',
    'secret',
    'apikey',
    'password',
    'passwd',
    'privatekey',
    'secretkey',
    'pwd',
    'passphrase',
    // `Proxy-Authorization`, `X-Authorization`: a `Basic …` credential.
    DebugCredentialHeaders.authorization,
    // `transactionPin`, `X-OTP`, `cardCvv`, `newPasscode`; whole words only,
    // so `spin` and `mapping` stay readable.
    'pin',
    'otp',
    'cvv',
    'cvc',
    'cvv2',
    'passcode',
    'mpin',
    'pinblock',
    'securitycode',
    // `newPinCode`, `transactionOtpCode`, `smsVerificationCode`,
    // `newPinValue`; a bare `code` (an error code) stays readable.
    'pincode',
    'otpcode',
    'verificationcode',
    'pinvalue',
    'otpvalue',
    'sessionid',
    'csrf',
    'xsrf',
    // `new_password_confirmation`, `passwordHash`.
    'passwordconfirmation',
    'passwordconfirm',
    'passwordrepeat',
    'passwordhash',
    // `AWS_SECRET_ACCESS_KEY`, `Ocp-Apim-Subscription-Key`, `X-Signature`.
    'accesskey',
    'subscriptionkey',
    'signature',
    'securityanswer',
    'secretanswer',
    // The same names with a word after them, and lists of them.
    'passwords',
    'passwordnew',
    'passwordold',
    'passwordcurrent',
    'passworddigest',
    'passcodes',
    'pinnew',
    'pinold',
    'pincurrent',
    'pinconfirm',
    'pinconfirmation',
    'pinhash',
    'otps',
    'otphash',
    'accesstokens',
    'refreshtokens',
    'devicetokens',
    'tokenvalue',
    'tokenhash',
    'apikeys',
    'apikeyvalue',
    // Keys and codes that sign in or recover an account.
    'jwt',
    'authkey',
    'encryptionkey',
    'signingkey',
    'masterkey',
    'accesscode',
    'secretcode',
    'onetimecode',
    'confirmationcode',
    'recoverycode',
    'recoverycodes',
    'backupcode',
    'backupcodes',
    'recoveryphrase',
    'seedphrase',
    'mnemonic',
    // OAuth and SAML: a PKCE verifier, a signed client or user.
    'codeverifier',
    'clientassertion',
    'samlresponse',
    'csrftoken',
    'csrfmiddlewaretoken',
  };

  /// Name endings that mark a personal field whatever comes before them:
  /// `customerMobile`, `senderPhoneNumber`, `beneficiaryIban`. Not `pan`,
  /// which ends ordinary words (`timespan`), nor a bare `name` or `address`
  /// (`fileName`, `ipAddress`).
  static const Set<String> defaultPartialKeySuffixes = {
    'phone',
    'phonenumber',
    'mobile',
    'mobilenumber',
    'msisdn',
    'iban',
    'accountnumber',
    'cardnumber',
    'nationalid',
    'nationalidnumber',
    'documentnumber',
    'passportnumber',
    // The same numbers with a short ending: `accountNo`, `card_no`.
    'phoneno',
    'mobileno',
    'accountno',
    'cardno',
    'passportno',
    'email',
    'fullname',
    'holdername',
    'firstname',
    'middlename',
    'lastname',
    'surname',
    'familyname',
    'givenname',
    'mothername',
    'cardholder',
    'cardholdername',
    'nameoncard',
    'dob',
    'dateofbirth',
    'birthdate',
    'birthday',
    'phones',
    'phonenumbers',
    'mobiles',
    'mobilenumbers',
    'emails',
    'ibans',
    'accountnumbers',
    'cardnumbers',
    'telephone',
    'telephonenumber',
    'ibanno',
    'ibannumber',
    'civilid',
    'nationalnumber',
    'walletnumber',
  };

  /// The [defaultPartialKeySuffixes] masked whole: four characters are most
  /// of a short name (`Ahmed`), and the month and day of a birth date.
  static const Set<String> _wholeKeySuffixes = {
    'fullname',
    'holdername',
    'firstname',
    'middlename',
    'lastname',
    'surname',
    'familyname',
    'givenname',
    'mothername',
    'cardholder',
    'cardholdername',
    'nameoncard',
    'dob',
    'dateofbirth',
    'birthdate',
    'birthday',
  };

  /// [value] of the personal field [key] ([isPartialKey]), masked: its last
  /// four characters are kept, but nothing of a name or a birth date.
  @internal
  static String maskPersonalField(Object? key, String value) =>
      _namesIn(key).any(
        (name) =>
            _endsWithWords(name, _wholeKeySuffixes) ||
            _joinedWholeEndings.any(_normalizeKey(name).endsWith),
      )
      ? redacted
      : maskKeepingTail(value);

  /// Kept to their last four characters: identifiers QA still needs to tell
  /// apart.
  static const Set<String> defaultPartialKeys = {
    'pan',
    'cardnumber',
    'accountnumber',
    'iban',
    'nationalid',
    'nationalidnumber',
    'documentnumber',
    'personalnumber',
    'idnumber',
    'phone',
    'phonenumber',
    'mobile',
    'mobilenumber',
    'msisdn',
    'passport',
    'ssn',
  };

  final Set<String> secretKeys;
  final Set<String> partialKeys;
  final Set<String>? _secretKeySuffixes;
  final Set<String>? _partialKeySuffixes;

  /// The name endings matched besides [partialKeys]:
  /// [defaultPartialKeySuffixes] with the default keys, none with a custom
  /// key list unless given too.
  Set<String> get partialKeySuffixes =>
      _partialKeySuffixes ??
      (identical(partialKeys, defaultPartialKeys)
          ? defaultPartialKeySuffixes
          : const {});

  /// The name endings matched besides [secretKeys]: [defaultSecretKeySuffixes]
  /// with the default keys, none with a custom key list unless given too.
  Set<String> get secretKeySuffixes =>
      _secretKeySuffixes ??
      (identical(secretKeys, defaultSecretKeys)
          ? defaultSecretKeySuffixes
          : const {});

  static final RegExp _keySeparatorPattern = RegExp(r'[_\-\s]');

  // A token ends where the next `Bearer ` starts, even with only a `/`
  // between them.
  static final RegExp _bearerTokenPattern = RegExp(
    r'(Bearer\s+)(?:(?!Bearer\s)[A-Za-z0-9\-._~+/])+=*',
    caseSensitive: false,
  );

  static final RegExp _jsonWebTokenPattern = RegExp(
    r'(?:\b|(?<=\\[nrt]))eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
  );

  /// The password of a link (`https://user:password@10.0.0.5`), on any host:
  /// one without a dot is no email address, which hid it only by chance.
  ///
  /// The link may be written inside a JSON text (`https:\/\/…`) or inside
  /// another link (`https%3A%2F%2Fuser%3Apassword%40…`).
  static final RegExp _linkPasswordPattern = RegExp(
    r'''(:(?:\\{0,15}/){2}[^\s/:@"'<>?#\\]{0,64}:)[^\s/"'<>?#\\]{1,256}(?=@)'''
    r'''|(%3A%2F%2F(?:(?!%2F|%3F|%23|%3A|%40)[^\s/:@"'<>?#\\&]){0,64}%3A)'''
    r'''(?:(?!%2F|%3F|%23)[^\s/"'<>?#\\&]){1,256}(?=%40)''',
    caseSensitive: false,
  );

  /// A token in place of the user of a link (`https://ghpA1b2…@10.0.0.5`):
  /// 12 characters or more, a digit among them.
  static final RegExp _linkTokenPattern = RegExp(
    r'''(:(?:\\{0,15}/){2})(?=[^\s/:@"'<>?#\\\d]{0,255}\d)'''
    r'''[^\s/:@"'<>?#\\]{12,256}(?=@)'''
    r'''|(%3A%2F%2F)(?=[A-Z_.~\-]{0,255}\d)[\w.~\-]{12,256}(?=%40)''',
    caseSensitive: false,
  );

  /// Whether [text] holds a link with a password or a token in it.
  @internal
  static bool holdsLinkSecret(String text) =>
      _linkPasswordPattern.hasMatch(text) || _linkTokenPattern.hasMatch(text);

  static String _maskLinkSecret(Match match) =>
      '${match.group(1) ?? match.group(2)}$redacted';

  /// A Firebase push token, whatever its field is named (`fcm`, `push`).
  static final RegExp _pushTokenPattern = RegExp(
    r'(?<![\w\-])(?:[\w\-]{8,64}:)?APA91b[\w\-]{20,}',
  );

  /// Runs of 12 digits or more, grouped by single spaces or dashes as
  /// cards are printed (`4111 1111 1111 1111`). A run can hold other
  /// numbers next to a card (its expiry); [_maskCardsIn] finds the card.
  static final RegExp _digitRunPattern = RegExp(
    r'(?<!\d)\d(?:[ \-\u00A0\u2009\u202F]?\d){11,}(?!\d)',
  );

  static final RegExp _digitGroupPattern = RegExp(r'\d+');

  /// How cards are printed, by the length of each group: whole, in fours,
  /// or as American Express and Diners Club.
  static final RegExp _cardGroupingPattern = RegExp(
    r'^(?:1[2-9]|4,4,4(?:,4(?:,[1-3])?)?|4,6,[45])$',
  );

  /// The 12-digit cards: Maestro, which starts with 50 or 56 to 69.
  static final RegExp _twelveDigitCardPrefixPattern = RegExp(
    r'^(?:50|5[6-9]|6)',
  );

  /// An email address; the part before the `@` is masked. Not an asset
  /// name such as `icon@2x.png`. The `@` may be escaped, as in a link
  /// (`?q=ali%40example.com`).
  static final RegExp _emailPattern = RegExp(
    r'(?<![\w.%+\-])[A-Za-z0-9._%+\-]{1,64}(@|%40)(?!\dx\.)'
    r'((?:[A-Za-z0-9\-]{1,63}\.){1,8}[A-Za-z]{2,24})(?![\w\-])',
  );

  /// Any case, grouped by spaces or not (`IQ98 NBIQ 8501 …`); a match is
  /// masked only when its ISO 7064 check digits are right, so ids and
  /// hashes of the same shape stay readable.
  static final RegExp _ibanPattern = RegExp(
    r'(?:\b|(?<=\\[nrt]))[A-Za-z]{2}\d{2}(?:[A-Za-z0-9]{11,30}|(?: [A-Za-z0-9]{4}){2,7}(?: [A-Za-z0-9]{1,4})?)\b',
  );

  /// What may stand between two digits of a phone number: one space (a
  /// non-breaking or thin one too) or dash, and a parenthesis.
  static const String _phoneGap =
      r'(?:[ \-\u00A0\u2009\u202F]?\(|\)[ \-\u00A0\u2009\u202F]?'
      r'|[ \-\u00A0\u2009\u202F])?';

  /// An international number: `+` and 8 to 15 digits, grouped or not
  /// (`+9647701234567`, `+964 770 123 4567`, `+1 (415) 555-2671`). Groups
  /// split by dots need a last one of four digits (`+964.770.123.4567`), so
  /// a signed amount (`+1250000.500`) stays readable.
  static final RegExp internationalPhonePattern = RegExp(
    r'(?:(?<![\w+])|(?<=\\[nrt]))'
    '\\+(?:\\d(?:$_phoneGap\\d){7,14}'
    r'|\d{1,3}(?:\.\d{2,4}){2,3}\.\d{4})(?!\d)',
  );

  /// Iraqi mobiles in every written form: `+964 7…`, `00964 7…`, `964 7…`
  /// and `07…`. Add it with [configureAppRules] in an Iraqi app.
  static final RegExp iraqiMobilePattern = RegExp(
    '(?<!\\d)(?:\\+964|00964|964|0)${_phoneGap}7(?:$_phoneGap\\d){9}(?!\\d)',
  );

  /// The phone formats masked when an app sets none.
  static List<RegExp> get defaultPhonePatterns => [internationalPhonePattern];

  static Set<String> _appSecretKeys = const {};
  static Set<String> _appPartialKeys = const {};
  static List<RegExp> _phonePatterns = defaultPhonePatterns;

  /// The phone formats masked in free text now.
  static List<RegExp> get phonePatterns => List.unmodifiable(_phonePatterns);

  /// Adds the app's own sensitive field names (any spelling: they are
  /// normalised like the built-in ones) and sets the phone formats to mask,
  /// for every redactor of the kit.
  static void configureAppRules({
    Set<String> extraSecretKeys = const {},
    Set<String> extraPartialKeys = const {},
    List<RegExp>? phonePatterns,
  }) {
    _kinds.clear();
    _appSecretKeys = {for (final key in extraSecretKeys) _normalizeKey(key)};
    _appPartialKeys = {for (final key in extraPartialKeys) _normalizeKey(key)};
    _phonePatterns = phonePatterns ?? defaultPhonePatterns;
  }

  /// Adds [extraSecretKeys] and [extraPartialKeys] to the app's rules set
  /// before, and replaces the phone formats only when [phonePatterns] is
  /// not null: what `DevScope.configure` does with
  /// `DevScopeConfig.redaction`, so it never drops the rules an app set
  /// with [configureAppRules].
  @internal
  static void mergeAppRules({
    Set<String> extraSecretKeys = const {},
    Set<String> extraPartialKeys = const {},
    List<RegExp>? phonePatterns,
  }) {
    _kinds.clear();
    _appSecretKeys = {
      ..._appSecretKeys,
      for (final key in extraSecretKeys) _normalizeKey(key),
    };
    _appPartialKeys = {
      ..._appPartialKeys,
      for (final key in extraPartialKeys) _normalizeKey(key),
    };
    if (phonePatterns != null) _phonePatterns = phonePatterns;
  }

  /// Back to the built-in rules only; for tests and `DevScope.reset`.
  @internal
  static void resetAppRules() => configureAppRules();

  bool isSecretKey(Object? key) =>
      _usesSharedRules ? _kindOf('$key').isSecret : _isSecretKey(key);

  bool isPartialKey(Object? key) =>
      _usesSharedRules ? _kindOf('$key').isPartial : _isPartialKey(key);

  /// Whether this instance masks exactly as [standard]: the names worked
  /// out so far ([_kinds]) are then its own too.
  bool get _usesSharedRules =>
      includesAppRules &&
      identical(secretKeys, defaultSecretKeys) &&
      identical(partialKeys, defaultPartialKeys) &&
      _secretKeySuffixes == null &&
      _partialKeySuffixes == null;

  /// What the names seen so far are: a body repeats the same few names in
  /// every item, and working one out costs far more than looking it up.
  /// Emptied when the app's rules change, and when it is full (names made
  /// from data).
  static final Map<String, ({bool isSecret, bool isPartial})> _kinds = {};
  static const int _maxKinds = 1000;
  static const int _maxKindLength = 64;

  static ({bool isSecret, bool isPartial}) _kindOf(String key) {
    final known = _kinds[key];
    if (known != null) return known;
    final kind = (
      isSecret: standard._isSecretKey(key),
      isPartial: standard._isPartialKey(key),
    );
    if (key.length > _maxKindLength) return kind;
    if (_kinds.length >= _maxKinds) _kinds.clear();
    return _kinds[key] = kind;
  }

  bool _isSecretKey(Object? key) => _namesIn(key).any((name) {
    final normalizedName = _normalizeKey(name);
    return secretKeys.contains(normalizedName) ||
        (includesAppRules && _appSecretKeys.contains(normalizedName)) ||
        _endsWithWords(name, secretKeySuffixes) ||
        (identical(secretKeySuffixes, defaultSecretKeySuffixes) &&
            _isOneWord(normalizedName) &&
            _joinedSecretEndings.any(normalizedName.endsWith));
  });

  bool _isPartialKey(Object? key) => _namesIn(key).any((name) {
    final normalizedName = _normalizeKey(name);
    return partialKeys.contains(normalizedName) ||
        (includesAppRules && _appPartialKeys.contains(normalizedName)) ||
        _endsWithWords(name, partialKeySuffixes) ||
        (identical(partialKeySuffixes, defaultPartialKeySuffixes) &&
            _isOneWord(normalizedName) &&
            (_joinedPartialEndings.any(normalizedName.endsWith) ||
                _joinedWholeEndings.any(normalizedName.endsWith)));
  });

  /// Not a route or a sentence used as a key, which only ends in the name.
  static bool _isOneWord(String name) => _oneWordPattern.hasMatch(name);
  static final RegExp _oneWordPattern = RegExp(r'^\w+$');

  /// The endings that end no ordinary word, matched in names written as one
  /// word too (`userpassword`, `authtoken`). The others need a word of their
  /// own: `pin` ends `spin`, `phone` ends `microphone`.
  static const Set<String> _joinedSecretEndings = {
    'password', 'passwd', 'passcode', 'pwd', 'token', 'secret', //
    'apikey', 'secretkey', 'privatekey', 'accesskey', 'otp', 'cvv',
    'pincode', 'otpcode', 'verificationcode', 'securitycode', 'sessionid',
    'userpin', 'mypin', 'newpin', 'oldpin', 'cardpin', 'loginpin',
    'confirmpin', 'transactionpin',
  };

  static const Set<String> _joinedPartialEndings = {
    'phonenumber', 'mobilenumber', 'accountnumber', 'cardnumber', //
    'passportnumber', 'phoneno', 'mobileno', 'accountno', 'nationalid',
    'msisdn', 'userphone', 'customerphone', 'contactphone', 'senderphone',
    'receiverphone', 'usermobile', 'customermobile', 'useremail',
    'customeremail',
  };

  /// The same for the names masked whole.
  static const Set<String> _joinedWholeEndings = {
    'fullname', 'firstname', 'middlename', 'lastname', 'dateofbirth', //
    'birthdate',
  };

  static final RegExp _nestedNamePattern = RegExp(
    r'[\[\].:/\\@>#$|?!*]|%5[BD]',
    caseSensitive: false,
  );
  static final RegExp _bracketPattern = RegExp(
    r'(?:[\[\]]|%5[BD])+',
    caseSensitive: false,
  );
  static final RegExp _routePattern = RegExp(r'^/|//|\s\S*/');
  static final RegExp _dotPattern = RegExp(r'\.');
  static final RegExp _pathSeparatorPattern = RegExp(r'[.:/\\@>#$|]');

  // Read from the end, not with a pattern: a pattern tries every character
  // of a long run first, and a name of 60,000 colons blocked the app.

  /// [name] without the signs at its end (`password:`).
  static String _withoutSigns(String name) {
    var end = name.length;
    while (end > 0 && ':?!*'.contains(name[end - 1])) {
      end--;
    }
    return name.substring(0, end);
  }

  /// [name] without the list indexes at its end (`otp.0`).
  static String _withoutDottedIndexes(String name) {
    var end = name.length;
    while (true) {
      final start = _digitsStart(name, end);
      if (start == end || start == 0 || name[start - 1] != '.') break;
      end = start - 1;
    }
    return name.substring(0, end);
  }

  /// [name] without the number at its end (`password2`, `pin_1`).
  static String _withoutNumber(String name) {
    var end = _digitsStart(name, name.length);
    if (end == name.length) return name;
    if (end > 0 && (name[end - 1] == '_' || name[end - 1] == '-')) end--;
    return name.substring(0, end);
  }

  /// Where the digits that end at [end] start; [end] when there are none.
  static int _digitsStart(String name, int end) {
    var start = end;
    while (start > 0) {
      final codeUnit = name.codeUnitAt(start - 1);
      if (codeUnit < 0x30 || codeUnit > 0x39) break;
      start--;
    }
    return start;
  }

  /// The names in [key]: itself; each part of a nested field written flat
  /// (`user[password]`, as forms and queries do), or the last one of a path
  /// (`user.password`, `user/password`, `otp.0`) or after a prefix
  /// (`ns2:pin`, `@password`, as XML turned into JSON has); and each
  /// without its number (`password2`). A URL or a route used as a key
  /// (`/auth/token`, `GET /auth/token`) is no field name.
  static Iterable<String> _namesIn(Object? key) {
    final text = '$key';
    if (text.isEmpty) return const [];
    final last = text.codeUnitAt(text.length - 1);
    final isNumbered = last >= 0x30 && last <= 0x39;
    if (!isNumbered && !_nestedNamePattern.hasMatch(text)) return [text];
    final separators = _routePattern.hasMatch(text)
        ? _dotPattern
        : _pathSeparatorPattern;
    final names = {
      text,
      for (final part in text.split(_bracketPattern))
        _withoutDottedIndexes(_withoutSigns(part)).split(separators).last,
    };
    return {...names, for (final name in names) _withoutNumber(name)}
      ..remove('');
  }

  /// Text longer than this many characters is not masked whole: only a
  /// masked prefix of [keptPrefixChars] is kept, followed by
  /// [truncatedMarker] ([truncateAndMask]). It is also about how much text
  /// [redactValue] keeps from a whole map or list.
  static const int maxTextChars = 256 * 1024;

  /// How much of a text over [maxTextChars] is kept, before masking.
  static const int keptPrefixChars = 4 * 1024;

  /// What follows the kept part of a text or structure that was cut:
  /// `… (truncated, 1048576 bytes)`, `… (truncated, 120 more items)`.
  static const String truncatedMarker = '… (truncated, ';

  /// The key under which [redactValue] says how many fields of a map it
  /// left out.
  static const String truncatedFieldsKey = '…';

  /// [text] masked with [redactText] when it is at most [maxTextChars]
  /// long; otherwise its masked start ([keptPrefixChars]) and its length
  /// in UTF-8 bytes: `<prefix>… (truncated, 1048576 bytes)`. Masking a long
  /// text costs time on the UI isolate, and the logs keep it.
  String truncateAndMask(String text) =>
      text.length <= maxTextChars ? redactText(text) : _truncated(text);

  /// The masked start of [text] and how long it was. The token the cut
  /// falls in is dropped, so no secret is kept half masked; when one token
  /// fills the whole kept part (a base64 body), it is cut where the kept
  /// part ends instead, so something is still shown. The cut never splits
  /// a character made of two UTF-16 code units.
  String _truncated(String text) {
    final limit = keptPrefixChars < text.length ? keptPrefixChars : text.length;
    var end = limit;
    while (end > 0 && _isTokenCharacter(text.codeUnitAt(end - 1))) {
      end--;
    }
    if (end == 0) end = limit;
    if (end > 1 && _isHighSurrogate(text.codeUnitAt(end - 1))) end--;
    final prefix = redactText(_redactCutXmlField(text.substring(0, end)));
    return '$prefix$truncatedMarker${_utf8Length(text)} bytes)';
  }

  /// Whether [codeUnit] is the first half of a character made of two UTF-16
  /// code units (an emoji): text cut after it would hold half a character.
  static bool _isHighSurrogate(int codeUnit) =>
      codeUnit >= 0xD800 && codeUnit <= 0xDBFF;

  /// Whether [codeUnit] can be part of a token, a number or a word:
  /// letters, digits and `._~+/=-`.
  static bool _isTokenCharacter(int codeUnit) =>
      (codeUnit >= 0x30 && codeUnit <= 0x39) ||
      (codeUnit >= 0x41 && codeUnit <= 0x5A) ||
      (codeUnit >= 0x61 && codeUnit <= 0x7A) ||
      _tokenPunctuation.contains(codeUnit);

  static final Set<int> _tokenPunctuation = '._~+/=-'.codeUnits.toSet();

  /// The length of [text] in UTF-8 bytes, without encoding it.
  static int _utf8Length(String text) {
    var length = 0;
    for (var index = 0; index < text.length; index++) {
      final codeUnit = text.codeUnitAt(index);
      if (codeUnit < 0x80) {
        length += 1;
      } else if (codeUnit < 0x800) {
        length += 2;
      } else if (codeUnit >= 0xD800 &&
          codeUnit <= 0xDBFF &&
          index + 1 < text.length) {
        // A surrogate pair: one character of four bytes.
        length += 4;
        index++;
      } else {
        length += 3;
      }
    }
    return length;
  }

  /// A copy of [value] with every secret or personal field masked,
  /// recursively, and every string scanned with [redactText].
  ///
  /// Any other object (a request model, a `DateTime`) is first turned into
  /// JSON through its `toJson()`, or into its `toString()`, so its fields
  /// are masked too and the result always encodes as JSON.
  ///
  /// The copy keeps about [maxTextChars] characters of text in all: a
  /// string over that, or over what is left, keeps only its masked start
  /// ([truncateAndMask]), and once the text is spent a list ends with
  /// `… (truncated, N more items)` and a map with a [truncatedFieldsKey]
  /// field saying how many fields it left out. A huge decoded body (a
  /// base64 document, thousands of items) is not masked nor kept whole.
  Object? redactValue(Object? value) =>
      _redactValue(value, 0, _TextBudget(maxTextChars));

  /// Deep enough for any real body; stops a `toJson()` that returns itself.
  static const int _maxDepth = 32;

  Object? _redactValue(Object? value, int depth, _TextBudget budget) {
    if (value == null || value is bool) {
      budget.spend(1);
      return value;
    }
    if (value is num) {
      budget.spend(1);
      return _redactNumber(value);
    }
    if (value is String) return _redactLeafText(value, budget);
    if (depth > _maxDepth) return _redactLeafText(_textOf(value), budget);
    if (value is Map) {
      final masked = <String, Object?>{};
      var index = 0;
      for (final entry in value.entries) {
        if (budget.isSpent) {
          masked[truncatedFieldsKey] =
              '$truncatedMarker${value.length - index} more fields)';
          break;
        }
        final key = _textOf(entry.key);
        budget.spend(key.length);
        masked[_maskedKey(key, masked)] = _redactField(
          key,
          entry.value,
          depth + 1,
          budget,
        );
        index++;
      }
      return masked;
    }
    if (value is Iterable) {
      final masked = <Object?>[];
      var index = 0;
      for (final item in value) {
        if (budget.isSpent) {
          masked.add(
            value is List
                ? '$truncatedMarker${value.length - index} more items)'
                : '${truncatedMarker}more items)',
          );
          break;
        }
        masked.add(_redactValue(item, depth + 1, budget));
        index++;
      }
      return masked;
    }
    if (value is DateTime) return value.toIso8601String();
    if (value is Enum) return value.name;
    final Object? json;
    try {
      // The one deliberate dynamic call: any model with a `toJson()`.
      json = (value as dynamic).toJson();
    } on NoSuchMethodError {
      return redactText(_textOf(value));
    } catch (error) {
      // The model's own toJson failed: say so, rather than hide its bug
      // behind its toString (which may print what toJson would mask).
      return '(${value.runtimeType}.toJson failed: ${error.runtimeType})';
    }
    return _redactValue(json, depth + 1, budget);
  }

  /// [key], a field's name, masked when it is data itself (balances by
  /// phone number: `{"+9647701234567": 5}`). Two keys masked alike stay two
  /// fields of [fields]: the second ends with ` (2)`.
  String _maskedKey(String key, Map<String, Object?> fields) {
    // Too short for a phone, a card, an IBAN or a token.
    final masked = key.length < 6 ? key : redactPatterns(key);
    if (masked == key) return key;
    var unique = masked;
    for (var number = 2; fields.containsKey(unique); number++) {
      unique = '$masked ($number)';
    }
    return unique;
  }

  /// [value]'s `toString()`, or a note naming its type when that throws:
  /// [redactValue] never throws for an object that cannot print itself.
  static String _textOf(Object? value) {
    try {
      return '$value';
    } catch (_) {
      return '(${value.runtimeType}.toString failed)';
    }
  }

  /// [text], a string inside a map or list, masked; only its masked start
  /// when it is over [maxTextChars] or over what [budget] has left (a
  /// short one is always kept whole).
  String _redactLeafText(String text, _TextBudget budget) {
    final isTooLong =
        text.length > maxTextChars ||
        (text.length > keptPrefixChars && text.length > budget.remaining);
    final masked = isTooLong ? _truncated(text) : redactText(text);
    budget.spend(masked.length);
    return masked;
  }

  /// [number] masked like text when it is long enough to be a card or
  /// phone number sent as a JSON number (`4111111111111111`); as it is
  /// otherwise (amounts, ids, timestamps). `NaN` and `Infinity` become
  /// text: JSON cannot hold them, and one of them must not fail the export
  /// of every call.
  Object _redactNumber(num number) {
    if (!number.isFinite) return '$number';
    // Only a whole number can be a card or an account. On the web every
    // number is a double too, so this asks for the value, not the type.
    if (number.abs() < 10000000 || number % 1 != 0) return number;
    final text = '${number.toInt()}';
    final masked = redactText(text);
    return masked == text ? number : masked;
  }

  /// The start of a `key: value` or `key=value` pair in free text, the key
  /// optionally quoted: how a `toString()` (freezed, Equatable), a query or
  /// a log line names a field.
  ///
  /// A nested field's name keeps its brackets (`user[password]`, escaped
  /// as `%5B` and `%5D` too).
  ///
  /// A quoted name may have a prefix or a path before it (`"ns2:pin"`,
  /// `"@password"`, `"user.password"`), and a name list indexes after it
  /// (`otp.0`).
  ///
  /// A key is at most 64 characters: a longer run before a `=` is a value
  /// (base64 padding), and matching it as a key would cost time for nothing.
  static final RegExp _keyPattern = RegExp(
    r"""(?:(?<![\w\-])|(?<=\\[nrt])|(?<=%(?:3[Aa]|40|2[EeFf])))"""
    r"""((?:\\{0,15}["'])?)"""
    r"""((?:(?<=["'])[\w\-.:@/#$>]{0,64}[.:@/#$>])?)"""
    r"""([A-Za-z_][\w\-]{0,63}(?:(?:\[|%5[Bb])[\w\-.]{0,63}(?:\]|%5[Dd])){0,8}"""
    r"""(?:\.\d{1,9}){0,8})\1(\s*[:=]\s*)""",
  );

  /// A `,` or `;` that starts the next pair: where an unquoted value ends.
  static final RegExp _nextPairPattern = RegExp(
    r"""[,;]\s*(?:\\{0,15}["'])?[A-Za-z_][\w\-]{0,63}(?:\[[\w\-.]{0,63}\]){0,8}"""
    r"""(?:\\{0,15}["'])?\s*[:=]""",
  );

  /// The same after a header written as text, whose value holds pairs of its
  /// own (`Cookie: a=1; session=…`, `Authorization: Digest username=…, …`):
  /// only the next `name:` ends it.
  static final RegExp _nextHeaderPattern = RegExp(
    r""",\s*(?:\\{0,15}["'])?[A-Za-z_][\w\-]{0,63}(?:\\{0,15}["'])?\s*:""",
  );
  static final RegExp _pairsHeaderPattern = RegExp(
    r'(?:cookie2?|authorization)$',
    caseSensitive: false,
  );

  /// The HTTP status after a route in a log line: `POST /auth/token: 200 OK`.
  static final RegExp _statusPattern = RegExp(r'[1-5]\d\d(?![\w.\-]|\s?\d)');

  /// The route before its last segment: `/auth/`, `https://host/auth/`.
  static final RegExp _routeStartPattern = RegExp(
    r"""(?:^|[\s"'(=\[])(?:[A-Za-z][A-Za-z0-9+.\-]{0,15}:/)?/(?:[^\s"']*/)?$""",
  );
  static final RegExp _cardCodePattern = RegExp(
    r'cv[vc]',
    caseSensitive: false,
  );

  /// Whether [keyMatch] is the end of a route followed by the status of its
  /// answer, which holds no secret. Not a `/cvv: 123`, which is as short.
  static bool _isStatusOfRoute(String text, Match keyMatch) {
    final start = keyMatch.start;
    if (start == 0 || text[start - 1] != '/') return false;
    if (keyMatch.group(4)!.trim() != ':' || keyMatch.group(1)!.isNotEmpty) {
      return false;
    }
    return _statusPattern.matchAsPrefix(text, keyMatch.end) != null &&
        !_cardCodePattern.hasMatch(keyMatch.group(3)!) &&
        _routeStartPattern.hasMatch(
          text.substring(start > 512 ? start - 512 : 0, start),
        );
  }

  /// A name read with the letter of the `\n`, `\r` or `\t` before it.
  static final RegExp _escapedBreakPattern = RegExp(r'^[nrt][A-Za-z_]');

  /// Values that hold no secret whatever their key: `hasToken: false`.
  /// Nor do the words of a validation message (`pin: required`): masked, an
  /// error would not say what is wrong.
  static const Set<String> _plainLiterals = {
    'true', 'false', 'null', '?', //
    'required', 'missing', 'invalid', 'expired', 'empty', 'optional',
  };

  static bool _isPlainLiteral(String value) =>
      value.length <= 8 && _plainLiterals.contains(value.toLowerCase());

  /// An XML element that holds only text (`<ns:password>…</ns:password>`):
  /// its opening tag, its name without the prefix, its text.
  static final RegExp _xmlFieldPattern = RegExp(
    r'(<((?:[A-Za-z_][\w\-.]{0,63}:)?([A-Za-z_][\w\-.]{0,63}))'
    r'(?:\s[^<>]{0,1024})?>)'
    r'(<!\[CDATA\[(?:(?!\]\]>|<!\[CDATA\[)[\s\S])*\]\]>|[^<]+)(?=</\2\s*>)',
  );

  /// The same at the end of a text that was cut inside the value or the
  /// closing tag.
  static final RegExp _cutXmlFieldPattern = RegExp(
    r'(<(?:[A-Za-z_][\w\-.]{0,63}:)?([A-Za-z_][\w\-.]{0,63})'
    r'(?:\s[^<>]{0,1024})?>)'
    r'(?:<!\[CDATA\[(?:(?!\]\]>|<!\[CDATA\[)[\s\S])*'
    r'(?:\]\]>(?:</?[\w:.\-]*)?)?|[^<]+(?:</?[\w:.\-]*)?)$',
  );

  /// [text], the kept start of a longer one, with the value it ends in
  /// masked when that is a secret or personal XML element.
  String _redactCutXmlField(String text) =>
      text.replaceFirstMapped(_cutXmlFieldPattern, (match) {
        final name = match.group(2)!;
        return isSecretKey(name) || isPartialKey(name)
            ? '${match.group(1)}$redacted'
            : match.group(0)!;
      });

  /// [text] with the text of each secret or personal XML element replaced.
  String _mapXmlFields(
    String text,
    String Function(String key, String value, {required bool isSecret}) replace,
  ) => text.contains('</')
      ? text.replaceAllMapped(_xmlFieldPattern, (match) {
          final name = match.group(3)!;
          final isSecret = isSecretKey(name);
          final written = match.group(4)!;
          final value = written.trim();
          if (value.isEmpty ||
              value.startsWith(_redactedOpening) ||
              value.startsWith(maskPrefix) ||
              _isPlainLiteral(value) ||
              !isSecret && !isPartialKey(name)) {
            return match.group(0)!;
          }
          final plain = value.startsWith('<![CDATA[')
              ? value.substring(9, value.length - 3)
              : value;
          final replaced = replace(name, plain, isSecret: isSecret);
          return replaced == plain
              ? match.group(0)!
              : '${match.group(1)}$replaced';
        })
      : text;

  /// An auth scheme before a credential (`Bearer abc`): kept readable.
  static final RegExp _authSchemePattern = RegExp(
    r'(?:Bearer|Basic|Digest|Token)\s+',
  );

  /// [text] with tokens, card numbers, IBANs and phone numbers masked, and
  /// the value of every `key: value` or `key=value` pair and the text of
  /// every XML element whose key is a secret or personal field name.
  ///
  /// The same in what is escaped: a value inside a link or a form
  /// (`redirect=https%3A%2F%2F…token%3Dabc`), and a JSON or HTML text kept
  /// as text (`\u0022pin\u0022`, `&lt;pin&gt;`).
  String redactText(String text) => text.isEmpty ? text : _redactText(text, 0);

  /// How many times a value may be encoded over (a link in a link in a
  /// link).
  static const int _maxEncodings = 3;

  String _redactText(String text, int encodings) {
    var masked = _redactWritten(text);
    final plain = debugWithoutHidingEscapes(masked);
    if (plain != masked) {
      final maskedPlain = _redactWritten(plain);
      // Kept as it was written when there is nothing more to mask.
      if (maskedPlain != plain) masked = maskedPlain;
    }
    if (encodings == _maxEncodings || !masked.contains('%')) return masked;
    return debugMaskEncodedValues(
      masked,
      (decoded) => _redactText(decoded, encodings + 1),
    );
  }

  /// [text] masked as it is written, no escape read.
  String _redactWritten(String text) =>
      redactPatterns(mapSensitiveFields(text, _maskedField));

  static String _maskedField(
    String key,
    String value, {
    required bool isSecret,
  }) => isSecret ? redacted : maskPersonalField(key, value);

  /// [text] with the value of every secret or personal field in it (a
  /// `key: value` or `key=value` pair, an XML element) replaced by what
  /// [replace] gives; values already masked, flags and `null` are kept.
  @internal
  String mapSensitiveFields(
    String text,
    String Function(String key, String value, {required bool isSecret}) replace,
  ) => _mapKeyValuePairs(_mapXmlFields(text, replace), replace);

  /// [text] a person typed, with what was pasted into it masked as
  /// [redactText] does: links, JSON, headers, XML and `key=value` pairs. The
  /// person's own sentences are masked as [redactPatterns] does, so
  /// `wrong pin: app froze` keeps what happened.
  @internal
  String redactProse(String text) {
    final jsonStart = text.indexOf('{');
    final jsonEnd = text.lastIndexOf('}') + 1;
    if (jsonStart < 0 || jsonEnd <= jsonStart) return _redactPasted(text);
    return '${_redactPasted(text.substring(0, jsonStart))}'
        '${redactText(text.substring(jsonStart, jsonEnd))}'
        '${_redactPasted(text.substring(jsonEnd))}';
  }

  String _redactPasted(String text) => redactPatterns(
    text.replaceAllMapped(
      _pastedPattern,
      (match) => redactText(match.group(0)!),
    ),
  );

  static final RegExp _pastedPattern = RegExp(
    [
      // A link.
      r'''[a-z][\w+.\-]{0,20}://\S+''',
      // `-H "X-Api-Key: abc"`, then `"password": "abc"` without its braces.
      r'''(?<=["'])[a-z][\w\-]{0,63}:[^"'\n]+(?=["'])''',
      r'''["'][\w.\-\[\]]{1,64}["']\s?:[^\n]+''',
      // A header on its own.
      r'''\b(?:cookie|authorization|[a-z]\w{0,30}(?:-\w{1,30}){1,6}):[^\n]+''',
      // An XML element.
      r'''<[\w:.\-]{1,64}(?:\s[^<>]{0,200})?>[^<]{0,2000}</[\w:.\-]{1,64}>''',
      // `token=abc`, `token = abc`, and an encoded value.
      r'''[^\s=]{1,64} ?= ?\S+''',
      r'''[^\s%]{0,64}%[0-9a-f]{2}\S*''',
    ].join('|'),
    caseSensitive: false,
  );

  /// [text] with tokens, card numbers, IBANs and phone numbers masked, but
  /// `key: value` pairs left as written: for prose a person typed (a bug
  /// description), where `wrong pin: app froze` names no secret.
  String redactPatterns(String text) {
    if (text.isEmpty) return text;
    if (_easternDigitPattern.hasMatch(text)) {
      // A number typed with an Arabic keyboard: masked as the same number in
      // 0 to 9, and left as typed when it is nothing to mask.
      return _redactWesternPatterns(
        text.replaceAllMapped(_easternNumberPattern, (match) {
          final typed = match.group(0)!;
          if (!_easternDigitPattern.hasMatch(typed)) return typed;
          final digits = westernDigits(typed);
          final masked = _redactWesternPatterns(digits);
          return masked == digits ? typed : masked;
        }),
      );
    }
    return _redactWesternPatterns(text);
  }

  /// Arabic (`٠` to `٩`) and Persian (`۰` to `۹`) digits.
  static final RegExp _easternDigitPattern = RegExp(
    r'[\u0660-\u0669\u06F0-\u06F9]',
  );

  /// A number that may hold them, with what may group its digits.
  static final RegExp _easternNumberPattern = RegExp(
    r'\+?[\d\u0660-\u0669\u06F0-\u06F9]'
    r'(?:[ .\-()\u00A0\u2009\u202F]{0,2}[\d\u0660-\u0669\u06F0-\u06F9])*',
  );

  /// [text] with its Arabic and Persian digits written as 0 to 9.
  @internal
  static String westernDigits(String text) => text.replaceAllMapped(
    _easternDigitPattern,
    // The two rows start at U+0660 and U+06F0: the last four bits are the
    // digit.
    (match) => '${match.group(0)!.codeUnitAt(0) & 0xF}',
  );

  String _redactWesternPatterns(String text) {
    var masked = text
        .replaceAllMapped(
          _bearerTokenPattern,
          (match) => '${match.group(1)}$redacted',
        )
        .replaceAll(_jsonWebTokenPattern, redacted)
        .replaceAll(_pushTokenPattern, redacted)
        .replaceAllMapped(_linkPasswordPattern, _maskLinkSecret)
        .replaceAllMapped(_linkTokenPattern, _maskLinkSecret)
        .replaceAllMapped(
          _emailPattern,
          (match) => '$maskPrefix${match.group(1)}${match.group(2)}',
        )
        // IBANs before card numbers: an IBAN holds a long run of digits.
        .replaceAllMapped(_ibanPattern, (match) => _maskIban(match.group(0)!))
        .replaceAllMapped(
          _digitRunPattern,
          (match) => _maskCardsIn(match.group(0)!),
        );
    for (final phonePattern
        in includesAppRules ? _phonePatterns : defaultPhonePatterns) {
      masked = masked.replaceAllMapped(
        phonePattern,
        (match) => maskKeepingTail(_ungrouped(match.group(0)!)),
      );
    }
    return masked;
  }

  /// [text] with the value of every secret or personal `key: value` or
  /// `key=value` pair replaced.
  ///
  /// A quoted value runs to its closing quote (escaped quotes included). An
  /// unquoted one runs to the end of the line, a `&` (the next query
  /// parameter), the bracket that closes the object it sits in, or a `,` or
  /// `;` that starts the next pair; so `password: my secret pass, pin: 12,34)`
  /// is masked whole, spaces and commas included.
  String _mapKeyValuePairs(
    String text,
    String Function(String key, String value, {required bool isSecret}) replace,
  ) {
    final output = StringBuffer();
    var position = 0;
    while (position < text.length) {
      final keyMatch = _keyPattern.allMatches(text, position).firstOrNull;
      if (keyMatch == null) break;
      output.write(text.substring(position, keyMatch.end));
      position = keyMatch.end;
      var key = keyMatch.group(3)!;
      // A prefix belongs to a quoted name only (`"ns2:pin"`), not to one
      // that follows a closing quote (`"a"/token: …`).
      if (keyMatch.group(1)!.isNotEmpty) key = '${keyMatch.group(2)}$key';
      // After an escaped line break (`\npassword: …`) the `n` is not part of
      // the name.
      if (keyMatch.start > 0 &&
          text[keyMatch.start - 1] == r'\' &&
          _escapedBreakPattern.hasMatch(key) &&
          !isSecretKey(key) &&
          !isPartialKey(key)) {
        key = key.substring(1);
      }
      final isSecret = isSecretKey(key);
      if (!isSecret && !isPartialKey(key)) continue;
      if (_isStatusOfRoute(text, keyMatch)) continue;
      final (:prefix, :value, :suffix, :end) = _valueAt(
        text,
        position,
        isHeader:
            keyMatch.group(4)!.contains(':') &&
            _pairsHeaderPattern.hasMatch(key),
      );
      if (value.isEmpty ||
          value.startsWith(_redactedOpening) ||
          value.startsWith(maskPrefix) ||
          _isPlainLiteral(value)) {
        // Masked already, or a flag, null or a word: keep it as it is.
        output.write(text.substring(position, end));
      } else {
        output
          ..write(prefix)
          ..write(replace(key, value, isSecret: isSecret))
          ..write(suffix);
      }
      position = end;
    }
    output.write(text.substring(position));
    return output.toString();
  }

  /// The value that starts at [start]: what is kept before it (an opening
  /// quote, an auth scheme), the value itself, what is kept after it (the
  /// closing quote) and where it ends. With [isHeader], see
  /// [_nextHeaderPattern].
  static ({String prefix, String value, String suffix, int end}) _valueAt(
    String text,
    int start, {
    required bool isHeader,
  }) {
    if (start >= text.length) {
      return (prefix: '', value: '', suffix: '', end: start);
    }
    // A quote inside a JSON text kept as a string is escaped (`\"`, or
    // `\\\"` one level deeper): the value ends at the same one.
    var slashes = 0;
    while (start + slashes < text.length && text[start + slashes] == r'\') {
      slashes++;
    }
    final quoteAt = start + slashes;
    final quote = quoteAt < text.length ? text[quoteAt] : '';
    if (quote == '"' || quote == "'") {
      final opening = text.substring(start, quoteAt + 1);
      var run = 0;
      for (var index = quoteAt + 1; index < text.length; index++) {
        final character = text[index];
        if (character == r'\') {
          run++;
          continue;
        }
        if (character == quote) {
          // Fewer slashes: the string that holds the whole JSON ends here.
          final isOuterQuote = run < slashes;
          // A quote of the value itself has more of them.
          if (isOuterQuote || run % (2 * (slashes + 1)) == slashes) {
            final closing = index - (isOuterQuote ? run : slashes);
            return (
              prefix: opening,
              value: text.substring(quoteAt + 1, closing),
              suffix: isOuterQuote ? '' : opening,
              end: isOuterQuote ? closing : index + 1,
            );
          }
        }
        run = 0;
      }
      return (
        prefix: opening,
        value: text.substring(quoteAt + 1),
        suffix: '',
        end: text.length,
      );
    }
    final scheme = _authSchemePattern.matchAsPrefix(text, start)?.group(0);
    final valueStart = start + (scheme?.length ?? 0);
    var depth = 0;
    var index = valueStart;
    while (index < text.length) {
      final character = text[index];
      if (character == '\n' || character == '\r') break;
      if (character == '&' && !isHeader) break;
      if ('([{'.contains(character)) {
        depth++;
      } else if (')]}'.contains(character)) {
        if (depth == 0) break;
        depth--;
      } else if ((character == ',' || character == ';') &&
          depth == 0 &&
          (isHeader ? _nextHeaderPattern : _nextPairPattern).matchAsPrefix(
                text,
                index,
              ) !=
              null) {
        break;
      }
      index++;
    }
    var end = index;
    while (end > valueStart && text[end - 1].trim().isEmpty) {
      end--;
    }
    return (
      prefix: scheme ?? '',
      value: text.substring(valueStart, end),
      suffix: '',
      end: end,
    );
  }

  /// `****1234` for [value]; a value too short to keep a tail is replaced
  /// whole.
  static String maskKeepingTail(String value) {
    final trimmedValue = value.trim();
    if (trimmedValue.length <= visibleTailLength) return redacted;
    return '$maskPrefix'
        '${trimmedValue.substring(trimmedValue.length - visibleTailLength)}';
  }

  Object? _redactField(
    Object? key,
    Object? value,
    int depth,
    _TextBudget budget,
  ) {
    // A flag (`isMobile: true`, `hasToken: false`) holds no secret.
    if (value == null || value is bool) return value;
    if (value is String && _isPlainLiteral(value)) return value;
    if (isSecretKey(key)) return redacted;
    if (isPartialKey(key)) {
      if (value is String || value is num) {
        return maskPersonalField(key, value.toString());
      }
      return redacted;
    }
    return _redactValue(value, depth, budget);
  }

  static final RegExp _groupSeparatorPattern = RegExp(
    r'[ .\-()\u00A0\u2009\u202F]',
  );

  /// [value] without the spaces, dashes, dots and parentheses that group
  /// its digits.
  static String _ungrouped(String value) =>
      value.replaceAll(_groupSeparatorPattern, '');

  /// [candidate] with its IBAN masked: the longest run of its groups whose
  /// check digits hold (a grouped match may have taken the next word).
  static String _maskIban(String candidate) {
    final groups = candidate.split(' ');
    for (var count = groups.length; count >= 1; count--) {
      final iban = groups.take(count).join(' ');
      if (_ungrouped(iban).length >= 15 && _isValidIban(iban)) {
        final rest = groups.skip(count).join(' ');
        final masked = maskKeepingTail(_ungrouped(iban));
        return rest.isEmpty ? masked : '$masked $rest';
      }
    }
    return candidate;
  }

  /// Whether [candidate] is an IBAN: its ISO 7064 mod 97 check holds.
  static bool _isValidIban(String candidate) {
    final iban = _ungrouped(candidate).toUpperCase();
    final rearranged = iban.substring(4) + iban.substring(0, 4);
    var remainder = 0;
    for (final codeUnit in rearranged.codeUnits) {
      final value = codeUnit >= 0x41 ? codeUnit - 0x41 + 10 : codeUnit - 0x30;
      remainder = (remainder * (value >= 10 ? 100 : 10) + value) % 97;
    }
    return remainder == 1;
  }

  static final RegExp _wordBoundaryPattern = RegExp(
    r'[_\-\s]+|(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])',
  );

  /// Whether [key] ends with one of [suffixes] that starts at a word of the
  /// key (`customerMobile`, `X-Api-Key`), not inside one (`automobile`).
  ///
  /// Linear in the key's length: the key is split and joined once, then
  /// each suffix is one `endsWith` and one look-up of where it starts.
  static bool _endsWithWords(Object? key, Set<String> suffixes) {
    if (suffixes.isEmpty) return false;
    final joinedWords = StringBuffer();
    // Where each word starts in [joinedWords]; the first word too, for a
    // key that is only an ending (`passwd`).
    final wordStarts = <int>{};
    for (final word in key.toString().split(_wordBoundaryPattern)) {
      if (word.isEmpty) continue;
      wordStarts.add(joinedWords.length);
      joinedWords.write(word.toLowerCase());
    }
    final normalizedKey = joinedWords.toString();
    for (final suffix in suffixes) {
      if (wordStarts.contains(normalizedKey.length - suffix.length) &&
          normalizedKey.endsWith(suffix)) {
        return true;
      }
    }
    return false;
  }

  static String _normalizeKey(Object? key) =>
      key.toString().toLowerCase().replaceAll(_keySeparatorPattern, '');

  /// [run] (see [_digitRunPattern]) with each card number in it masked.
  ///
  /// A card starts and ends at whole groups. The longest group sequence is
  /// tried first in any grouping, then the ones grouped as cards are
  /// printed, so `4111111111111111 12/27` is found and a list of short
  /// numbers is not taken for a card.
  static String _maskCardsIn(String run) {
    final groups = _digitGroupPattern.allMatches(run).toList();
    final output = StringBuffer();
    var written = 0;
    var anyGroupingFrom = 0;
    var start = 0;
    while (start < groups.length) {
      final firstDigit = run.codeUnitAt(groups[start].start) - 0x30;
      if (firstDigit < 2 || firstDigit > 6) {
        start++;
        continue;
      }
      final candidates = <String>[];
      var digits = '';
      for (var end = start; end < groups.length; end++) {
        final group = groups[end].group(0)!;
        if (digits.length + group.length > 19) break;
        digits += group;
        candidates.add(digits);
      }
      var cardGroups = 0;
      for (var count = candidates.length; count > 0; count--) {
        if (candidates[count - 1].length < 12) break;
        if (!_isCardNumber(candidates[count - 1])) continue;
        final isLongest = count == candidates.length;
        if (isLongest && start >= anyGroupingFrom ||
            _isPrintedAsCard(groups.sublist(start, start + count))) {
          cardGroups = count;
          break;
        }
      }
      if (cardGroups == 0) {
        if (start >= anyGroupingFrom && digits.length >= 12) {
          anyGroupingFrom = start + candidates.length;
        }
        start++;
        continue;
      }
      output
        ..write(run.substring(written, groups[start].start))
        ..write(maskKeepingTail(candidates[cardGroups - 1]));
      start += cardGroups;
      written = groups[start - 1].end;
    }
    output.write(run.substring(written));
    return output.toString();
  }

  static bool _isPrintedAsCard(List<Match> groups) => _cardGroupingPattern
      .hasMatch(groups.map((group) => group.end - group.start).join(','));

  /// Whether [digits] is masked as a card number: 13 to 19 digits starting
  /// with 2 to 6 (or 12 digits starting with 50 or 56 to 69, Maestro),
  /// whose Luhn check holds, and that are not a timestamp ([_isTimestamp]).
  /// Ids and references of other shapes stay readable, so QA sees the same
  /// kind of id the same way.
  static bool _isCardNumber(String digits) {
    if (digits.length < 12 || digits.length > 19) return false;
    final first = digits.codeUnitAt(0) - 0x30;
    if (first < 2 || first > 6) return false;
    if (digits.length == 12 &&
        !_twelveDigitCardPrefixPattern.hasMatch(digits)) {
      return false;
    }
    if (_isTimestamp(digits)) return false;
    return _passesLuhnCheck(digits);
  }

  /// The clock [_isTimestamp] reads "now" from: `DateTime.now` unless a
  /// test fixes it, as the same Luhn-valid 13, 16 or 19 digits are a
  /// timestamp (kept readable) or a card number (masked) depending on the
  /// date.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// How far from now [_isTimestamp] looks: about 10 years either way.
  static const int _timestampWindowSeconds = 10 * 365 * 24 * 60 * 60;

  /// Whether [digits] reads as a time since the epoch, in milliseconds (13
  /// digits), microseconds (16) or nanoseconds (19), within about 10 years
  /// of now. Such numbers are kept readable even when their Luhn check
  /// holds by chance. A 16-digit Mastercard number (2221 to 2720) is never
  /// one.
  static bool _isTimestamp(String digits) {
    if (digits.length != 13 && digits.length != 16 && digits.length != 19) {
      return false;
    }
    final seconds = int.parse(digits.substring(0, 10));
    final prefix = seconds ~/ 1000000;
    if (digits.length == 16 && prefix >= 2221 && prefix <= 2720) return false;
    final nowSeconds = clock().millisecondsSinceEpoch ~/ 1000;
    return (seconds - nowSeconds).abs() <= _timestampWindowSeconds;
  }

  static bool _passesLuhnCheck(String digits) {
    var sum = 0;
    var shouldDouble = false;
    for (var index = digits.length - 1; index >= 0; index--) {
      var digit = digits.codeUnitAt(index) - 0x30;
      if (shouldDouble) {
        digit *= 2;
        if (digit > 9) digit -= 9;
      }
      sum += digit;
      shouldDouble = !shouldDouble;
    }
    return sum % 10 == 0;
  }
}

/// How much text [SensitiveDataRedactor.redactValue] may still keep.
class _TextBudget {
  _TextBudget(this.remaining);

  int remaining;

  bool get isSpent => remaining <= 0;

  void spend(int characters) {
    remaining -= characters < 1 ? 1 : characters;
  }
}
