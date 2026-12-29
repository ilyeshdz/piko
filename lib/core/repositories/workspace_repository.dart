import 'dart:async';

import 'package:uuid/uuid.dart';

import '../models/bootstrap_payload.dart';
import '../models/channel.dart';
import '../models/message.dart';
import '../models/profile.dart';
import '../models/server.dart';
import '../network/yapin_http_client.dart';
import '../realtime/realtime_models.dart';
import '../realtime/yapin_realtime_client.dart';

/// Abstraction over Yapin's REST/RPC + Realtime layers so controllers and UI
/// can run identically against live servers, demo fixtures, or test fakes.
abstract class WorkspaceRepository {
  bool get isDemo;
  String get currentUserId;

  Future<BootstrapPayload> bootstrap({String? openServerId});

  Future<ChannelMessagesPage> fetchChannelMessages(
    String channelId, {
    DateTime? before,
    int limit = 50,
  });

  Future<YapinMessage> sendMessage({
    required String id,
    required String channelId,
    required String authorId,
    required String content,
    String? replyToId,
  });

  Future<YapinMessage> editMessage({
    required String messageId,
    required String channelId,
    required String content,
  });

  Future<void> deleteMessage({required String messageId});

  Future<void> toggleReaction({
    required String messageId,
    required String emoji,
    required bool add,
    required String userId,
  });

  Future<void> markRead(String channelId);
  Future<void> noteDevice(String deviceId);

  Stream<RealtimeEvent> get liveEvents;
  Stream<RealtimeConnectionState> get connectionStates;

  Future<void> connectRealtime(String accessToken);
  void updateSubscriptions(Set<String> topics);
  void sendTyping(String channelId);
  void updateAccessToken(String token);
  Future<void> disconnectRealtime();
  Future<void> dispose();
}

/// Production repository wired to Yapin's live Supabase RPC/PostgREST backend
/// and custom `wss://rt.yapper.website/ws` gateway.
class LiveYapinRepository implements WorkspaceRepository {
  LiveYapinRepository({
    required this.httpClient,
    required this.realtimeClient,
    required this.currentUserId,
  });

  final YapinHttpClient httpClient;
  final YapinRealtimeClient realtimeClient;

  @override
  final String currentUserId;

  @override
  bool get isDemo => false;

  @override
  Future<BootstrapPayload> bootstrap({String? openServerId}) async {
    dynamic raw;
    try {
      raw = await httpClient.rpc(
        'bootstrap_v5',
        params: <String, dynamic>{
          'open_sid': openServerId,
          'since': null,
          'unread_since': null,
        },
      );
    } on YapinApiException catch (err) {
      if (!err.isMissingFunction) rethrow;
      try {
        raw = await httpClient.rpc(
          'bootstrap_lazy',
          params: <String, dynamic>{'open_sid': openServerId},
        );
      } on YapinApiException catch (innerErr) {
        if (!innerErr.isMissingFunction) rethrow;
        raw = await httpClient.rpc('bootstrap');
      }
    }

    if (raw is! Map) {
      throw const YapinApiException('Unexpected bootstrap response shape.');
    }
    return BootstrapPayload.fromJson(
      Map<String, dynamic>.from(raw),
      currentUserId: currentUserId,
    );
  }

  @override
  Future<ChannelMessagesPage> fetchChannelMessages(
    String channelId, {
    DateTime? before,
    int limit = 50,
  }) async {
    final raw = await httpClient.rpc(
      'channel_messages',
      params: <String, dynamic>{
        'cid': channelId,
        'before': before?.toUtc().toIso8601String(),
        'lim': limit,
      },
    );
    if (raw is! Map) {
      return const ChannelMessagesPage(
        messages: <YapinMessage>[],
        profiles: <YapinProfile>[],
        reactions: <YapinReaction>[],
      );
    }
    return ChannelMessagesPage.fromJson(Map<String, dynamic>.from(raw));
  }

  @override
  Future<YapinMessage> sendMessage({
    required String id,
    required String channelId,
    required String authorId,
    required String content,
    String? replyToId,
  }) async {
    final row = <String, dynamic>{
      'id': id,
      'channel_id': channelId,
      'author_id': authorId,
      'content': content,
      'reply_to_id': ?replyToId,
    };

    try {
      final result = await httpClient.executeWithLinkCheck(
        channelId,
        content,
        () => httpClient.restPost('messages', body: row),
      );
      return _extractSingleMessage(result);
    } on YapinApiException catch (err) {
      // Unique violation means the message was already inserted on an earlier
      // attempt (matches Yapin's idempotent retry handling for `23505`).
      if (err.code == '23505') {
        final existing = await httpClient.restGet(
          'messages',
          queryParameters: <String, dynamic>{
            'select': '*',
            'id': 'eq.$id',
          },
        );
        return _extractSingleMessage(existing);
      }
      rethrow;
    }
  }

  @override
  Future<YapinMessage> editMessage({
    required String messageId,
    required String channelId,
    required String content,
  }) async {
    final result = await httpClient.executeWithLinkCheck(
      channelId,
      content,
      () => httpClient.restPatch(
        'messages',
        body: <String, dynamic>{'content': content},
        queryParameters: <String, dynamic>{'id': 'eq.$messageId'},
      ),
    );
    return _extractSingleMessage(result);
  }

  @override
  Future<void> deleteMessage({required String messageId}) async {
    await httpClient.restDelete(
      'messages',
      queryParameters: <String, dynamic>{'id': 'eq.$messageId'},
    );
  }

  @override
  Future<void> toggleReaction({
    required String messageId,
    required String emoji,
    required bool add,
    required String userId,
  }) async {
    if (add) {
      await httpClient.restPost(
        'reactions',
        body: <String, dynamic>{
          'message_id': messageId,
          'user_id': userId,
          'emoji': emoji,
        },
      );
    } else {
      await httpClient.restDelete(
        'reactions',
        queryParameters: <String, dynamic>{
          'message_id': 'eq.$messageId',
          'user_id': 'eq.$userId',
          'emoji': 'eq.$emoji',
        },
      );
    }
  }

  @override
  Future<void> markRead(String channelId) async {
    await httpClient.rpc(
      'mark_read',
      params: <String, dynamic>{'cid': channelId},
    );
    realtimeClient.sendRead(channelId);
  }

  @override
  Future<void> noteDevice(String deviceId) async {
    await httpClient.rpc(
      'note_device',
      params: <String, dynamic>{'p_dev': deviceId},
    );
  }

  @override
  Stream<RealtimeEvent> get liveEvents => realtimeClient.events;

  @override
  Stream<RealtimeConnectionState> get connectionStates =>
      realtimeClient.connectionStates;

  @override
  Future<void> connectRealtime(String accessToken) {
    return realtimeClient.connect(accessToken);
  }

  @override
  void updateSubscriptions(Set<String> topics) {
    realtimeClient.setTopics(topics);
  }

  @override
  void sendTyping(String channelId) {
    realtimeClient.sendTyping(channelId);
  }

  @override
  void updateAccessToken(String token) {
    realtimeClient.updateAccessToken(token);
  }

  @override
  Future<void> disconnectRealtime() {
    return realtimeClient.disconnect();
  }

  @override
  Future<void> dispose() {
    return realtimeClient.dispose();
  }

  YapinMessage _extractSingleMessage(dynamic raw) {
    if (raw is List && raw.isNotEmpty && raw.first is Map) {
      return YapinMessage.fromJson(Map<String, dynamic>.from(raw.first as Map));
    }
    if (raw is Map) {
      return YapinMessage.fromJson(Map<String, dynamic>.from(raw));
    }
    throw const YapinApiException('No message row returned by server.');
  }
}

/// Self-contained in-memory repository so users can explore the entire Piko
/// desktop shell immediately without signing in or hitting external services.
class DemoWorkspaceRepository implements WorkspaceRepository {
  DemoWorkspaceRepository({
    this.simulateReplies = true,
    this.replyDelay = const Duration(milliseconds: 1400),
  }) {
    _seed();
  }

  static const String demoUserId = '00000000-0000-4000-8000-000000000001';
  static const Uuid _uuid = Uuid();

  final bool simulateReplies;
  final Duration replyDelay;

  final StreamController<RealtimeEvent> _events =
      StreamController<RealtimeEvent>.broadcast();
  final StreamController<RealtimeConnectionState> _conn =
      StreamController<RealtimeConnectionState>.broadcast();
  final List<Timer> _timers = <Timer>[];

  late final BootstrapPayload _bootstrap;
  final Map<String, List<YapinMessage>> _messages =
      <String, List<YapinMessage>>{};
  final Map<String, List<YapinReaction>> _reactions =
      <String, List<YapinReaction>>{};
  bool _disposed = false;

  @override
  bool get isDemo => true;

  @override
  String get currentUserId => demoUserId;

  void _seed() {
    final now = DateTime.now().toUtc();
    const alexId = '00000000-0000-4000-8000-000000000002';
    const mayaId = '00000000-0000-4000-8000-000000000003';
    const samId = '00000000-0000-4000-8000-000000000004';
    const priyaId = '00000000-0000-4000-8000-000000000005';
    const botId = '00000000-0000-4000-8000-000000000006';

    final profiles = <String, YapinProfile>{
      demoUserId: const YapinProfile(
        id: demoUserId,
        username: 'you',
        displayName: 'You (Demo)',
        customStatus: 'Testing Piko on desktop',
        accentColor: '#6366f1',
      ),
      alexId: const YapinProfile(
        id: alexId,
        username: 'alex',
        displayName: 'Alex Chen',
        customStatus: 'Shipping Flutter desktop builds',
        accentColor: '#10b981',
      ),
      mayaId: const YapinProfile(
        id: mayaId,
        username: 'maya',
        displayName: 'Maya Patel',
        customStatus: 'Designing message grouping',
        accentColor: '#f59e0b',
      ),
      samId: const YapinProfile(
        id: samId,
        username: 'sam',
        displayName: 'Sam Rivera',
        customStatus: 'Reading yapper-db SQL migrations',
        accentColor: '#ec4899',
      ),
      priyaId: const YapinProfile(
        id: priyaId,
        username: 'priya',
        displayName: 'Priya Nair',
        customStatus: 'Reviewing E2EE key rotation',
        accentColor: '#3b82f6',
      ),
      botId: const YapinProfile(
        id: botId,
        username: 'pikobot',
        displayName: 'Piko Status',
        badges: <String>['bot'],
        accentColor: '#8b5cf6',
      ),
    };

    const s1 = 'srv-piko-hq';
    const s2 = 'srv-flutter';
    const s3 = 'srv-gaming';

    final servers = <YapinServer>[
      YapinServer(
        id: s1,
        name: 'Piko HQ',
        ownerId: alexId,
        description: 'Core architecture and desktop client prototyping.',
        memberCount: 6,
        createdAt: now.subtract(const Duration(days: 42)),
      ),
      YapinServer(
        id: s2,
        name: 'Flutter Builders',
        ownerId: mayaId,
        description: 'Native desktop performance, layout polish, and testing.',
        memberCount: 4,
        createdAt: now.subtract(const Duration(days: 90)),
      ),
      YapinServer(
        id: s3,
        name: 'Late Night Gaming',
        ownerId: samId,
        description: 'Co-op sessions and voice lounge tests.',
        memberCount: 4,
        createdAt: now.subtract(const Duration(days: 120)),
      ),
    ];

    final categories = <ChannelCategory>[
      const ChannelCategory(
        id: 'cat-piko-info',
        serverId: s1,
        name: 'Information',
        position: 0,
      ),
      const ChannelCategory(
        id: 'cat-piko-dev',
        serverId: s1,
        name: 'Engineering',
        position: 1,
      ),
      const ChannelCategory(
        id: 'cat-piko-voice',
        serverId: s1,
        name: 'Voice Rooms',
        position: 2,
      ),
      const ChannelCategory(
        id: 'cat-flutter-gen',
        serverId: s2,
        name: 'General',
        position: 0,
      ),
      const ChannelCategory(
        id: 'cat-gaming-gen',
        serverId: s3,
        name: 'Hangout',
        position: 0,
      ),
    ];

    final channels = <YapinChannel>[
      YapinChannel(
        id: 'ch-welcome',
        kind: 'text',
        name: 'welcome',
        serverId: s1,
        categoryId: 'cat-piko-info',
        position: 0,
        topic: 'Overview of Piko, roadmap milestones, and desktop setup notes.',
        lastMessageAt: now.subtract(const Duration(minutes: 4)),
      ),
      YapinChannel(
        id: 'ch-general',
        kind: 'text',
        name: 'general',
        serverId: s1,
        categoryId: 'cat-piko-dev',
        position: 0,
        topic:
            "Piko desktop prototype — native macOS client powered by Yapin's API",
        lastMessageAt: now.subtract(const Duration(minutes: 2)),
      ),
      YapinChannel(
        id: 'ch-protocol',
        kind: 'text',
        name: 'protocol-notes',
        serverId: s1,
        categoryId: 'cat-piko-dev',
        position: 1,
        topic: 'Supabase RPCs, Hetzner failover, and binary ?v=2 WS frames.',
        lastMessageAt: now.subtract(const Duration(minutes: 22)),
      ),
      const YapinChannel(
        id: 'ch-voice-lounge',
        kind: 'voice',
        name: 'Lounge',
        serverId: s1,
        categoryId: 'cat-piko-voice',
        position: 0,
      ),
      YapinChannel(
        id: 'ch-flutter-chat',
        kind: 'text',
        name: 'desktop-ui',
        serverId: s2,
        categoryId: 'cat-flutter-gen',
        position: 0,
        topic: 'Obsidian density, typography, and shortcuts.',
        lastMessageAt: now.subtract(const Duration(hours: 1)),
      ),
      YapinChannel(
        id: 'ch-flutter-tests',
        kind: 'text',
        name: 'testing',
        serverId: s2,
        categoryId: 'cat-flutter-gen',
        position: 1,
        topic: 'Deterministic unit, codec, controller, and widget test suites.',
        lastMessageAt: now.subtract(const Duration(hours: 3)),
      ),
      YapinChannel(
        id: 'ch-gaming-lfg',
        kind: 'text',
        name: 'lfg',
        serverId: s3,
        categoryId: 'cat-gaming-gen',
        position: 0,
        topic: 'Drop your game tag when you want to squad up.',
        lastMessageAt: now.subtract(const Duration(hours: 2)),
      ),
      const YapinChannel(
        id: 'ch-gaming-voice',
        kind: 'voice',
        name: 'Squad Call',
        serverId: s3,
        categoryId: 'cat-gaming-gen',
        position: 1,
      ),
    ];

    final dmChannels = <YapinChannel>[
      YapinChannel(
        id: 'dm-alex',
        kind: 'dm',
        memberIds: const <String>[demoUserId, alexId],
        lastMessageAt: now.subtract(const Duration(minutes: 9)),
      ),
      YapinChannel(
        id: 'dm-maya',
        kind: 'dm',
        memberIds: const <String>[demoUserId, mayaId],
        lastMessageAt: now.subtract(const Duration(hours: 5)),
      ),
    ];

    _messages['ch-general'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-1',
        channelId: 'ch-general',
        authorId: alexId,
        content:
            'Welcome to Piko! This demo runs locally so you can test the desktop layout, reply spines, inline `code` pills, and optimistic sends.',
        createdAt: now.subtract(const Duration(hours: 2, minutes: 10)),
      ),
      YapinMessage(
        id: 'msg-2',
        channelId: 'ch-general',
        authorId: alexId,
        content:
            'The live repository speaks `bootstrap_v5`, Hetzner failover, and the custom WebSocket gateway (including binary `?v=2` frames).',
        createdAt: now.subtract(const Duration(hours: 2, minutes: 9)),
        editedAt: now.subtract(const Duration(hours: 2, minutes: 8)),
      ),
      YapinMessage(
        id: 'msg-3',
        channelId: 'ch-general',
        authorId: mayaId,
        content:
            'Hover any message to reply, react, or edit your own messages. Press **Enter** to send and **Shift+Enter** for a newline.',
        createdAt: now.subtract(const Duration(minutes: 38)),
        replyToId: 'msg-1',
      ),
      YapinMessage(
        id: 'msg-4',
        channelId: 'ch-general',
        authorId: samId,
        content:
            'Verified against `yapper-db`: `bootstrap_v5` falls back cleanly to `bootstrap_lazy` and `bootstrap` if an RPC changes.',
        createdAt: now.subtract(const Duration(minutes: 15)),
      ),
      YapinMessage(
        id: 'msg-5',
        channelId: 'ch-general',
        authorId: botId,
        content:
            'Sign in via the native macOS browser window whenever you want to connect your live Yapin\' account (`yapper-e2ee` voice arrives in Phase 2).',
        createdAt: now.subtract(const Duration(minutes: 2)),
      ),
    ];

    _messages['ch-welcome'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-w1',
        channelId: 'ch-welcome',
        authorId: botId,
        content:
            'Piko is an independent, lightweight Flutter desktop prototype targeting macOS, Linux, and Windows.',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      YapinMessage(
        id: 'msg-w2',
        channelId: 'ch-welcome',
        authorId: priyaId,
        content:
            'Roadmap: (1) Turnstile WebView auth & session persistence, (2) R2 media upload + /api/media/scan, (3) LiveKit voice with yapper-e2ee.',
        createdAt: now.subtract(const Duration(minutes: 4)),
      ),
    ];

    _messages['ch-protocol'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-p1',
        channelId: 'ch-protocol',
        authorId: samId,
        content:
            'Realtime gateway uses wss://rt.yapper.website/ws with 25s ping/pong heartbeats and topic namespaces: all, user:<id>, server:<id>, chan:<id>.',
        createdAt: now.subtract(const Duration(minutes: 22)),
      ),
    ];

    _messages['ch-flutter-chat'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-f1',
        channelId: 'ch-flutter-chat',
        authorId: mayaId,
        content:
            'Fixed-width server rail + collapsible category sidebar + flex chat canvas scales smoothly from 900px to ultrawide displays.',
        createdAt: now.subtract(const Duration(hours: 1)),
      ),
    ];

    _messages['ch-flutter-tests'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-ft1',
        channelId: 'ch-flutter-tests',
        authorId: alexId,
        content:
            'All codec, auth, HTTP failover, realtime client, bootstrap parser, controller, and widget tests run deterministically with zero network calls.',
        createdAt: now.subtract(const Duration(hours: 3)),
      ),
    ];

    _messages['ch-gaming-lfg'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-g1',
        channelId: 'ch-gaming-lfg',
        authorId: samId,
        content: 'Anyone up for a round once the macOS build finishes?',
        createdAt: now.subtract(const Duration(hours: 2)),
      ),
    ];

    _messages['dm-alex'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-dm1',
        channelId: 'dm-alex',
        authorId: alexId,
        content:
            'Hey! Send a message here to see the simulated realtime typing indicator and reply.',
        createdAt: now.subtract(const Duration(minutes: 9)),
      ),
    ];

    _messages['dm-maya'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-dm2',
        channelId: 'dm-maya',
        authorId: mayaId,
        content: 'Love the clean dark and light palette options!',
        createdAt: now.subtract(const Duration(hours: 5)),
      ),
    ];

    _reactions['msg-1'] = const <YapinReaction>[
      YapinReaction(
        id: 'r-1',
        messageId: 'msg-1',
        userId: alexId,
        emoji: '👍',
      ),
      YapinReaction(
        id: 'r-2',
        messageId: 'msg-1',
        userId: mayaId,
        emoji: '👍',
      ),
      YapinReaction(
        id: 'r-3',
        messageId: 'msg-1',
        userId: samId,
        emoji: '🚀',
      ),
    ];

    _reactions['msg-3'] = const <YapinReaction>[
      YapinReaction(
        id: 'r-4',
        messageId: 'msg-3',
        userId: priyaId,
        emoji: '✨',
      ),
    ];

    _bootstrap = BootstrapPayload(
      profiles: profiles,
      servers: servers,
      categories: categories,
      channels: channels,
      dmChannels: dmChannels,
      membersByServer: const <String, List<String>>{
        s1: <String>[demoUserId, alexId, mayaId, samId, priyaId, botId],
        s2: <String>[demoUserId, alexId, mayaId, priyaId],
        s3: <String>[demoUserId, alexId, samId, priyaId],
      },
      memberNicknames: const <String, Map<String, String>>{
        s1: <String, String>{samId: 'Sam (SQL)'},
      },
      rolesByServer: const <String, List<YapinRole>>{
        s1: <YapinRole>[
          YapinRole(
            id: 'role-staff',
            serverId: s1,
            name: 'Piko Staff',
            color: '#60A5FA',
            position: 30,
          ),
          YapinRole(
            id: 'role-mod',
            serverId: s1,
            name: 'Moderator',
            color: '#34D399',
            position: 20,
          ),
        ],
      },
      memberRolesByServer: const <String, Map<String, List<String>>>{
        s1: <String, List<String>>{
          alexId: <String>['role-staff'],
          mayaId: <String>['role-staff'],
          samId: <String>['role-mod'],
        },
      },
      friends: const <String, String>{
        alexId: 'accepted',
        mayaId: 'accepted',
      },
      blockedIds: const <String>{},
      unreadByChannel: const <String, int>{
        'ch-general': 3,
        'ch-protocol': 2,
        'dm-alex': 1,
      },
      mentionsByChannel: const <String, int>{
        'dm-alex': 1,
      },
      mutedChannelIds: const <String>{},
      featureFlags: const <String>{'demo_mode', 'api_hetzner'},
    );
  }

  @override
  Future<BootstrapPayload> bootstrap({String? openServerId}) async {
    return _bootstrap;
  }

  @override
  Future<ChannelMessagesPage> fetchChannelMessages(
    String channelId, {
    DateTime? before,
    int limit = 50,
  }) async {
    final all = _messages[channelId] ?? const <YapinMessage>[];
    final filtered = before == null
        ? all
        : all.where((m) => m.createdAt.isBefore(before)).toList();
    final start = filtered.length > limit ? filtered.length - limit : 0;
    final page = filtered.sublist(start);
    final ids = page.map((m) => m.id).toSet();
    final pageReactions = <YapinReaction>[
      for (final id in ids) ...?_reactions[id],
    ];
    final authorIds = page.map((m) => m.authorId).toSet();
    final pageProfiles = authorIds
        .map((id) => _bootstrap.profiles[id])
        .whereType<YapinProfile>()
        .toList();
    return ChannelMessagesPage(
      messages: List<YapinMessage>.from(page),
      profiles: pageProfiles,
      reactions: pageReactions,
    );
  }

  @override
  Future<YapinMessage> sendMessage({
    required String id,
    required String channelId,
    required String authorId,
    required String content,
    String? replyToId,
  }) async {
    final msg = YapinMessage(
      id: id,
      channelId: channelId,
      authorId: authorId,
      content: content,
      createdAt: DateTime.now().toUtc(),
      replyToId: replyToId,
    );
    _messages.putIfAbsent(channelId, () => <YapinMessage>[]).add(msg);

    if (simulateReplies && !_disposed) {
      _scheduleSimulatedReply(channelId, content);
    }
    return msg;
  }

  void _scheduleSimulatedReply(String channelId, String userText) {
    const responder = '00000000-0000-4000-8000-000000000002';
    final typingTimer = Timer(const Duration(milliseconds: 350), () {
      if (_disposed) return;
      _events.add(
        RtTypingEvent(
          channelId: channelId,
          userId: responder,
          username: 'Alex Chen',
        ),
      );
    });
    final replyTimer = Timer(replyDelay, () {
      if (_disposed) return;
      final snippet = userText.length > 48
          ? '${userText.substring(0, 48)}…'
          : userText;
      final reply = YapinMessage(
        id: _uuid.v4(),
        channelId: channelId,
        authorId: responder,
        content: 'Got it ("$snippet") — delivered via simulated realtime!',
        createdAt: DateTime.now().toUtc(),
      );
      _messages.putIfAbsent(channelId, () => <YapinMessage>[]).add(reply);
      _events.add(
        RtMessageEvent(
          operation: 'INSERT',
          record: <String, dynamic>{
            'id': reply.id,
            'channel_id': reply.channelId,
            'author_id': reply.authorId,
            'content': reply.content,
            'created_at': reply.createdAt.toIso8601String(),
          },
        ),
      );
    });
    _timers.addAll(<Timer>[typingTimer, replyTimer]);
  }

  @override
  Future<YapinMessage> editMessage({
    required String messageId,
    required String channelId,
    required String content,
  }) async {
    final list = _messages[channelId];
    if (list == null) {
      throw const YapinApiException('Channel not found.');
    }
    final idx = list.indexWhere((m) => m.id == messageId);
    if (idx == -1) {
      throw const YapinApiException('Message not found.');
    }
    final updated = list[idx].copyWith(
      content: content,
      editedAt: DateTime.now().toUtc(),
    );
    list[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteMessage({required String messageId}) async {
    for (final list in _messages.values) {
      list.removeWhere((m) => m.id == messageId);
    }
    _reactions.remove(messageId);
  }

  @override
  Future<void> toggleReaction({
    required String messageId,
    required String emoji,
    required bool add,
    required String userId,
  }) async {
    final list = _reactions.putIfAbsent(messageId, () => <YapinReaction>[]);
    if (add) {
      final exists = list.any((r) => r.userId == userId && r.emoji == emoji);
      if (!exists) {
        list.add(
          YapinReaction(
            id: _uuid.v4(),
            messageId: messageId,
            userId: userId,
            emoji: emoji,
          ),
        );
      }
    } else {
      list.removeWhere((r) => r.userId == userId && r.emoji == emoji);
    }
  }

  @override
  Future<void> markRead(String channelId) async {}

  @override
  Future<void> noteDevice(String deviceId) async {}

  @override
  Stream<RealtimeEvent> get liveEvents => _events.stream;

  @override
  Stream<RealtimeConnectionState> get connectionStates => _conn.stream;

  @override
  Future<void> connectRealtime(String accessToken) async {
    if (_disposed) return;
    _conn.add(RealtimeConnectionState.connected);
    _events.add(
      const RtPresenceEvent(
        full: true,
        rows: <Map<String, dynamic>>[
          <String, dynamic>{
            'uid': '00000000-0000-4000-8000-000000000001',
            'st': 'online',
          },
          <String, dynamic>{
            'uid': '00000000-0000-4000-8000-000000000002',
            'st': 'online',
          },
          <String, dynamic>{
            'uid': '00000000-0000-4000-8000-000000000003',
            'st': 'idle',
          },
          <String, dynamic>{
            'uid': '00000000-0000-4000-8000-000000000004',
            'st': 'dnd',
          },
          <String, dynamic>{
            'uid': '00000000-0000-4000-8000-000000000006',
            'st': 'online',
          },
        ],
      ),
    );
  }

  @override
  void updateSubscriptions(Set<String> topics) {}

  @override
  void sendTyping(String channelId) {}

  @override
  void updateAccessToken(String token) {}

  @override
  Future<void> disconnectRealtime() async {
    if (!_disposed) {
      _conn.add(RealtimeConnectionState.disconnected);
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    await _events.close();
    await _conn.close();
  }
}
