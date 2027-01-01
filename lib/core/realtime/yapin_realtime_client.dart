import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/yapin_endpoints.dart';
import 'realtime_models.dart';
import 'wire_v2_decoder.dart';

typedef WebSocketConnector = WebSocketChannel Function(Uri uri);

/// Client for Yapin's custom real-time WebSocket gateway
/// (`wss://rt.yapper.website/ws`).
///
/// Supports both plain JSON frames and `?v=2` binary frames decoded through
/// [WireV2Decoder].
class YapinRealtimeClient {
  YapinRealtimeClient({
    this.url = YapinEndpoints.realtimeUrl,
    this.useBinaryV2 = false,
    this.pingInterval = const Duration(seconds: 25),
    this.deadTimeout = const Duration(seconds: 75),
    this.authTimeout = const Duration(seconds: 10),
    this.retrySubscribeDelay = const Duration(seconds: 2),
    WebSocketConnector? connector,
    DateTime Function()? clock,
  }) : _connector = connector ?? WebSocketChannel.connect,
       _clock = clock ?? DateTime.now;

  final String url;
  final bool useBinaryV2;
  final Duration pingInterval;
  final Duration deadTimeout;
  final Duration authTimeout;
  final Duration retrySubscribeDelay;
  final WebSocketConnector _connector;
  final DateTime Function() _clock;

  final StreamController<RealtimeConnectionState> _connController =
      StreamController<RealtimeConnectionState>.broadcast();
  final StreamController<RealtimeEvent> _eventController =
      StreamController<RealtimeEvent>.broadcast();

  Stream<RealtimeConnectionState> get connectionStates =>
      _connController.stream;
  Stream<RealtimeEvent> get events => _eventController.stream;

  RealtimeConnectionState _state = RealtimeConnectionState.disconnected;
  RealtimeConnectionState get state => _state;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  Timer? _authTimer;
  Timer? _retrySubTimer;

  String? _accessToken;
  bool _stopped = true;
  bool _disposed = false;
  bool _authenticated = false;
  bool _authRejected = false;
  DateTime _lastHeard = DateTime.fromMillisecondsSinceEpoch(0);
  int _reconnectAttempts = 0;

  Set<String> _wantedTopics = <String>{};
  final Set<String> _subscribedTopics = <String>{};
  final Set<String> _pendingRetryTopics = <String>{};
  Set<String> _capabilities = <String>{};

  Set<String> get capabilities => Set<String>.unmodifiable(_capabilities);
  Set<String> get subscribedTopics =>
      Set<String>.unmodifiable(_subscribedTopics);

  Future<void> connect(String accessToken) async {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _accessToken = accessToken;
    _stopped = false;
    _authRejected = false;
    _reconnectAttempts = 0;
    await _openSocket(isReconnect: false);
  }

  Future<void> _openSocket({required bool isReconnect}) async {
    if (_stopped || _disposed) return;
    final token = _accessToken;
    if (token == null || token.isEmpty) return;

    _cleanupSocket();
    _setState(
      isReconnect
          ? RealtimeConnectionState.reconnecting
          : RealtimeConnectionState.connecting,
    );

    final baseUri = Uri.parse(url);
    final targetUri = useBinaryV2
        ? baseUri.replace(
            queryParameters: <String, String>{
              ...baseUri.queryParameters,
              'v': '2',
            },
          )
        : baseUri;

    late final WebSocketChannel channel;
    try {
      channel = _connector(targetUri);
    } on Object {
      _scheduleReconnect();
      return;
    }

    _channel = channel;
    _authenticated = false;
    _lastHeard = _clock();
    _subscribedTopics.clear();
    _pendingRetryTopics.clear();

    _subscription = channel.stream.listen(
      (dynamic data) => _handleFrame(channel, data),
      onError: (_) => _handleSocketClosed(channel),
      onDone: () => _handleSocketClosed(channel),
      cancelOnError: false,
    );

    try {
      await channel.ready;
    } on Object {
      if (_channel == channel) {
        _handleSocketClosed(channel);
      }
      return;
    }

    if (_channel != channel || _stopped || _disposed) return;
    _setState(RealtimeConnectionState.authenticating);
    _sendJson(<String, dynamic>{'type': 'auth', 'token': token});
    _authTimer?.cancel();
    _authTimer = Timer(authTimeout, () {
      if (_channel == channel && !_authenticated) {
        _handleSocketClosed(channel);
      }
    });
  }

  void _handleFrame(WebSocketChannel source, dynamic data) {
    if (source != _channel || _disposed) return;
    final decoded = _decodeFrame(data);
    if (decoded == null) return;

    _lastHeard = _clock();
    final type = decoded['type'];
    if (type is! String) return;

    switch (type) {
      case 'pong':
        return;

      case 'auth':
        _authTimer?.cancel();
        _authTimer = null;
        final ok = decoded['ok'] == true;
        final caps = decoded['caps'] is List
            ? (decoded['caps'] as List).whereType<String>().toSet()
            : const <String>{};
        _eventController.add(RtAuthAck(ok: ok, capabilities: caps));
        if (!ok) {
          _authRejected = true;
          _stopped = true;
          _cleanupSocket();
          _setState(RealtimeConnectionState.disconnected);
          return;
        }
        _authRejected = false;
        _authenticated = true;
        _capabilities = caps;
        _reconnectAttempts = 0;
        _setState(RealtimeConnectionState.connected);
        _startPingLoop();
        _syncTopics();
        return;

      case 'subscribed':
        final okList = decoded['ok'] is List
            ? (decoded['ok'] as List).whereType<String>().toList()
            : const <String>[];
        final retryList = decoded['retry'] is List
            ? (decoded['retry'] as List).whereType<String>().toList()
            : const <String>[];
        _subscribedTopics.addAll(okList);
        _pendingRetryTopics.removeAll(okList);
        if (retryList.isNotEmpty) {
          _pendingRetryTopics.addAll(retryList);
          _scheduleRetrySubscribe();
        }
        _eventController.add(RtSubscribed(ok: okList, retry: retryList));
        return;

      case 'revoked':
        final topics = decoded['topics'] is List
            ? (decoded['topics'] as List).whereType<String>().toList()
            : const <String>[];
        for (final t in topics) {
          _subscribedTopics.remove(t);
        }
        _eventController.add(RtRevoked(topics: topics));
        return;

      case 'presence':
        final rawRows = decoded['rows'];
        final rows = <Map<String, dynamic>>[];
        if (rawRows is List) {
          for (final item in rawRows) {
            if (item is Map) {
              rows.add(Map<String, dynamic>.from(item));
            } else if (item is List && item.length >= 2) {
              rows.add(<String, dynamic>{
                'uid': item[0]?.toString() ?? '',
                'st': item[1]?.toString() ?? 'off',
                if (item.length >= 3 && item[2] != null) 'act': item[2],
              });
            }
          }
        }
        _eventController.add(
          RtPresenceEvent(
            rows: rows,
            full: decoded['full'] == true,
            serverId: decoded['server'] is String
                ? decoded['server'] as String
                : null,
          ),
        );
        return;

      case 'voice_elsewhere':
        _eventController.add(const RtVoiceElsewhere());
        return;

      case 'read':
        final ids = <String>[];
        if (decoded['channel'] is String) {
          ids.add(decoded['channel'] as String);
        }
        if (decoded['channels'] is List) {
          ids.addAll((decoded['channels'] as List).whereType<String>());
        }
        if (ids.isNotEmpty) {
          _eventController.add(RtReadEvent(channelIds: ids));
        }
        return;

      case 'read_many':
        final channels = decoded['channels'];
        if (channels is List) {
          final ids = channels.whereType<String>().toList();
          if (ids.isNotEmpty) {
            _eventController.add(RtReadEvent(channelIds: ids));
          }
        }
        return;

      case 'event':
        _dispatchEventFrame(decoded);
        return;

      default:
        _eventController.add(RtUnknownEvent(type: type, raw: decoded));
    }
  }

  void _dispatchEventFrame(Map<String, dynamic> frame) {
    final eventName = frame['event'];
    final rawPayload = frame['payload'];
    if (eventName is! String || rawPayload is! Map) {
      _eventController.add(RtUnknownEvent(type: 'event', raw: frame));
      return;
    }

    final payload = Map<String, dynamic>.from(rawPayload);
    final topic = frame['topic'] is String ? frame['topic'] as String : null;
    final op = (payload['operation'] ?? payload['event_type'] ?? '').toString();
    final record = payload['record'] is Map
        ? Map<String, dynamic>.from(payload['record'] as Map)
        : null;
    final oldRecord = payload['old_record'] is Map
        ? Map<String, dynamic>.from(payload['old_record'] as Map)
        : null;

    switch (eventName) {
      case 'message':
        _eventController.add(
          RtMessageEvent(
            operation: op,
            record: record ?? payload,
            oldRecord: oldRecord,
            topic: topic,
          ),
        );
        return;

      case 'reaction':
      case 'reactions':
        _eventController.add(
          RtReactionEvent(
            operation: op,
            record: record ?? payload,
            oldRecord: oldRecord,
          ),
        );
        return;

      case 'reaction_burst':
        if (payload['reaction_id'] != null) {
          _eventController.add(
            RtReactionEvent(
              operation: 'INSERT',
              record: <String, dynamic>{
                ...payload,
                'id': payload['reaction_id'],
                'super': true,
              },
            ),
          );
        }
        return;

      case 'typing':
        final channelId = (payload['channel_id'] ?? payload['channel'] ?? '')
            .toString();
        final userId = (payload['user_id'] ?? payload['uid'] ?? '').toString();
        if (channelId.isNotEmpty && userId.isNotEmpty) {
          _eventController.add(
            RtTypingEvent(
              channelId: channelId,
              userId: userId,
              username: payload['username'] is String
                  ? payload['username'] as String
                  : null,
            ),
          );
        }
        return;

      case 'voice':
        final serverId = payload['server_id'];
        final rows = payload['members'] ?? const <Object>[];
        if (serverId is! String || serverId.isEmpty || rows is! List) return;
        final members = <RtVoiceMember>[];
        final seen = <String>{};
        for (final row in rows) {
          if (row is! Map) continue;
          final channelId = row['channel_id'];
          final userId = row['user_id'];
          if (channelId is! String ||
              channelId.isEmpty ||
              userId is! String ||
              userId.isEmpty ||
              !seen.add(userId)) {
            continue;
          }
          members.add(
            RtVoiceMember(
              channelId: channelId,
              userId: userId,
              muted: row['muted'] == true,
              deafened: row['deafened'] == true,
              sharing: row['sharing'] == true,
            ),
          );
        }
        _eventController.add(
          RtVoiceRoster(
            serverId: serverId,
            members: List.unmodifiable(members),
          ),
        );
        return;

      case 'server':
      case 'channel':
      case 'member':
      case 'server_members':
      case 'roles':
      case 'member_roles':
      case 'channel_roles':
      case 'channel_post_roles':
      case 'channel_overrides':
      case 'unread':
      case 'profiles_changed':
      case 'emoji':
      case 'friendship':
      case 'friends':
      case 'block':
      case 'blocks':
        _eventController.add(
          RtServerOrChannelEvent(
            eventType: eventName,
            table: (payload['table'] ?? eventName).toString(),
            operation: op,
            record:
                record ?? (eventName == 'profiles_changed' ? payload : null),
            oldRecord: oldRecord,
          ),
        );
        return;

      default:
        _eventController.add(RtUnknownEvent(type: eventName, raw: frame));
    }
  }

  Map<String, dynamic>? _decodeFrame(dynamic data) {
    try {
      if (data is String) {
        final parsed = jsonDecode(data);
        if (parsed is Map) return Map<String, dynamic>.from(parsed);
        return null;
      }
      if (data is Uint8List) {
        final parsed = WireV2Decoder.decode(data);
        if (parsed is Map) return Map<String, dynamic>.from(parsed);
        return null;
      }
      if (data is List<int>) {
        final parsed = WireV2Decoder.decode(Uint8List.fromList(data));
        if (parsed is Map) return Map<String, dynamic>.from(parsed);
        return null;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  void _startPingLoop() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(pingInterval, (_) {
      if (_stopped || !_authenticated || _channel == null) return;
      if (_clock().difference(_lastHeard) > deadTimeout) {
        _handleSocketClosed(_channel!);
        return;
      }
      _sendJson(const <String, dynamic>{'type': 'ping'});
    });
  }

  void _scheduleRetrySubscribe() {
    if (_retrySubTimer != null || _stopped || _disposed) return;
    _retrySubTimer = Timer(retrySubscribeDelay, () {
      _retrySubTimer = null;
      if (!_authenticated || _channel == null || _stopped || _disposed) return;
      final retryTopics = _pendingRetryTopics
          .intersection(_wantedTopics)
          .difference(_subscribedTopics)
          .toList();
      _pendingRetryTopics.clear();
      if (retryTopics.isNotEmpty) {
        _sendJson(<String, dynamic>{
          'type': 'subscribe',
          'topics': retryTopics,
        });
      }
    });
  }

  void setTopics(Set<String> topics) {
    _wantedTopics = Set<String>.from(topics);
    if (_authenticated) {
      _syncTopics();
    }
  }

  void _syncTopics() {
    if (!_authenticated || _channel == null) return;
    final toSubscribe = _wantedTopics.difference(_subscribedTopics).toList();
    final toUnsubscribe = _subscribedTopics.difference(_wantedTopics).toList();

    if (toSubscribe.isNotEmpty) {
      _sendJson(<String, dynamic>{'type': 'subscribe', 'topics': toSubscribe});
    }
    if (toUnsubscribe.isNotEmpty) {
      _sendJson(<String, dynamic>{
        'type': 'unsubscribe',
        'topics': toUnsubscribe,
      });
      _subscribedTopics.removeAll(toUnsubscribe);
    }
  }

  void updateAccessToken(String newToken) {
    _accessToken = newToken;
    if (_authenticated && _channel != null) {
      _sendJson(<String, dynamic>{'type': 'auth', 'token': newToken});
    } else if (_authRejected && !_disposed) {
      _authRejected = false;
      _stopped = false;
      _reconnectAttempts = 0;
      unawaited(_openSocket(isReconnect: true));
    }
  }

  bool sendTyping(String channelId, {String? to}) {
    if (!_authenticated || _channel == null) return false;
    if (to == null && !_subscribedTopics.contains('chan:$channelId')) {
      return false;
    }
    _sendJson(<String, dynamic>{
      'type': 'typing',
      'channel': channelId,
      'to': ?to,
    });
    return true;
  }

  bool sendRead(String channelId) {
    if (!_authenticated || _channel == null) return false;
    _sendJson(<String, dynamic>{'type': 'read', 'channel': channelId});
    return true;
  }

  bool sendPresence(String status, {Object? activity}) {
    if (!_authenticated || _channel == null) return false;
    _sendJson(<String, dynamic>{
      'type': 'presence',
      'st': status,
      'act': activity,
      'at': _clock().millisecondsSinceEpoch,
      'auto': false,
    });
    return true;
  }

  bool sendPresenceAsk({
    required List<String> ids,
    String? serverId,
    bool bots = true,
  }) {
    if (!_authenticated || _channel == null) return false;
    final trimmed = ids.where((id) => id.isNotEmpty).take(500).toList();
    _sendJson(<String, dynamic>{
      'type': 'presence_ask',
      'ids': trimmed,
      'server': ?serverId,
      if (bots) 'bots': true,
    });
    return true;
  }

  /// Publishes presence for the active media session. A null channel leaves it.
  bool sendVoicePresence({
    required String serverId,
    required String? channelId,
    bool muted = false,
    bool deafened = false,
    bool sharing = false,
  }) {
    if (!_authenticated || !_subscribedTopics.contains('server:$serverId')) {
      return false;
    }
    return _sendJson(<String, dynamic>{
      'type': 'voice',
      'server': serverId,
      'channel': channelId,
      if (channelId != null) ...<String, dynamic>{
        'muted': muted || deafened,
        'deafened': deafened,
        'sharing': sharing,
      },
    });
  }

  bool _sendJson(Map<String, dynamic> payload) {
    final channel = _channel;
    if (channel == null) return false;
    try {
      channel.sink.add(jsonEncode(payload));
      return true;
    } on Object {
      _handleSocketClosed(channel);
      return false;
    }
  }

  void _handleSocketClosed(WebSocketChannel source) {
    if (source != _channel) return;
    _cleanupSocket();
    if (_stopped || _disposed) {
      _setState(RealtimeConnectionState.disconnected);
      return;
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_stopped || _disposed) return;
    _setState(RealtimeConnectionState.reconnecting);
    _reconnectTimer?.cancel();
    final exponent = min(_reconnectAttempts++, 5);
    final delayMs = min(30000, 1000 * (1 << exponent));
    _reconnectTimer = Timer(Duration(milliseconds: delayMs), () {
      unawaited(_openSocket(isReconnect: true));
    });
  }

  void _cleanupSocket() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _authTimer?.cancel();
    _authTimer = null;
    _retrySubTimer?.cancel();
    _retrySubTimer = null;
    _pendingRetryTopics.clear();
    _subscription?.cancel();
    _subscription = null;
    final channel = _channel;
    _channel = null;
    _authenticated = false;
    _subscribedTopics.clear();
    if (channel != null) {
      unawaited(channel.sink.close().catchError((_) {}));
    }
  }

  void _setState(RealtimeConnectionState next) {
    if (_disposed || _state == next) return;
    _state = next;
    _connController.add(next);
  }

  Future<void> disconnect() async {
    _stopped = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _cleanupSocket();
    _setState(RealtimeConnectionState.disconnected);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    await disconnect();
    _disposed = true;
    await _connController.close();
    await _eventController.close();
  }
}
