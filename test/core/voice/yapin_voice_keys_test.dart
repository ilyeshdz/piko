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

  test('background key work preserves wire compatibility', () async {
    final workerPeer = await YapinVoiceKeys.generate();
    final foregroundPeer = YapinVoiceKeys();
    final key = YapinVoiceKeys.randomBytes(YapinVoiceKeys.keyLength);
    final backgroundPacket = await workerPeer.wrapInBackground(
      key: key,
      index: 3,
      from: 'worker',
      to: 'foreground',
      peerKey: foregroundPeer.publicKey,
      resend: false,
    );
    expect(
      foregroundPeer
          .unwrap(
            backgroundPacket,
            from: 'worker',
            to: 'foreground',
            advertisedKey: workerPeer.publicKey,
          )
          .key,
      key,
    );

    final foregroundPacket = foregroundPeer.wrap(
      key: key,
      index: 7,
      from: 'foreground',
      to: 'worker',
      peerKey: workerPeer.publicKey,
    );
    expect(
      (await workerPeer.unwrapInBackground(
        foregroundPacket,
        from: 'foreground',
        to: 'worker',
        advertisedKey: foregroundPeer.publicKey,
      )).index,
      7,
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
