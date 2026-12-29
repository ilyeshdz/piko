import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/models/bootstrap_payload.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/message.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/realtime/realtime_models.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/workspace/workspace_controller.dart';

class _FakeWorkspaceRepo implements WorkspaceRepository {
  final StreamController<RealtimeEvent> eventCtrl =
      StreamController<RealtimeEvent>.broadcast();
  final StreamController<RealtimeConnectionState> connCtrl =
      StreamController<RealtimeConnectionState>.broadcast();

  bool failNextSend = false;
  Set<String> lastTopics = <String>{};
  final List<String> markedRead = <String>[];

  @override
  bool get isDemo => false;

  @override
  String get currentUserId => 'u-me';

  @override
  Future<BootstrapPayload> bootstrap({String? openServerId}) async {
    return BootstrapPayload(
      profiles: const <String, YapinProfile>{
        'u-me': YapinProfile(id: 'u-me', username: 'me', displayName: 'Me'),
        'u-2': YapinProfile(id: 'u-2', username: 'alex', displayName: 'Alex'),
      },
      servers: const <YapinServer>[
        YapinServer(id: 's1', name: 'Server One', ownerId: 'u-2'),
      ],
      categories: const <ChannelCategory>[
        ChannelCategory(id: 'cat1', serverId: 's1', name: 'Main', position: 0),
      ],
      channels: const <YapinChannel>[
        YapinChannel(id: 'c1', kind: 'text', name: 'general', serverId: 's1', categoryId: 'cat1', position: 0),
        YapinChannel(id: 'c2', kind: 'text', name: 'random', serverId: 's1', categoryId: 'cat1', position: 1),
        YapinChannel(id: 'v1', kind: 'voice', name: 'Voice', serverId: 's1', categoryId: 'cat1', position: 2),
      ],
      dmChannels: const <YapinChannel>[
        YapinChannel(id: 'dm1', kind: 'dm', memberIds: <String>['u-me', 'u-2']),
      ],
      membersByServer: const <String, List<String>>{
        's1': <String>['u-me', 'u-2'],
      },
      memberNicknames: const <String, Map<String, String>>{},
      rolesByServer: const <String, List<YapinRole>>{
        's1': <YapinRole>[
          YapinRole(id: 'r-staff', serverId: 's1', name: 'Staff', color: '#60A5FA', position: 20),
          YapinRole(id: 'r-mod', serverId: 's1', name: 'Mod', color: '#34D399', position: 10),
        ],
      },
      memberRolesByServer: const <String, Map<String, List<String>>>{
        's1': <String, List<String>>{
          'u-2': <String>['r-mod', 'r-staff'],
        },
      },
      friends: const <String, String>{'u-2': 'accepted'},
      blockedIds: const <String>{},
      unreadByChannel: const <String, int>{'c2': 3},
      mentionsByChannel: const <String, int>{},
      mutedChannelIds: const <String>{},
      featureFlags: const <String>{},
    );
  }

  @override
  Future<ChannelMessagesPage> fetchChannelMessages(
    String channelId, {
    DateTime? before,
    int limit = 50,
  }) async {
    return ChannelMessagesPage(
      messages: <YapinMessage>[
        YapinMessage(
          id: 'm-$channelId-1',
          channelId: channelId,
          authorId: 'u-2',
          content: 'Hello from $channelId',
          createdAt: DateTime.utc(2026, 12, 29, 4, 0),
        ),
      ],
      profiles: const <YapinProfile>[],
      reactions: const <YapinReaction>[],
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
    if (failNextSend) {
      failNextSend = false;
      throw Exception('Network down');
    }
    return YapinMessage(
      id: id,
      channelId: channelId,
      authorId: authorId,
      content: content,
      createdAt: DateTime.utc(2026, 12, 29, 4, 5),
      replyToId: replyToId,
    );
  }

  @override
  Future<YapinMessage> editMessage({
    required String messageId,
    required String channelId,
    required String content,
  }) async {
    return YapinMessage(
      id: messageId,
      channelId: channelId,
      authorId: 'u-me',
      content: content,
      createdAt: DateTime.utc(2026, 12, 29, 4, 5),
      editedAt: DateTime.utc(2026, 12, 29, 4, 6),
    );
  }

  @override
  Future<void> deleteMessage({required String messageId}) async {}

  @override
  Future<void> toggleReaction({
    required String messageId,
    required String emoji,
    required bool add,
    required String userId,
  }) async {}

  @override
  Future<void> markRead(String channelId) async {
    markedRead.add(channelId);
  }

  @override
  Future<void> noteDevice(String deviceId) async {}

  @override
  Stream<RealtimeEvent> get liveEvents => eventCtrl.stream;

  @override
  Stream<RealtimeConnectionState> get connectionStates => connCtrl.stream;

  @override
  Future<void> connectRealtime(String accessToken) async {
    connCtrl.add(RealtimeConnectionState.connected);
  }

  @override
  void updateSubscriptions(Set<String> topics) {
    lastTopics = topics;
  }

  @override
  void sendTyping(String channelId) {}

  @override
  void updateAccessToken(String token) {}

  @override
  Future<void> disconnectRealtime() async {}

  @override
  Future<void> dispose() async {
    await eventCtrl.close();
    await connCtrl.close();
  }
}

Future<void> _pumpMicrotasks() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('bootstraps, selects channels, clears unread, and syncs RT topics', () async {
    final fakeRepo = _FakeWorkspaceRepo();
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();

    var state = container.read(workspaceControllerProvider);
    expect(state.isBootstrapping, isFalse);
    expect(state.activeServerId, 's1');
    expect(state.activeChannelId, 'c1');
    expect(state.activeMessages.single.content, 'Hello from c1');
    expect(fakeRepo.lastTopics, containsAll(<String>['all', 'user:u-me', 'server:s1', 'chan:c1']));

    // Selecting voice channel shows notice instead of navigating away
    await container.read(workspaceControllerProvider.notifier).selectChannel('v1');
    expect(container.read(workspaceControllerProvider).activeChannelId, 'c1');
    expect(container.read(workspaceControllerProvider).noticeMessage, contains('Phase 2'));

    // Switching to unread channel marks it read and populates unread banner
    await container.read(workspaceControllerProvider.notifier).selectChannel('c2');
    state = container.read(workspaceControllerProvider);
    expect(state.activeChannelId, 'c2');
    expect(state.unreadByChannel.containsKey('c2'), isFalse);
    expect(state.activeUnreadBannerCount, 3);
    expect(fakeRepo.markedRead, contains('c2'));
    expect(fakeRepo.lastTopics, contains('chan:c2'));

    // Primary role picks highest position role
    expect(state.primaryRoleForMember('s1', 'u-2')?.name, 'Staff');

    // Dismissing unread banner clears it
    container.read(workspaceControllerProvider.notifier).dismissUnreadBanner();
    expect(container.read(workspaceControllerProvider).activeUnreadBannerCount, 0);

    // Search query filters active messages by content or author
    container.read(workspaceControllerProvider.notifier).setMessageSearchQuery('alex');
    expect(container.read(workspaceControllerProvider).filteredActiveMessages, hasLength(1));
    container.read(workspaceControllerProvider.notifier).setMessageSearchQuery('nonexistent');
    expect(container.read(workspaceControllerProvider).filteredActiveMessages, isEmpty);
    container.read(workspaceControllerProvider.notifier).setMessageSearchQuery('');
  });

  test('supports optimistic send, failure retry, discard, edit, delete, reactions', () async {
    final fakeRepo = _FakeWorkspaceRepo();
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();
    final ctrl = container.read(workspaceControllerProvider.notifier);

    // Failed send -> marked failed -> retry succeeds
    fakeRepo.failNextSend = true;
    await ctrl.sendMessage('retry me');
    var sentMsg = container
        .read(workspaceControllerProvider)
        .activeMessages
        .firstWhere((m) => m.content == 'retry me');
    expect(sentMsg.sendStatus, MessageSendStatus.failed);

    await ctrl.retryMessage(sentMsg.id, 'c1');
    sentMsg = container
        .read(workspaceControllerProvider)
        .activeMessages
        .firstWhere((m) => m.id == sentMsg.id);
    expect(sentMsg.sendStatus, MessageSendStatus.sent);

    // Edit & toggle reaction & delete
    await ctrl.editMessage(messageId: sentMsg.id, channelId: 'c1', newContent: 'edited!');
    expect(
      container
          .read(workspaceControllerProvider)
          .activeMessages
          .firstWhere((m) => m.id == sentMsg.id)
          .isEdited,
      isTrue,
    );
    await ctrl.toggleReaction(messageId: sentMsg.id, emoji: '🚀');
    expect(
      container.read(workspaceControllerProvider).reactionsByMessage[sentMsg.id],
      hasLength(1),
    );
    await ctrl.deleteMessage(messageId: sentMsg.id, channelId: 'c1');
    expect(
      container.read(workspaceControllerProvider).activeMessages.any((m) => m.id == sentMsg.id),
      isFalse,
    );

    // Discard failed message
    fakeRepo.failNextSend = true;
    await ctrl.sendMessage('drop me');
    final failedMsg = container
        .read(workspaceControllerProvider)
        .activeMessages
        .firstWhere((m) => m.content == 'drop me');
    ctrl.discardFailedMessage(failedMsg.id, 'c1');
    expect(
      container.read(workspaceControllerProvider).activeMessages.any((m) => m.id == failedMsg.id),
      isFalse,
    );
  });

  test('reduces live message, unread, reaction, typing, and presence events', () async {
    final fakeRepo = _FakeWorkspaceRepo();
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();

    // Presence
    fakeRepo.eventCtrl.add(
      const RtPresenceEvent(
        full: true,
        rows: <Map<String, dynamic>>[
          <String, dynamic>{'uid': 'u-2', 'st': 'online'},
        ],
      ),
    );
    // Typing in active channel
    fakeRepo.eventCtrl.add(
      const RtTypingEvent(channelId: 'c1', userId: 'u-2', username: 'Alex'),
    );
    // Message in inactive channel increments unread
    fakeRepo.eventCtrl.add(
      const RtMessageEvent(
        operation: 'INSERT',
        record: <String, dynamic>{
          'id': 'm-live-2',
          'channel_id': 'c2',
          'author_id': 'u-2',
          'content': 'ping',
          'created_at': '2026-12-29T10:10:00Z',
        },
      ),
    );
    // Message in active channel appends and clears typing
    fakeRepo.eventCtrl.add(
      const RtMessageEvent(
        operation: 'INSERT',
        record: <String, dynamic>{
          'id': 'm-live-1',
          'channel_id': 'c1',
          'author_id': 'u-2',
          'content': 'live hello',
          'created_at': '2026-12-29T10:11:00Z',
        },
      ),
    );
    // Live reaction
    fakeRepo.eventCtrl.add(
      const RtReactionEvent(
        operation: 'INSERT',
        record: <String, dynamic>{
          'id': 'r-live',
          'message_id': 'm-live-1',
          'user_id': 'u-2',
          'emoji': '❤️',
        },
      ),
    );
    await _pumpMicrotasks();

    final state = container.read(workspaceControllerProvider);
    expect(state.presenceByUser['u-2'], 'online');
    expect(state.activeTypingUsers, isEmpty);
    expect(state.unreadByChannel['c2'], 4);
    expect(state.activeMessages.last.content, 'live hello');
    expect(state.reactionsByMessage['m-live-1']?.single.emoji, '❤️');
  });
}
