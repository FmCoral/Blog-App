import 'dart:convert';

import 'package:blog_app/updates.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts a signed release and rejects tampering or another download origin', () async {
    final algorithm = Ed25519();
    final key = await algorithm.newKeyPair();
    final public = base64Encode((await key.extractPublicKey()).bytes);
    Future<Map<String, dynamic>> signed(String url) async {
      final payload = utf8.encode(
        jsonEncode({
          'version': '1.0.1',
          'code': 2,
          'size': 100,
          'sha256': 'a' * 64,
          'url': url,
        }),
      );
      final signature = await algorithm.sign(payload, keyPair: key);
      return {
        'payload': base64Encode(payload),
        'signature': base64Encode(signature.bytes),
      };
    }

    final good = await signed(
      'https://apk.blog.fmcoral.com/android/releases/1.0.1/blog-app-1.0.1.apk',
    );
    expect((await UpdateService.verify(good, publicKey: public)).code, 2);
    final tampered = Map<String, dynamic>.from(good)
      ..['payload'] = base64Encode(utf8.encode('{}'));
    await expectLater(
      UpdateService.verify(tampered, publicKey: public),
      throwsFormatException,
    );
    await expectLater(
      UpdateService.verify(
        await signed('https://example.com/android/releases/evil.apk'),
        publicKey: public,
      ),
      throwsFormatException,
    );
  });
}
