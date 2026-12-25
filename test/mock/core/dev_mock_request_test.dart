import 'dart:convert';

import 'package:devscope/dev_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DevMockRequest multipart(String body, {String type = 'boundary=AbC'}) =>
      DevMockRequest(
        method: 'POST',
        path: '/upload',
        headers: {'Content-Type': 'multipart/form-data; $type'},
        bodyBytes: utf8.encode(body),
      );

  const body =
      '--AbC\r\n'
      'Content-Disposition: form-data; name="otp"\r\n\r\n'
      '000000\r\n'
      '--AbC\r\n'
      'content-type: text/plain; charset=utf-8\r\n'
      'content-disposition: form-data; name="note"\r\n\r\n'
      'مرحبا\r\nline two\r\n'
      '--AbC\r\n'
      'Content-Disposition: form-data; name="photo"; filename="a.png"\r\n'
      'Content-Type: image/png\r\n\r\n'
      'PNG\r\n'
      '--AbC--\r\n';

  group('DevMockRequest reads form-urlencoded data', () {
    for (final (text, value) in <(String, Map<String, Object?>)>[
      ('a=1&b=x+y', {'a': '1', 'b': 'x y'}),
      (
        'a=1&a=2',
        {
          'a': ['1', '2'],
        },
      ),
      ('a=%zz&b=2', {'a': '%zz', 'b': '2'}),
      ('a=1&b=%', {'a': '1', 'b': '%'}),
      ('a=%E9&b=2', {'a': 'é', 'b': '2'}),
      ('a&=3', {'a': ''}),
    ]) {
      test('should read $text', () {
        final request = DevMockRequest(
          method: 'POST',
          path: '/form',
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: text,
        );

        expect(request.decodedBody.value, value);
      });
    }
  });

  group('DevMockRequest reads multipart form data', () {
    test('should give a repeated field as a list', () {
      const part = 'Content-Disposition: form-data; name="tag"\r\n\r\n';

      expect(
        multipart(
          '--AbC\r\n${part}a\r\n--AbC\r\n${part}b\r\n--AbC--\r\n',
        ).decodedBody.value,
        {
          'tag': ['a', 'b'],
        },
      );
    });

    test('should give the text fields and leave out files', () {
      expect(multipart(body).decodedBody.value, {
        'otp': '000000',
        'note': 'مرحبا\r\nline two',
      });
    });

    test('should read a quoted boundary', () {
      final request = multipart(body, type: 'boundary="AbC"; charset=utf-8');

      expect((request.decodedBody.value! as Map)['otp'], '000000');
    });

    test('should not decode a body without its boundary', () {
      expect(multipart(body, type: 'charset=utf-8').decodedBody.found, isFalse);
    });
  });
}
