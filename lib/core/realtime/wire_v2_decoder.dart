import 'dart:convert';
import 'dart:typed_data';

/// Faithful Dart port of Yapin's `?v=2` binary WebSocket wire decoder
/// (MessagePack subset + static string dictionary + 4 custom extension types).
class WireV2Decoder {
  const WireV2Decoder();

  /// Exact 92-entry static dictionary extracted from Yapin's web bundle.
  static const List<String> dictionary = <String>[
    'type',
    'topic',
    'event',
    'payload',
    'operation',
    'table',
    'schema',
    'record',
    'old_record',
    'event_type',
    'id',
    'channel_id',
    'author_id',
    'content',
    'created_at',
    'edited_at',
    'attachment_path',
    'attachment_width',
    'attachment_height',
    'attachment_name',
    'attachment_size',
    'voice_secs',
    'voice_wave',
    'reply_to_id',
    'here_to',
    'pinned_at',
    'pinned_by',
    'embeds',
    'components',
    'suppress_embeds',
    'webhook',
    'system',
    'seq',
    'message_id',
    'user_id',
    'emoji',
    'server_id',
    'updated_at',
    'name',
    'position',
    'everyone',
    'restricted',
    'uid',
    'rows',
    'full',
    'server',
    'channel',
    'members',
    'muted',
    'deafened',
    'sharing',
    'ok',
    'no',
    'retry',
    'topics',
    'ids',
    'error',
    'kind',
    'status',
    'role_id',
    'userId',
    'INSERT',
    'UPDATE',
    'DELETE',
    'public',
    'messages',
    'reactions',
    'message',
    'reaction',
    'typing',
    'presence',
    'read',
    'unread',
    'voice',
    'member',
    'pong',
    'subscribed',
    'online',
    'idle',
    'dnd',
    'off',
    'server_members',
    'member_roles',
    'roles',
    'channels',
    'since',
    'auth',
    'revoked',
    'profiles_changed',
    'nickname',
    'chan',
    'user',
  ];

  static const int maxDepth = 64;

  static Object? decode(Uint8List bytes) {
    final reader = _WireReader(bytes);
    final value = reader.readValue(0);
    if (reader.offset != bytes.length) {
      throw const FormatException('wire: trailing bytes');
    }
    return value;
  }
}

class _WireReader {
  _WireReader(this.bytes)
      : view = ByteData.sublistView(bytes);

  final Uint8List bytes;
  final ByteData view;
  int offset = 0;

  void _ensure(int count) {
    if (count < 0 || offset + count > bytes.length) {
      throw const FormatException('wire: short frame');
    }
  }

  String _readUuid() {
    _ensure(16);
    final buf = StringBuffer();
    for (var i = 0; i < 16; i++) {
      if (i == 4 || i == 6 || i == 8 || i == 10) {
        buf.write('-');
      }
      buf.write(bytes[offset + i].toRadixString(16).padLeft(2, '0'));
    }
    offset += 16;
    return buf.toString();
  }

  String _readDict(int index) {
    if (index < 0 || index >= WireV2Decoder.dictionary.length) {
      throw const FormatException('wire: unknown dict entry');
    }
    return WireV2Decoder.dictionary[index];
  }

  String _readString(int length) {
    _ensure(length);
    final slice = Uint8List.sublistView(bytes, offset, offset + length);
    offset += length;
    return utf8.decode(slice, allowMalformed: true);
  }

  Uint8List _readBin(int length) {
    _ensure(length);
    final slice = Uint8List.sublistView(bytes, offset, offset + length);
    offset += length;
    return Uint8List.fromList(slice);
  }

  int _floorDiv(int a, int b) {
    final q = a ~/ b;
    final r = a - q * b;
    return r < 0 ? q - 1 : q;
  }

  Object? _readExt(int extType, int length) {
    if (extType == 1 && length == 16) {
      return _readUuid();
    }
    if (extType == 2 && length == 9) {
      _ensure(9);
      final microsTotal = view.getInt64(offset);
      final flags = bytes[offset + 8];
      offset += 9;
      return _formatTimestampMicros(microsTotal, flags);
    }
    if (extType == 3 && length == 1) {
      _ensure(1);
      return _readDict(bytes[offset++]);
    }
    if (extType == 4 && length == 17) {
      _ensure(1);
      final prefix = _readDict(bytes[offset++]);
      return '$prefix:${_readUuid()}';
    }
    throw FormatException('wire: unknown ext ($extType, len=$length)');
  }

  String _formatTimestampMicros(int microsTotal, int flags) {
    final totalSeconds = _floorDiv(microsTotal, 1000000);
    final micros = microsTotal - totalSeconds * 1000000;
    final days = _floorDiv(totalSeconds, 86400);
    final secsOfDay = totalSeconds - days * 86400;

    // Howard Hinnant civil_from_days algorithm (exact match to Yapin' JS).
    final z = days + 719468;
    final era = (z >= 0 ? z : z - 146096) ~/ 146097;
    final doe = z - era * 146097;
    final yoe =
        (doe - doe ~/ 1460 + doe ~/ 36524 - doe ~/ 146096) ~/ 365;
    final doy = doe - (365 * yoe + yoe ~/ 4 - yoe ~/ 100);
    final mp = (5 * doy + 2) ~/ 153;
    final day = doy - (153 * mp + 2) ~/ 5 + 1;
    final month = mp < 10 ? mp + 3 : mp - 9;
    final year = yoe + era * 400 + (month <= 2 ? 1 : 0);

    final hour = secsOfDay ~/ 3600;
    final minute = (secsOfDay % 3600) ~/ 60;
    final second = secsOfDay % 60;

    final precision = flags & 7;
    final useZ = (flags & 8) != 0;
    final frac = precision > 0
        ? '.${micros.toString().padLeft(6, '0').substring(0, precision > 6 ? 6 : precision)}'
        : '';
    final tz = useZ ? 'Z' : '+00:00';

    final yStr = year.toString().padLeft(4, '0');
    final mStr = month.toString().padLeft(2, '0');
    final dStr = day.toString().padLeft(2, '0');
    final hStr = hour.toString().padLeft(2, '0');
    final minStr = minute.toString().padLeft(2, '0');
    final sStr = second.toString().padLeft(2, '0');
    return '$yStr-$mStr-${dStr}T$hStr:$minStr:$sStr$frac$tz';
  }

  List<Object?> _readArray(int length, int depth) {
    if (length < 0 || length > bytes.length - offset) {
      throw const FormatException('wire: collection length exceeds frame');
    }
    final result = List<Object?>.filled(length, null);
    for (var i = 0; i < length; i++) {
      result[i] = readValue(depth);
    }
    return result;
  }

  Map<String, Object?> _readMap(int length, int depth) {
    if (length < 0 || length > (bytes.length - offset) ~/ 2) {
      throw const FormatException('wire: collection length exceeds frame');
    }
    final map = <String, Object?>{};
    for (var i = 0; i < length; i++) {
      final rawKey = readValue(depth);
      final key = rawKey is int ? _readDict(rawKey) : rawKey;
      if (key is! String) {
        throw const FormatException('wire: bad key');
      }
      map[key] = readValue(depth);
    }
    return map;
  }

  Object? readValue(int depth) {
    if (depth > WireV2Decoder.maxDepth) {
      throw const FormatException('wire: too deep');
    }
    _ensure(1);
    final b = bytes[offset++];
    if (b < 0x80) return b;
    if (b < 0x90) return _readMap(b & 0x0f, depth + 1);
    if (b < 0xa0) return _readArray(b & 0x0f, depth + 1);
    if (b < 0xc0) return _readString(b & 0x1f);
    if (b >= 0xe0) return b - 256;

    switch (b) {
      case 0xc0:
        return null;
      case 0xc2:
        return false;
      case 0xc3:
        return true;
      case 0xc4:
        _ensure(1);
        return _readBin(bytes[offset++]);
      case 0xc5:
        _ensure(2);
        final len = view.getUint16(offset);
        offset += 2;
        return _readBin(len);
      case 0xc6:
        _ensure(4);
        final len = view.getUint32(offset);
        offset += 4;
        return _readBin(len);
      case 0xca:
        _ensure(4);
        final v = view.getFloat32(offset);
        offset += 4;
        return v;
      case 0xcb:
        _ensure(8);
        final v = view.getFloat64(offset);
        offset += 8;
        return v;
      case 0xcc:
        _ensure(1);
        return bytes[offset++];
      case 0xcd:
        _ensure(2);
        final v = view.getUint16(offset);
        offset += 2;
        return v;
      case 0xce:
        _ensure(4);
        final v = view.getUint32(offset);
        offset += 4;
        return v;
      case 0xcf:
        _ensure(8);
        final v = view.getUint64(offset);
        offset += 8;
        return v;
      case 0xd0:
        _ensure(1);
        return view.getInt8(offset++);
      case 0xd1:
        _ensure(2);
        final v = view.getInt16(offset);
        offset += 2;
        return v;
      case 0xd2:
        _ensure(4);
        final v = view.getInt32(offset);
        offset += 4;
        return v;
      case 0xd3:
        _ensure(8);
        final v = view.getInt64(offset);
        offset += 8;
        return v;
      case 0xd9:
        _ensure(1);
        return _readString(bytes[offset++]);
      case 0xda:
        _ensure(2);
        final len = view.getUint16(offset);
        offset += 2;
        return _readString(len);
      case 0xdb:
        _ensure(4);
        final len = view.getUint32(offset);
        offset += 4;
        return _readString(len);
      case 0xdc:
        _ensure(2);
        final len = view.getUint16(offset);
        offset += 2;
        return _readArray(len, depth + 1);
      case 0xdd:
        _ensure(4);
        final len = view.getUint32(offset);
        offset += 4;
        return _readArray(len, depth + 1);
      case 0xde:
        _ensure(2);
        final len = view.getUint16(offset);
        offset += 2;
        return _readMap(len, depth + 1);
      case 0xdf:
        _ensure(4);
        final len = view.getUint32(offset);
        offset += 4;
        return _readMap(len, depth + 1);
      case 0xd4:
        _ensure(1);
        return _readExt(bytes[offset++], 1);
      case 0xd5:
        _ensure(1);
        return _readExt(bytes[offset++], 2);
      case 0xd6:
        _ensure(1);
        return _readExt(bytes[offset++], 4);
      case 0xd7:
        _ensure(1);
        return _readExt(bytes[offset++], 8);
      case 0xd8:
        _ensure(1);
        return _readExt(bytes[offset++], 16);
      case 0xc7:
        _ensure(2);
        final len = bytes[offset++];
        final extType = bytes[offset++];
        return _readExt(extType, len);
      case 0xc8:
        _ensure(3);
        final len = view.getUint16(offset);
        offset += 2;
        final extType = bytes[offset++];
        return _readExt(extType, len);
      case 0xc9:
        _ensure(5);
        final len = view.getUint32(offset);
        offset += 4;
        final extType = bytes[offset++];
        return _readExt(extType, len);
      default:
        throw FormatException(
          'wire: unsupported byte 0x${b.toRadixString(16)}',
        );
    }
  }
}
