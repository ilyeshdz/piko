import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/realtime/wire_v2_decoder.dart';

Uint8List _bytes(List<int> list) => Uint8List.fromList(list);

List<int> _uuidBytes(String uuid) {
  final hex = uuid.replaceAll('-', '');
  return List<int>.generate(
    16,
    (i) => int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16),
  );
}

List<int> _encodeTimestampExt(int microsSinceEpoch, int flags) {
  final data = ByteData(9);
  final hi = microsSinceEpoch ~/ 0x100000000;
  final lo = microsSinceEpoch & 0xffffffff;
  data.setUint32(0, hi);
  data.setUint32(4, lo);
  data.setUint8(8, flags);
  return <int>[0xc7, 9, 2, ...data.buffer.asUint8List()];
}

void main() {
  group('WireV2Decoder primitives', () {
    test('decodes fixint, negint, bool, nil, uint, int, float64', () {
      expect(WireV2Decoder.decode(_bytes(<int>[0x00])), 0);
      expect(WireV2Decoder.decode(_bytes(<int>[0x7f])), 127);
      expect(WireV2Decoder.decode(_bytes(<int>[0xff])), -1);
      expect(WireV2Decoder.decode(_bytes(<int>[0xe0])), -32);
      expect(WireV2Decoder.decode(_bytes(<int>[0xc0])), isNull);
      expect(WireV2Decoder.decode(_bytes(<int>[0xc2])), isFalse);
      expect(WireV2Decoder.decode(_bytes(<int>[0xc3])), isTrue);
      expect(WireV2Decoder.decode(_bytes(<int>[0xcc, 200])), 200);
      expect(WireV2Decoder.decode(_bytes(<int>[0xcd, 0x01, 0x02])), 258);
      expect(
        WireV2Decoder.decode(_bytes(<int>[0xce, 0x00, 0x01, 0x00, 0x00])),
        65536,
      );
      expect(WireV2Decoder.decode(_bytes(<int>[0xd0, 0x80])), -128);
      expect(WireV2Decoder.decode(_bytes(<int>[0xd1, 0xff, 0x00])), -256);
      expect(
        WireV2Decoder.decode(_bytes(<int>[0xd2, 0xff, 0xff, 0xfe, 0x00])),
        -512,
      );

      final f64 = ByteData(8)..setFloat64(0, 3.5);
      expect(
        WireV2Decoder.decode(_bytes(<int>[0xcb, ...f64.buffer.asUint8List()])),
        3.5,
      );
    });

    test('decodes fixstr, str8, str16, array16, map16', () {
      final hi = utf8.encode('hello');
      expect(
        WireV2Decoder.decode(_bytes(<int>[0xa0 | hi.length, ...hi])),
        'hello',
      );

      final s8 = utf8.encode('yapin' * 10);
      expect(
        WireV2Decoder.decode(_bytes(<int>[0xd9, s8.length, ...s8])),
        'yapin' * 10,
      );

      final s16 = utf8.encode('x' * 300);
      expect(
        WireV2Decoder.decode(
          _bytes(<int>[
            0xda,
            (s16.length >> 8) & 0xff,
            s16.length & 0xff,
            ...s16,
          ]),
        ),
        'x' * 300,
      );

      // array16 of length 2 containing [1, 2]
      expect(
        WireV2Decoder.decode(_bytes(<int>[0xdc, 0x00, 0x02, 0x01, 0x02])),
        <Object?>[1, 2],
      );

      // map16 of length 1 with integer dict key 0 ("type") -> 1
      expect(
        WireV2Decoder.decode(_bytes(<int>[0xde, 0x00, 0x01, 0x00, 0x01])),
        <String, Object?>{'type': 1},
      );
    });
  });

  group('WireV2Decoder dictionary & extensions', () {
    test('dictionary covers expected Yapin protocol keys', () {
      expect(WireV2Decoder.dictionary.length, 92);
      expect(WireV2Decoder.dictionary.first, 'type');
      expect(WireV2Decoder.dictionary.last, 'user');
    });

    test(
      'decodes ext 1 (UUID), ext 3 (dict string), ext 4 (prefixed UUID)',
      () {
        const uuid = '12345678-90ab-cdef-1234-567890abcdef';
        expect(
          WireV2Decoder.decode(_bytes(<int>[0xd8, 1, ..._uuidBytes(uuid)])),
          uuid,
        );

        // ext 3 fixext1: index 61 -> "INSERT"
        expect(WireV2Decoder.decode(_bytes(<int>[0xd4, 3, 61])), 'INSERT');

        // ext 4 ext8(17): index 90 ("chan") + uuid -> "chan:<uuid>"
        expect(
          WireV2Decoder.decode(
            _bytes(<int>[0xc7, 17, 4, 90, ..._uuidBytes(uuid)]),
          ),
          'chan:$uuid',
        );
      },
    );

    test(
      'decodes ext 2 microsecond UTC timestamps with precision and tz flags',
      () {
        // 2026-12-29T05:10:04.123456Z
        final dt = DateTime.utc(2026, 12, 29, 5, 10, 4, 123, 456);
        final micros = dt.microsecondsSinceEpoch;

        expect(
          WireV2Decoder.decode(_bytes(_encodeTimestampExt(micros, 8 | 6))),
          '2026-12-29T05:10:04.123456Z',
        );
        expect(
          WireV2Decoder.decode(_bytes(_encodeTimestampExt(micros, 8 | 3))),
          '2026-12-29T05:10:04.123Z',
        );
        expect(
          WireV2Decoder.decode(_bytes(_encodeTimestampExt(micros, 0))),
          '2026-12-29T05:10:04+00:00',
        );
      },
    );

    test('decodes realistic nested Yapin event frame', () {
      const msgId = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
      const chanId = '11111111-2222-4333-8444-555555555555';
      final content = utf8.encode('hi');
      final frame = _bytes(<int>[
        0x84, // fixmap(4)
        0, 0xd4, 3, 2, // "type": "event"
        1, 0xc7, 17, 4, 90, ..._uuidBytes(chanId), // "topic": "chan:<chanId>"
        2, 0xd4, 3, 67, // "event": "message"
        3, 0x82, // "payload": fixmap(2)
        4, 0xd4, 3, 61, // "operation": "INSERT"
        7, 0x83, // "record": fixmap(3)
        10, 0xd8, 1, ..._uuidBytes(msgId), // "id": msgId
        11, 0xd8, 1, ..._uuidBytes(chanId), // "channel_id": chanId
        13, 0xa0 | content.length, ...content, // "content": "hi"
      ]);

      final decoded = WireV2Decoder.decode(frame) as Map<String, Object?>;
      expect(decoded['type'], 'event');
      expect(decoded['topic'], 'chan:$chanId');
      expect(decoded['event'], 'message');
      final payload = decoded['payload']! as Map<String, Object?>;
      expect(payload['operation'], 'INSERT');
      final record = payload['record']! as Map<String, Object?>;
      expect(record['id'], msgId);
      expect(record['content'], 'hi');
    });
  });

  group('WireV2Decoder errors', () {
    test('rejects short frames, trailing bytes, unknown ext, unknown dict, depth > 64', () {
      expect(
        () => WireV2Decoder.decode(_bytes(<int>[])),
        throwsFormatException,
      );
      expect(
        () => WireV2Decoder.decode(_bytes(<int>[0x01, 0x02])),
        throwsFormatException,
      );
      expect(
        () => WireV2Decoder.decode(_bytes(<int>[0xd4, 99, 0])),
        throwsFormatException,
      );
      expect(
        () => WireV2Decoder.decode(_bytes(<int>[0xd4, 3, 200])),
        throwsFormatException,
      );
      expect(
        () => WireV2Decoder.decode(_bytes(<int>[0xc1])),
        throwsFormatException,
      );
      // 66 nested fixarray(1) headers
      final tooDeep = List<int>.filled(66, 0x91, growable: true)..add(0x00);
      expect(
        () => WireV2Decoder.decode(_bytes(tooDeep)),
        throwsFormatException,
      );
      // Malicious array32 claiming 1,000,000,000 elements with 0 bytes left
      expect(
        () => WireV2Decoder.decode(_bytes(<int>[0xdd, 0x3b, 0x9a, 0xca, 0x00])),
        throwsFormatException,
      );
      // Malicious map32 claiming 1,000,000,000 entries with 0 bytes left
      expect(
        () => WireV2Decoder.decode(_bytes(<int>[0xdf, 0x3b, 0x9a, 0xca, 0x00])),
        throwsFormatException,
      );
    });

    test('decodes float32, uint64, int64, and bin8', () {
      final f32 = ByteData(4)..setFloat32(0, 1.5);
      expect(
        WireV2Decoder.decode(_bytes(<int>[0xca, ...f32.buffer.asUint8List()])),
        1.5,
      );

      final u64 = ByteData(8)..setUint64(0, 123456789012345);
      expect(
        WireV2Decoder.decode(_bytes(<int>[0xcf, ...u64.buffer.asUint8List()])),
        123456789012345,
      );

      final i64 = ByteData(8)..setInt64(0, -123456789012345);
      expect(
        WireV2Decoder.decode(_bytes(<int>[0xd3, ...i64.buffer.asUint8List()])),
        -123456789012345,
      );

      expect(
        WireV2Decoder.decode(_bytes(<int>[0xc4, 3, 1, 2, 3])),
        Uint8List.fromList(<int>[1, 2, 3]),
      );
    });
  });
}
