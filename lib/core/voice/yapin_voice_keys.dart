import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Yapin's participant key envelope carried on the LiveKit data channel.
class YapinVoiceKeys {
  YapinVoiceKeys() {
    final random = FortunaRandom()..seed(KeyParameter(randomBytes(32)));
    final generator = ECKeyGenerator()
      ..init(ParametersWithRandom(ECKeyGeneratorParameters(_curve), random));
    final pair = generator.generateKeyPair();
    _privateKey = pair.privateKey;
    publicKey = base64Encode(pair.publicKey.Q!.getEncoded(false));
  }

  static const topic = 'yapper-e2ee';
  static const slotCount = 16;
  static const keyLength = 32;
  static final _curve = ECDomainParameters('prime256v1');

  late final ECPrivateKey _privateKey;
  late final String publicKey;

  static Uint8List randomBytes(int length) {
    final secure = Random.secure();
    return Uint8List.fromList(
      List.generate(length, (_) => secure.nextInt(256)),
    );
  }

  static Future<YapinVoiceKeys> generate() => Isolate.run(YapinVoiceKeys.new);

  Future<Uint8List> wrapInBackground({
    required Uint8List key,
    required int index,
    required String from,
    required String to,
    required String peerKey,
    required bool resend,
  }) => Isolate.run(
    () => wrap(
      key: key,
      index: index,
      from: from,
      to: to,
      peerKey: peerKey,
      resend: resend,
    ),
  );

  Future<({int index, Uint8List key, String peerKey, bool resend})>
  unwrapInBackground(
    List<int> data, {
    required String from,
    required String to,
    required String? advertisedKey,
  }) => Isolate.run(
    () => unwrap(data, from: from, to: to, advertisedKey: advertisedKey),
  );

  Uint8List wrap({
    required Uint8List key,
    required int index,
    required String from,
    required String to,
    required String peerKey,
    bool resend = false,
  }) {
    final iv = randomBytes(12);
    final ciphertext = _cipher(true, peerKey, iv, from, to, index).process(key);
    return Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'i': index,
          'iv': base64Encode(iv),
          'ct': base64Encode(ciphertext),
          'k': publicKey,
          if (resend) 'r': 1,
        }),
      ),
    );
  }

  ({int index, Uint8List key, String peerKey, bool resend}) unwrap(
    List<int> data, {
    required String from,
    required String to,
    required String? advertisedKey,
  }) {
    final envelope = jsonDecode(utf8.decode(data));
    if (envelope is! Map<String, dynamic>) {
      throw const FormatException('Invalid voice key envelope');
    }
    final index = envelope['i'];
    final embeddedKey = envelope['k'];
    final peerKey = advertisedKey ?? embeddedKey;
    if (index is! int ||
        index < 0 ||
        index >= slotCount ||
        peerKey is! String ||
        (embeddedKey is String && embeddedKey != peerKey)) {
      throw const FormatException('Invalid voice key identity');
    }
    final iv = base64Decode(envelope['iv'] as String);
    final ciphertext = base64Decode(envelope['ct'] as String);
    if (iv.length != 12 || ciphertext.length != keyLength + 16) {
      throw const FormatException('Invalid voice key size');
    }
    final key = _cipher(
      false,
      peerKey,
      iv,
      from,
      to,
      index,
    ).process(ciphertext);
    return (
      index: index,
      key: key,
      peerKey: peerKey,
      resend: envelope['r'] == 1,
    );
  }

  GCMBlockCipher _cipher(
    bool encrypt,
    String peerKey,
    Uint8List iv,
    String from,
    String to,
    int index,
  ) {
    final encoded = base64Decode(peerKey);
    if (encoded.length != 65 || encoded.first != 4) {
      throw const FormatException('Invalid voice public key');
    }
    final point = _curve.curve.decodePoint(encoded);
    if (point == null || point.isInfinity) {
      throw const FormatException('Invalid voice public key');
    }
    final x = point.x!;
    final y = point.y!;
    final curve = _curve.curve;
    if (y.square().toBigInteger() !=
        (x.square() * x + curve.a! * x + curve.b!).toBigInteger()) {
      throw const FormatException('Voice public key is not on P-256');
    }
    final agreement = ECDHBasicAgreement()..init(_privateKey);
    final secret = agreement.calculateAgreement(ECPublicKey(point, _curve));
    final sharedKey = Uint8List(keyLength);
    var coordinate = secret;
    for (var i = sharedKey.length - 1; i >= 0; i--) {
      sharedKey[i] = coordinate.toUnsigned(8).toInt();
      coordinate >>= 8;
    }
    return GCMBlockCipher(AESEngine())..init(
      encrypt,
      AEADParameters(
        KeyParameter(sharedKey),
        128,
        iv,
        Uint8List.fromList(utf8.encode('$from|$to|$index')),
      ),
    );
  }
}
