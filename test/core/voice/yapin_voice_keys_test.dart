import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/voice/yapin_voice_keys.dart';

void main() {
  test('participant envelopes authenticate sender, recipient and key slot', () {
    final alice = YapinVoiceKeys();
    final bob = YapinVoiceKeys();
    final key = YapinVoiceKeys.randomBytes(YapinVoiceKeys.keyLength);
    final data = alice.wrap(
      key: key,
      index: 4,
      from: 'alice',
      to: 'bob',
      peerKey: bob.publicKey,
      resend: true,
    );

    final envelope = bob.unwrap(
      data,
      from: 'alice',
      to: 'bob',
      advertisedKey: alice.publicKey,
    );
    expect(envelope.key, key);
    expect(envelope.index, 4);
    expect(envelope.resend, isTrue);
    expect(envelope.peerKey, alice.publicKey);
    expect(
      () => bob.unwrap(
        data,
        from: 'mallory',
        to: 'bob',
        advertisedKey: alice.publicKey,
      ),
      throwsA(isA<Exception>()),
    );

    final tampered = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
    tampered['i'] = 5;
    expect(
      () => bob.unwrap(
        utf8.encode(jsonEncode(tampered)),
        from: 'alice',
        to: 'bob',
        advertisedKey: alice.publicKey,
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('rejects a public key that disagrees with participant attributes', () {
    final alice = YapinVoiceKeys();
    final bob = YapinVoiceKeys();
    final mallory = YapinVoiceKeys();
    final data = alice.wrap(
      key: YapinVoiceKeys.randomBytes(YapinVoiceKeys.keyLength),
      index: 0,
      from: 'alice',
      to: 'bob',
      peerKey: bob.publicKey,
    );
    expect(
      () => bob.unwrap(
        data,
        from: 'alice',
        to: 'bob',
        advertisedKey: mallory.publicKey,
      ),
      throwsFormatException,
    );
  });

  test('rejects uncompressed points outside P-256', () {
    final alice = YapinVoiceKeys();
    final invalid = Uint8List(65)..[0] = 4;
    expect(
      () => alice.wrap(
        key: Uint8List(32),
        index: 0,
        from: 'alice',
        to: 'bob',
        peerKey: base64Encode(invalid),
      ),
      throwsFormatException,
    );
  });
}
