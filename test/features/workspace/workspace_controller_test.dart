import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/auth/session_models.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/auth/yapin_auth_client.dart';
import 'package:piko/core/cache/piko_cache_store.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:piko/core/models/bootstrap_payload.dart';
import 'package:piko/core/models/bot.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/forum_post.dart';
import 'package:piko/core/models/command.dart';
import 'package:piko/core/models/emoji.dart';
import 'package:piko/core/models/message.dart';
import 'package:piko/core/models/media_picker.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/platform/memory_budget.dart';
import 'package:piko/core/models/server_member_profile.dart';
import 'package:piko/core/models/server_notification_settings.dart';
import 'package:piko/core/models/server_event.dart';
import 'package:piko/core/models/server_onboarding.dart';
import 'package:piko/core/models/server_template.dart';
import 'package:piko/core/models/yapin_privacy_settings.dart';
import 'package:piko/core/models/yapin_notification_preferences.dart';
import 'package:piko/core/models/yapin_authorized_app.dart';
import 'package:piko/core/platform/native_media_bridge.dart';
import 'package:piko/core/realtime/realtime_models.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/workspace/workspace_controller.dart';

class _FakeWorkspaceRepo implements WorkspaceRepository {
  @override
  Future<YapinServerMemberProfile?> fetchMyServerProfile(
    String serverId,
  ) async => null;
  @override
  Future<void> updateMyServerProfile(
    String serverId,
    YapinServerMemberProfile profile,
  ) async {}
  @override
  Future<YapinPrivacySettings> fetchPrivacySettings() async =>
      const YapinPrivacySettings();
  @override
  Future<void> updatePrivacySettings({
    required YapinPrivacySettings previous,
    required YapinPrivacySettings settings,
  }) async {}
  @override
  Future<YapinNotificationPreferences> fetchNotificationPreferences() async =>
      const YapinNotificationPreferences();
  @override
  Future<void> updateNotificationPreferences({
    required YapinNotificationPreferences preferences,
  }) async {}
  @override
  Future<List<YapinAuthorizedApp>> fetchAuthorizedApps() async =>
      const <YapinAuthorizedApp>[];
  @override
  Future<void> revokeAuthorizedApp(String appId) async {}

  @override
  Future<Map<String, dynamic>> fetchServerAutoMod(String serverId) async => {};
  @override
  Future<Map<String, dynamic>> saveServerAutoMod(
    String serverId,
    Map<String, dynamic> config,
  ) async => config;
  @override
  Future<dynamic> testServerAutoMod(String serverId, String text) async => null;
  @override
  Future<List<Map<String, dynamic>>> fetchServerTrash(String serverId) async =>
      [];
  @override
  Future<void> restoreServerTrashItem(String id) async {}
  @override
  Future<String> createServerChannel(
    String serverId, {
    required String name,
    required String kind,
    String? categoryId,
  }) async => 'channel-id';
  @override
  Future<String> createServerCategory(String serverId, String name) async =>
      'category-id';
  @override
  Future<void> renameServerCategory(String categoryId, String name) async {}
  @override
  Future<void> updateServerChannel(
    String channelId, {
    String? name,
    String? topic,
    String? categoryId,
    bool? isPrivate,
    List<String>? allowedRoles,
    bool? readOnly,
    List<String>? postRoles,
    int? slowmode,
    bool? stage,
    bool? noImages,
    bool? noGifs,
    int? reactionSlowmode,
    bool? suggestions,
  }) async {}
  @override
  Future<void> saveChannelOverrides({
    required String serverId,
    required String channelId,
    required List<YapinChannelOverride> overrides,
  }) async {}
  @override
  Future<void> deleteServerChannel(String channelId) async {}
  @override
  Future<Set<String>> fetchParticipatedThreadIds(
    Iterable<String> threadIds,
  ) async => {};

  @override
  Future<List<YapinForumPost>> fetchChannelThreads(String channelId) async =>
      const [];

  @override
  Future<List<YapinForumPost>> fetchForumPosts(
    String forumId, {
    required YapinForumSort sort,
    required String query,
    required List<String> tagIds,
    YapinForumPost? before,
  }) async => const [];

  @override
  Future<String> createThread({
    required String parentChannelId,
    required String title,
    required String content,
    List<String> tagIds = const [],
    String? starterMessageId,
  }) async => 'thread-1';
  @override
  Future<void> deleteServerCategory(String categoryId) async {}
  @override
  Future<void> setServerChannelLayout(
    String serverId, {
    required List<String> channelIds,
    required List<String?> channelCategoryIds,
    required List<String> categoryIds,
  }) async {}
  @override
  Future<Map<String, dynamic>> fetchServerLobby(String serverId) async => {};
  @override
  Future<Map<String, dynamic>> fetchServerLobbyContent(
    String serverId, {
    required bool includeFeed,
    required List<String> boardKinds,
    required bool includeGiveaways,
  }) async => const {};

  @override
  Future<void> setServerLobbyEnabled(String serverId, bool enabled) async {}
  @override
  Future<Map<String, dynamic>> saveServerLobby(
    String serverId,
    Map<String, dynamic> config,
  ) async => config;

  @override
  Future<YapinOnboardingConfig> fetchServerOnboarding(String serverId) async =>
      const YapinOnboardingConfig();
  @override
  Future<void> saveServerOnboarding(
    String serverId,
    YapinOnboardingConfig config,
  ) async {}

  @override
  Future<List<YapinServerEvent>> fetchServerEvents(String serverId) async => [];
  @override
  Future<YapinServerEvent> saveServerEvent(
    String serverId,
    String? eventId,
    Map<String, dynamic> data,
  ) => throw UnimplementedError();
  @override
  Future<void> setEventInterest(String eventId, bool interested) async {}
  @override
  Future<void> performEventAction(String eventId, String action) async {}

  final StreamController<RealtimeEvent> eventCtrl =
      StreamController<RealtimeEvent>.broadcast();
  final StreamController<RealtimeConnectionState> connCtrl =
      StreamController<RealtimeConnectionState>.broadcast();

  bool failNextSend = false;
  bool failNextProfileUpdate = false;
  bool failNextMute = false;
  bool failNextBlock = false;
  List<YapinServer> serverFixture = const <YapinServer>[
    YapinServer(id: 's1', name: 'Server One', ownerId: 'u-2'),
  ];
  Completer<UploadedAttachment>? attachmentUploadCompleter;
  BootstrapPayload? bootstrapOverride;
  Map<String, List<YapinChannelOverride>> channelOverridesFixture =
      const <String, List<YapinChannelOverride>>{};
  Set<String> lastTopics = <String>{};
  Completer<void>? readBarrier;
  final List<String> markedRead = <String>[];
  final List<String> sentPresences = <String>[];
  final List<Map<String, dynamic>> reactionCalls = <Map<String, dynamic>>[];
  int dmCounter = 1;
  List<YapinMessage>? messageFixture;
  List<YapinProfile> pageProfileFixture = const <YapinProfile>[];
  ServerMembersSnapshot Function(String serverId)? fetchServerMembersOverride;
  final List<DateTime?> messageCursors = <DateTime?>[];

  @override
  bool get isDemo => false;

  @override
  String get currentUserId => 'u-me';

  @override
  Future<BootstrapPayload> bootstrap({String? openServerId}) async {
    final override = bootstrapOverride;
    if (override != null) return override;
    return BootstrapPayload(
      profiles: const <String, YapinProfile>{
        'u-me': YapinProfile(id: 'u-me', username: 'me', displayName: 'Me'),
        'u-2': YapinProfile(id: 'u-2', username: 'alex', displayName: 'Alex'),
      },
      servers: serverFixture,
      categories: const <ChannelCategory>[
        ChannelCategory(id: 'cat1', serverId: 's1', name: 'Main', position: 0),
      ],
      channels: const <YapinChannel>[
        YapinChannel(
          id: 'c1',
          kind: 'text',
          name: 'general',
          serverId: 's1',
          categoryId: 'cat1',
          position: 0,
        ),
        YapinChannel(
          id: 'c2',
          kind: 'text',
          name: 'random',
          serverId: 's1',
          categoryId: 'cat1',
          position: 1,
        ),
        YapinChannel(
          id: 'v1',
          kind: 'voice',
          name: 'Voice',
          serverId: 's1',
          categoryId: 'cat1',
          position: 2,
        ),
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
          YapinRole(
            id: 'r-staff',
            serverId: 's1',
            name: 'Staff',
            color: '#60A5FA',
            position: 20,
          ),
          YapinRole(
            id: 'r-mod',
            serverId: 's1',
            name: 'Mod',
            color: '#34D399',
            position: 10,
          ),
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
    messageCursors.add(before);
    final fixture = messageFixture;
    if (fixture != null) {
      final page =
          fixture
              .where(
                (message) =>
                    message.channelId == channelId &&
                    (before == null || message.createdAt.isBefore(before)),
              )
              .toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return ChannelMessagesPage(
        messages: page.take(limit).toList(),
        profiles: pageProfileFixture,
        reactions: const <YapinReaction>[],
      );
    }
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
      profiles: pageProfileFixture,
      reactions: const <YapinReaction>[],
    );
  }

  @override
  Future<UploadedAttachment> uploadAndScanAttachment({
    required String localPath,
    required String name,
    required String mime,
    String? serverId,
    bool voiceMessage = false,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0.42);
    final pending = attachmentUploadCompleter;
    if (pending != null) return pending.future;
    onProgress?.call(1);
    return UploadedAttachment(
      path: 'u-me/test/$name',
      name: name,
      size: 100,
      mime: mime,
    );
  }

  @override
  Future<YapinMessage> sendMessage({
    required String id,
    required String channelId,
    required String authorId,
    required String content,
    String? replyToId,
    UploadedAttachment? attachment,
    double? voiceSecs,
    String? voiceWave,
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
      attachmentPath: attachment?.path,
      attachmentName: attachment?.name,
      attachmentSize: attachment?.size,
      voiceSecs: voiceSecs,
      voiceWave: voiceWave,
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
  Future<void> setMessagePinned(
    String messageId, {
    required bool pinned,
  }) async {}

  @override
  Future<void> toggleReaction({
    required String messageId,
    required String emoji,
    required bool add,
    required String userId,
    bool superReaction = false,
  }) async {
    reactionCalls.add(<String, dynamic>{
      'messageId': messageId,
      'emoji': emoji,
      'add': add,
      'userId': userId,
      'super': superReaction,
    });
  }

  @override
  Future<String> openOrCreateDm(String otherUserId) async {
    if (otherUserId == 'u-2') return 'dm1';
    dmCounter++;
    return 'dm$dmCounter';
  }

  @override
  Future<List<YapinProfile>> fetchProfiles(List<String> userIds) async {
    return const <YapinProfile>[];
  }

  @override
  Future<List<YapinCommunityCosmetic>> fetchCommunityCosmetics(
    YapinCosmeticKind kind,
  ) async => const [];

  @override
  Future<YapinProfile> updateProfile({
    String? displayName,
    String? pronouns,
    String? bio,
    String? customStatus,
    String? accentColor,
    String? accentColor2,
    String? avatarPath,
    String? bannerPath,
    String? profileEffect,
    String? avatarDeco,
    YapinNameStyle? nameStyle,
    String? nameBanner,
  }) async {
    if (failNextProfileUpdate) {
      failNextProfileUpdate = false;
      throw Exception('permission denied for table profiles');
    }
    return YapinProfile(
      id: 'u-me',
      username: 'me',
      displayName: displayName ?? 'Me',
      pronouns: pronouns,
      bio: bio ?? '',
      customStatus: customStatus,
      accentColor: accentColor,
      accentColor2: accentColor2,
      avatarPath: avatarPath,
      bannerPath: bannerPath,
      profileEffect: profileEffect,
      avatarDeco: avatarDeco,
      nameStyle: nameStyle,
      nameBanner: nameBanner,
    );
  }

  @override
  Future<void> markRead(String channelId) async {
    markedRead.add(channelId);
    await readBarrier?.future;
  }

  @override
  Future<void> noteDevice(String deviceId) async {}

  List<YapinServerFolder> savedFolders = <YapinServerFolder>[];
  List<String> savedServerOrder = <String>[];
  bool failSaveFolders = false;
  final Set<String> mutedServers = <String>{};
  final Set<String> mutedChannels = <String>{};

  @override
  Future<List<YapinServerFolder>> fetchServerFolders() async => savedFolders;

  @override
  Future<void> saveServerFolders(List<YapinServerFolder> folders) async {
    if (failSaveFolders) throw StateError('save failed');
    savedFolders = List<YapinServerFolder>.from(folders);
  }

  @override
  Future<void> saveServerOrder(List<String> serverIds) async {
    savedServerOrder = List<String>.from(serverIds);
  }

  @override
  Future<String> getOrCreateServerInvite(String serverId) async =>
      'https://www.yapin.gg/invite/testcode';

  @override
  Future<void> setChannelMuted(String channelId, bool muted) async {
    if (failNextMute) {
      failNextMute = false;
      throw Exception('mute failed');
    }
    if (muted) {
      mutedChannels.add(channelId);
    } else {
      mutedChannels.remove(channelId);
    }
  }

  @override
  Future<void> setServerMuted(String serverId, bool muted) async {
    if (muted) {
      mutedServers.add(serverId);
    } else {
      mutedServers.remove(serverId);
    }
  }

  @override
  Future<ServerNotificationSettings> fetchServerNotificationSettings() async =>
      const ServerNotificationSettings();

  @override
  Future<void> setServerNotificationLevel(
    String serverId,
    String? level,
  ) async {}

  @override
  Future<void> setServerNotificationSuppression(
    String serverId, {
    required bool everyone,
    required bool roles,
  }) async {}

  @override
  Future<DateTime?> setServerMuteDuration(
    String serverId,
    int? minutes,
  ) async => null;

  @override
  Future<void> leaveServer(String serverId) async {}

  @override
  Future<void> updateServerIdentity(
    String serverId, {
    required String name,
    String? iconPath,
  }) async {}

  @override
  Future<void> setServerVerificationLevel(String serverId, int level) async {}

  @override
  Future<void> setServerJoinApply(
    String serverId, {
    required bool enabled,
    required List<String> questions,
  }) async {}

  @override
  Future<void> setServerDiscovery(
    String serverId, {
    required bool discoverable,
    required String description,
    required List<String> tags,
  }) async {}

  @override
  Future<void> setServerLinks(String serverId, List<ServerLink> links) async {}

  @override
  Future<void> setServerBanner(
    String serverId, {
    String? bannerPath,
    double x = 50,
    double y = 50,
    double zoom = 1.0,
  }) async {}

  @override
  Future<void> kickMember(String serverId, String userId) async {}

  @override
  Future<void> banMember(
    String serverId,
    String userId, {
    String? reason,
  }) async {}

  @override
  Future<void> unbanMember(String serverId, String userId) async {}

  @override
  Future<void> timeoutMember(
    String serverId,
    String userId, {
    required int minutes,
    String? reason,
  }) async {}

  @override
  Future<void> assignMemberRole(
    String serverId,
    String userId,
    String roleId,
  ) async {}

  @override
  Future<void> removeMemberRole(
    String serverId,
    String userId,
    String roleId,
  ) async {}

  @override
  Future<void> setMemberNickname(
    String serverId,
    String userId,
    String nickname,
  ) async {}

  @override
  Future<YapinRole> createRole(
    String serverId, {
    required String name,
    String? color,
    int position = 1,
    Map<String, dynamic> perms = const <String, dynamic>{},
  }) async => YapinRole(
    id: 'r-new',
    serverId: serverId,
    name: name,
    color: color,
    position: position,
    perms: perms,
  );

  @override
  Future<void> updateRole(YapinRole role) async {}

  @override
  Future<void> deleteRole(String roleId) async {}

  @override
  Future<void> reorderRoles(String serverId, List<String> roleIds) async {}

  @override
  Future<void> setEveryonePerms(
    String serverId,
    Map<String, dynamic> perms,
  ) async {}

  @override
  Future<List<YapinServerBan>> fetchServerBans(String serverId) async =>
      const <YapinServerBan>[];

  @override
  Future<List<YapinServerTimeout>> fetchServerTimeouts(String serverId) async =>
      const <YapinServerTimeout>[];

  @override
  Future<List<YapinAuditEntry>> fetchAuditLog(String serverId) async =>
      const <YapinAuditEntry>[];

  @override
  Future<List<YapinServerInvite>> fetchServerInvites(String serverId) async =>
      const <YapinServerInvite>[];

  @override
  Future<YapinServerInvite> createServerInviteLink(String serverId) async =>
      YapinServerInvite(code: 'abc', serverId: serverId);

  @override
  Future<YapinServerInvite> createSkipApplyInvite(String serverId) async =>
      YapinServerInvite(code: 'skip', serverId: serverId, skipApply: true);

  @override
  Future<void> setVanityInvite(String serverId, String code) async {}

  @override
  Future<void> deleteServerInvite(String code) async {}

  @override
  Future<List<YapinEmoji>> fetchEmojisByIds(List<String> ids) async =>
      const <YapinEmoji>[];

  @override
  Future<List<YapinEmoji>> fetchServerEmojis(String serverId) async =>
      const <YapinEmoji>[];
  @override
  Future<YapinEmoji> createServerEmoji(
    String serverId, {
    required String name,
    required String path,
    required bool animated,
  }) async => YapinEmoji(
    id: 'e1',
    name: name,
    path: path,
    serverId: serverId,
    animated: animated,
  );
  @override
  Future<void> renameServerEmoji(String emojiId, String name) async {}
  @override
  Future<void> deleteServerEmoji(String emojiId) async {}
  @override
  Future<YapinSticker> createServerSticker(
    String serverId, {
    required String name,
    required String path,
    required bool animated,
  }) async => YapinSticker(
    id: 'st1',
    name: name,
    path: path,
    serverId: serverId,
    animated: animated,
  );
  @override
  Future<void> renameServerSticker(String stickerId, String name) async {}
  @override
  Future<void> deleteServerSticker(String stickerId) async {}

  @override
  Future<List<YapinSticker>> fetchStickers({List<String>? stickerIds}) async =>
      const <YapinSticker>[];

  @override
  Future<List<YapinGif>> searchGifs(String query) async => const <YapinGif>[];

  @override
  Future<YapinInviteCard?> fetchInviteCard(String code) async => null;

  @override
  Future<String> joinServerByInvite(String code) async => 's1';

  @override
  Future<YapinServer?> fetchPublicServerById(String serverId) async => null;

  @override
  Future<YapinServer?> fetchServerTagInfo(String serverId) async => null;

  @override
  Future<List<YapinServer>> fetchDiscoverableServers({
    String query = '',
  }) async => const <YapinServer>[];

  @override
  Future<List<YapinCommunityBot>> fetchCommunityBots({
    String query = '',
    String category = '',
    String sort = 'popular',
    int offset = 0,
  }) async => const <YapinCommunityBot>[];

  @override
  Future<List<YapinBotServerTarget>> fetchBotAddTargets(String botId) async =>
      const <YapinBotServerTarget>[];

  @override
  Future<void> addCommunityBot({
    required String botId,
    required String serverId,
  }) async {}

  @override
  Future<List<YapinServerBot>> fetchServerBots(String serverId) async =>
      const <YapinServerBot>[];

  @override
  Future<void> setServerBot(
    String serverId,
    String bot,
    bool enabled,
    Map<String, dynamic> config,
  ) async {}

  @override
  Future<YapinServer> createServer({
    required String name,
    String description = '',
    YapinServerTemplate template = YapinServerTemplate.blank,
    String? iconPath,
  }) async =>
      YapinServer(id: 'created-server', name: name, ownerId: currentUserId);

  @override
  Future<void> joinPublicServer(String serverId) async {}

  @override
  Future<String?> pressMessageButton(String messageId, String customId) async =>
      null;

  @override
  Future<List<YapinInteractionReply>> fetchInteractionReplies(
    String interactionId,
  ) async => const <YapinInteractionReply>[];

  @override
  Future<List<YapinPoll>> fetchChannelPolls(String channelId) async =>
      const <YapinPoll>[];

  @override
  Future<void> createPoll(
    String channelId, {
    required String question,
    required List<String> options,
    bool multi = false,
    int? hours,
  }) async {}

  @override
  Future<YapinPoll?> votePoll(String pollId, List<String> optionIds) async =>
      null;

  @override
  Future<List<YapinCommand>> fetchServerCommands(String serverId) async =>
      const <YapinCommand>[];

  @override
  Future<void> runBotCommand({
    required String channelId,
    required String botId,
    required String commandName,
    required String args,
  }) async {}

  @override
  Future<YapinMutuals> fetchMutuals(String otherUserId) async =>
      const YapinMutuals();

  @override
  Future<void> setUserBlocked(String userId, {required bool blocked}) async {
    if (failNextBlock) {
      failNextBlock = false;
      throw Exception('block failed');
    }
  }

  final Map<String, String> fakeFriends = <String, String>{};
  bool failNextFriendAction = false;
  bool failNextDmWithCaptcha = false;

  @override
  Future<String> uploadMediaAsset({
    required String bucket,
    required String localPath,
    required String name,
    required String mime,
  }) async => '$bucket/$name';

  @override
  Future<Map<String, String>> fetchFriendships() async =>
      Map<String, String>.from(fakeFriends);

  @override
  Future<void> sendFriendRequest({
    required String targetUsername,
    String? note,
  }) async {
    if (failNextFriendAction) {
      failNextFriendAction = false;
      throw Exception('user not found');
    }
    fakeFriends['u-$targetUsername'] = 'outgoing';
  }

  @override
  Future<void> respondFriendRequest({
    required String otherUserId,
    required bool accept,
  }) async {
    if (failNextFriendAction) {
      failNextFriendAction = false;
      throw Exception('friend rpc failed');
    }
    if (accept) {
      fakeFriends[otherUserId] = 'accepted';
    } else {
      fakeFriends.remove(otherUserId);
    }
  }

  @override
  Future<void> removeFriend(String otherUserId) async {
    if (failNextFriendAction) {
      failNextFriendAction = false;
      throw Exception('remove failed');
    }
    fakeFriends.remove(otherUserId);
  }

  @override
  Future<String> openSelfChat() async => 'dm-self';

  @override
  Future<YapinChannel> createGroupDm({
    required List<String> memberIds,
    String? name,
    String? iconPath,
  }) async {
    dmCounter++;
    return YapinChannel(
      id: 'grp-$dmCounter',
      kind: 'group',
      name: name,
      iconPath: iconPath,
      memberIds: <String>['u-me', ...memberIds],
      lastMessageAt: DateTime.utc(2026, 12, 29, 5, 0),
    );
  }

  @override
  Future<void> updateGroupDm({
    required String channelId,
    String? name,
    String? iconPath,
  }) async {}

  @override
  Future<void> addGroupMembers({
    required String channelId,
    required List<String> memberIds,
  }) async {}

  @override
  Future<void> removeGroupMember({
    required String channelId,
    required String userId,
  }) async {}

  @override
  Future<void> leaveGroupDm({
    required String channelId,
    bool block = false,
  }) async {}

  @override
  Future<ServerMembersSnapshot> fetchServerMembers(String serverId) async {
    final override = fetchServerMembersOverride;
    if (override != null) return override(serverId);
    return const ServerMembersSnapshot(memberIds: <String>['u-me', 'u-2']);
  }

  @override
  Future<Map<String, List<YapinChannelOverride>>> fetchChannelOverrides(
    List<String> serverIds,
  ) async => channelOverridesFixture;

  @override
  Future<List<String>> searchServerMembers(
    String serverId,
    String query,
  ) async => const <String>['u-2'];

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
  void sendPresence(String status) {
    sentPresences.add(status);
  }

  @override
  void askPresence({required List<String> ids, String? serverId}) {}

  @override
  Future<Map<String, String>> fetchWhoOnline({
    String? serverId,
    List<String> extraIds = const <String>[],
  }) async {
    return const <String, String>{'u-2': 'online'};
  }

  @override
  Future<void> sendHeartbeat(String status) async {}

  @override
  Future<String?> fetchMyStatusPref() async => 'online';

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
  test(
    'caps retained profiles while keeping essential and active ones',
    () async {
      final total = WorkspaceController.maxRetainedProfiles + 600;
      final fakeRepo = _FakeWorkspaceRepo()
        ..pageProfileFixture = List<YapinProfile>.generate(
          total,
          (i) => YapinProfile(id: 'u-p$i', username: 'user_$i'),
        );
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(fakeRepo),
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
        ],
      );
      addTearDown(container.dispose);

      container.read(workspaceControllerProvider);
      await _pumpMicrotasks();

      final state = container.read(workspaceControllerProvider);
      expect(
        state.profiles.length,
        lessThanOrEqualTo(WorkspaceController.maxRetainedProfiles),
      );
      // Essential profiles survive pruning.
      expect(state.profiles.containsKey('u-me'), isTrue);
      expect(state.profiles.containsKey('u-2'), isTrue);
      // Oldest non-essential profiles are evicted first.
      expect(state.profiles.containsKey('u-p0'), isFalse);
      expect(state.profiles.containsKey('u-p${total - 1}'), isTrue);
    },
  );

  test('retains only the most recently used server member lists', () async {
    final servers = List<YapinServer>.generate(
      WorkspaceController.maxRetainedServerMemberLists + 2,
      (i) => YapinServer(id: 's-$i', name: 'Server $i', ownerId: 'u-me'),
    );
    final members = <String, List<String>>{
      for (final server in servers)
        server.id: <String>['u-me', 'u-${server.id}'],
    };
    final fakeRepo = _FakeWorkspaceRepo()
      ..fetchServerMembersOverride = ((serverId) => ServerMembersSnapshot(
        loaded: true,
        memberIds: <String>['u-me', 'u-$serverId'],
      ))
      ..bootstrapOverride = BootstrapPayload(
        profiles: const <String, YapinProfile>{
          'u-me': YapinProfile(id: 'u-me', username: 'me', displayName: 'Me'),
        },
        servers: servers,
        categories: const <ChannelCategory>[],
        channels: const <YapinChannel>[],
        dmChannels: const <YapinChannel>[],
        membersByServer: members,
        memberNicknames: <String, Map<String, String>>{
          for (final server in servers)
            server.id: <String, String>{'u-me': 'Me'},
        },
        memberRolesByServer: <String, Map<String, List<String>>>{
          for (final server in servers)
            server.id: <String, List<String>>{
              'u-me': <String>['r-${server.id}'],
            },
        },
        rolesByServer: const <String, List<YapinRole>>{},
        friends: const <String, String>{},
        blockedIds: const <String>{},
        unreadByChannel: const <String, int>{},
        mentionsByChannel: const <String, int>{},
        mutedChannelIds: const <String>{},
        featureFlags: const <String>{},
      );
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
        pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();
    var state = container.read(workspaceControllerProvider);
    expect(
      state.membersByServer.length,
      WorkspaceController.maxRetainedServerMemberLists,
    );
    expect(
      state.memberNicknames.length,
      WorkspaceController.maxRetainedServerMemberLists,
    );
    expect(
      state.memberRolesByServer.length,
      WorkspaceController.maxRetainedServerMemberLists,
    );
    expect(state.membersByServer.containsKey('s-0'), isTrue);
    expect(state.membersByServer.containsKey('s-5'), isFalse);

    await container
        .read(workspaceControllerProvider.notifier)
        .selectServer('s-5');
    await _pumpMicrotasks();
    state = container.read(workspaceControllerProvider);
    expect(
      state.membersByServer.length,
      WorkspaceController.maxRetainedServerMemberLists,
    );
    expect(
      state.memberRolesByServer.length,
      lessThanOrEqualTo(WorkspaceController.maxRetainedServerMemberLists),
    );
    expect(
      state.commandsByServer.length,
      lessThanOrEqualTo(WorkspaceController.maxRetainedServerMemberLists),
    );
    expect(state.membersByServer.containsKey('s-5'), isTrue);
    expect(state.membersByServer.containsKey('s-3'), isFalse);
    expect(state.memberRolesByServer.containsKey('s-3'), isFalse);
  });

  test('loads message history one page at a time on demand', () async {
    final fakeRepo = _FakeWorkspaceRepo()
      ..messageFixture = List<YapinMessage>.generate(
        123,
        (index) => YapinMessage(
          id: 'm-$index',
          channelId: 'c1',
          authorId: 'u-2',
          content: 'Message $index',
          createdAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: index)),
        ),
      );
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
        pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();

    var state = container.read(workspaceControllerProvider);
    expect(state.activeMessages, hasLength(50));
    expect(state.hasMoreByChannel['c1'], isTrue);
    expect(fakeRepo.messageCursors, hasLength(1));
    expect(fakeRepo.messageCursors.first, isNull);

    await container
        .read(workspaceControllerProvider.notifier)
        .loadMessages('c1', older: true);
    state = container.read(workspaceControllerProvider);
    expect(state.activeMessages, hasLength(100));
    expect(state.hasMoreByChannel['c1'], isTrue);
    expect(fakeRepo.messageCursors, hasLength(2));

    await container
        .read(workspaceControllerProvider.notifier)
        .loadMessages('c1', older: true);
    state = container.read(workspaceControllerProvider);
    expect(state.activeMessages, hasLength(123));
    expect(state.hasMoreByChannel['c1'], isFalse);
    expect(fakeRepo.messageCursors, hasLength(3));

    fakeRepo.messageFixture = List.generate(
      450,
      (i) => YapinMessage(
        id: 'older-$i',
        channelId: 'c1',
        authorId: 'u-2',
        content: 'Old message',
        createdAt: DateTime.utc(2025, 1, 1, 0, i),
      ),
    );
    final controller = container.read(workspaceControllerProvider.notifier);
    await controller.loadMessages('c1', older: true, limit: 450);
    expect(
      container.read(workspaceControllerProvider).activeMessages.first.id,
      'older-0',
    );
    await controller.selectChannel('c2');
    expect(
      container.read(workspaceControllerProvider).messagesByChannel['c1'],
      hasLength(WorkspaceController.maxMessagesPerInactiveChannel),
    );
  });

  test(
    'live message in unopened channel does not skip loading history on open',
    () async {
      final fakeRepo = _FakeWorkspaceRepo()
        ..messageFixture = List<YapinMessage>.generate(
          5,
          (index) => YapinMessage(
            id: 'c2-m-$index',
            channelId: 'c2',
            authorId: 'u-2',
            content: 'History $index',
            createdAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: index)),
          ),
        );
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(fakeRepo),
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
        ],
      );
      addTearDown(container.dispose);

      container.read(workspaceControllerProvider);
      await _pumpMicrotasks();

      fakeRepo.eventCtrl.add(
        RtMessageEvent(
          operation: 'INSERT',
          record: <String, dynamic>{
            'id': 'c2-live',
            'channel_id': 'c2',
            'author_id': 'u-2',
            'content': 'Live ping',
            'created_at': DateTime.utc(2026, 12, 2).toIso8601String(),
          },
        ),
      );
      await _pumpMicrotasks();

      expect(
        container.read(workspaceControllerProvider).messagesByChannel['c2'],
        hasLength(1),
      );

      await container
          .read(workspaceControllerProvider.notifier)
          .selectChannel('c2');
      final loaded =
          container.read(workspaceControllerProvider).messagesByChannel['c2'] ??
          const <YapinMessage>[];
      expect(loaded, hasLength(6));
      expect(loaded.any((m) => m.id == 'c2-m-0'), isTrue);
      expect(loaded.any((m) => m.id == 'c2-live'), isTrue);
    },
  );

  test(
    'markChannelRead clears unread without switching active channel',
    () async {
      final fakeRepo = _FakeWorkspaceRepo();
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(fakeRepo),
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
        ],
      );
      addTearDown(container.dispose);

      container.read(workspaceControllerProvider);
      await _pumpMicrotasks();

      expect(container.read(workspaceControllerProvider).activeChannelId, 'c1');
      expect(
        container.read(workspaceControllerProvider).unreadByChannel['c2'],
        3,
      );

      container
          .read(workspaceControllerProvider.notifier)
          .markChannelRead('c2');
      expect(container.read(workspaceControllerProvider).activeChannelId, 'c1');
      expect(
        container
            .read(workspaceControllerProvider)
            .unreadByChannel
            .containsKey('c2'),
        isFalse,
      );
      expect(fakeRepo.markedRead, contains('c2'));
    },
  );

  test(
    'workspaceRepositoryProvider preserves instance across token refresh',
    () async {
      final now = DateTime.utc(2026, 12, 29, 12, 0);
      String makeJwt(String sub) {
        final h = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
        final p = base64Url.encode(
          utf8.encode(
            jsonEncode(<String, dynamic>{'sub': sub, 'exp': 2000000000}),
          ),
        );
        return '$h.$p.sig';
      }

      final storage = InMemorySessionStorage(
        initialSession: YapinSession(
          accessToken: makeJwt('u-1'),
          refreshToken: 'ref-1',
          expiresAt: now.add(const Duration(hours: 1)),
          user: const YapinUser(id: 'u-1'),
        ),
      );
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = _StaticAuthAdapter(
          (_) => ResponseBody.fromString(
            jsonEncode(<String, dynamic>{
              'access_token': makeJwt('u-1'),
              'refresh_token': 'ref-2',
              'expires_at':
                  now.add(const Duration(hours: 2)).millisecondsSinceEpoch ~/
                  1000,
              'user': <String, dynamic>{'id': 'u-1'},
            }),
            200,
            headers: const <String, List<String>>{
              Headers.contentTypeHeader: <String>[Headers.jsonContentType],
            },
          ),
        );
      addTearDown(dio.close);

      final container = ProviderContainer(
        overrides: [
          sessionStorageProvider.overrideWithValue(storage),
          yapinAuthClientProvider.overrideWithValue(
            YapinAuthClient(dio: dio, clock: () => now),
          ),
          authClockProvider.overrideWithValue(() => now),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).restoreSession();
      final repoBefore = container.read(workspaceRepositoryProvider);
      expect(repoBefore, isNotNull);

      final refreshedToken = await container
          .read(authControllerProvider.notifier)
          .refreshActiveSession();
      expect(refreshedToken, isNotNull);
      final repoAfter = container.read(workspaceRepositoryProvider);
      expect(identical(repoBefore, repoAfter), isTrue);
    },
  );

  test('rolls back optimistic mute and block updates on error', () async {
    final fakeRepo = _FakeWorkspaceRepo();
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
        pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();

    final ctrl = container.read(workspaceControllerProvider.notifier);
    fakeRepo.failNextMute = true;
    await ctrl.toggleChannelMuted('c2');
    expect(
      container.read(workspaceControllerProvider).mutedChannelIds,
      isNot(contains('c2')),
    );

    fakeRepo.failNextBlock = true;
    await ctrl.toggleBlockUser('u-2');
    expect(
      container.read(workspaceControllerProvider).blockedUserIds,
      isNot(contains('u-2')),
    );
  });

  test(
    'bootstraps, selects channels, clears unread, and syncs RT topics',
    () async {
      final fakeRepo = _FakeWorkspaceRepo();
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(fakeRepo),
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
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
      expect(
        fakeRepo.lastTopics,
        containsAll(<String>['all', 'user:u-me', 'server:s1', 'chan:c1']),
      );

      // Voice channel selection highlights the room without loading messages.
      await container
          .read(workspaceControllerProvider.notifier)
          .selectChannel('v1');
      expect(container.read(workspaceControllerProvider).activeChannelId, 'v1');
      expect(
        container.read(workspaceControllerProvider).activeChannel?.isVoice,
        isTrue,
      );
      expect(fakeRepo.lastTopics, isNot(contains('chan:v1')));

      // Switching to unread channel marks it read and populates unread banner
      await container
          .read(workspaceControllerProvider.notifier)
          .selectChannel('c2');
      state = container.read(workspaceControllerProvider);
      expect(state.activeChannelId, 'c2');
      expect(state.unreadByChannel.containsKey('c2'), isFalse);
      expect(state.activeUnreadBannerCount, 3);
      expect(fakeRepo.markedRead, contains('c2'));
      expect(fakeRepo.lastTopics, contains('chan:c2'));

      // Primary role picks highest position role
      expect(state.primaryRoleForMember('s1', 'u-2')?.name, 'Staff');

      // Dismissing unread banner clears it
      container
          .read(workspaceControllerProvider.notifier)
          .dismissUnreadBanner();
      expect(
        container.read(workspaceControllerProvider).activeUnreadBannerCount,
        0,
      );

      // Search query filters active messages by content or author
      container
          .read(workspaceControllerProvider.notifier)
          .setMessageSearchQuery('alex');
      expect(
        container.read(workspaceControllerProvider).filteredActiveMessages,
        hasLength(1),
      );
      container
          .read(workspaceControllerProvider.notifier)
          .setMessageSearchQuery('nonexistent');
      expect(
        container.read(workspaceControllerProvider).filteredActiveMessages,
        isEmpty,
      );
      container
          .read(workspaceControllerProvider.notifier)
          .setMessageSearchQuery('');
    },
  );

  test(
    'supports optimistic send, failure retry, discard, edit, delete, reactions',
    () async {
      final fakeRepo = _FakeWorkspaceRepo();
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(fakeRepo),
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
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
      await ctrl.editMessage(
        messageId: sentMsg.id,
        channelId: 'c1',
        newContent: 'edited!',
      );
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
        container
            .read(workspaceControllerProvider)
            .reactionsByMessage[sentMsg.id],
        hasLength(1),
      );
      await ctrl.deleteMessage(messageId: sentMsg.id, channelId: 'c1');
      expect(
        container
            .read(workspaceControllerProvider)
            .activeMessages
            .any((m) => m.id == sentMsg.id),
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
        container
            .read(workspaceControllerProvider)
            .activeMessages
            .any((m) => m.id == failedMsg.id),
        isFalse,
      );
    },
  );

  test(
    'shows an attachment message immediately with live upload progress',
    () async {
      final fakeRepo = _FakeWorkspaceRepo()
        ..attachmentUploadCompleter = Completer<UploadedAttachment>();
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(fakeRepo),
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
        ],
      );
      addTearDown(container.dispose);

      container.read(workspaceControllerProvider);
      await _pumpMicrotasks();
      final controller = container.read(workspaceControllerProvider.notifier);
      final send = controller.sendMessageWithAttachment(
        const PickedLocalFile(
          path: '/tmp/photo.png',
          name: 'photo.png',
          size: 24000,
          mime: 'image/png',
        ),
        caption: 'Here it is',
      );

      await _pumpMicrotasks();
      var pending = container
          .read(workspaceControllerProvider)
          .activeMessages
          .singleWhere((message) => message.attachmentName == 'photo.png');
      expect(pending.content, 'Here it is');
      expect(pending.sendStatus, MessageSendStatus.sending);
      expect(pending.localAttachmentPath, '/tmp/photo.png');
      expect(pending.uploadProgress, 0.42);

      fakeRepo.attachmentUploadCompleter!.complete(
        const UploadedAttachment(
          path: 'u-me/test/photo.png',
          name: 'photo.png',
          size: 24000,
          mime: 'image/png',
        ),
      );
      await send;
      pending = container
          .read(workspaceControllerProvider)
          .activeMessages
          .singleWhere((message) => message.attachmentName == 'photo.png');
      expect(pending.sendStatus, MessageSendStatus.sent);
      expect(pending.attachmentPath, 'u-me/test/photo.png');
      expect(pending.localAttachmentPath, isNull);
    },
  );

  test(
    'reduces live message, unread, reaction, typing, and presence events',
    () async {
      final fakeRepo = _FakeWorkspaceRepo();
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(fakeRepo),
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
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
      fakeRepo.eventCtrl.add(
        const RtServerOrChannelEvent(
          eventType: 'unread',
          table: 'unread',
          operation: 'UPDATE',
          record: <String, dynamic>{
            'channel_id': 'c2',
            'unread': 8,
            'mentions': 3,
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
      fakeRepo.eventCtrl.add(
        const RtServerOrChannelEvent(
          eventType: 'server_members',
          table: 'server_members',
          operation: 'DELETE',
          oldRecord: <String, dynamic>{'server_id': 's1', 'user_id': 'u-2'},
        ),
      );
      await _pumpMicrotasks();

      final state = container.read(workspaceControllerProvider);
      expect(state.presenceByUser['u-2'], 'online');
      expect(state.activeTypingUsers, isEmpty);
      expect(state.unreadByChannel['c2'], 8);
      expect(state.mentionsByChannel['c2'], 3);
      expect(state.activeMessages.last.content, 'live hello');
      expect(state.reactionsByMessage['m-live-1']?.single.emoji, '❤️');
      expect(state.membersByServer['s1'], <String>['u-me']);
    },
  );

  test(
    'live traffic respects retention and coalesces in-flight reads',
    () async {
      final repo = _FakeWorkspaceRepo();
      final container = ProviderContainer.test(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(repo),
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
        ],
      );
      container.read(workspaceControllerProvider);
      await _pumpMicrotasks();
      repo.markedRead.clear();
      repo.readBarrier = Completer<void>();
      void insert(String channel, int i) {
        repo.eventCtrl.add(
          RtMessageEvent(
            operation: 'INSERT',
            record: {
              'id': '$channel-$i',
              'channel_id': channel,
              'author_id': channel == 'c1' ? 'u-2' : 'u-me',
              'content': 'message $i',
              'created_at': DateTime.utc(2027, 1, 1, 0, 0, i).toIso8601String(),
            },
          ),
        );
      }

      for (var i = 0; i < 450; i++) {
        insert('c1', i);
      }
      for (var i = 0; i < 140; i++) {
        insert('c2', i);
      }
      await _pumpMicrotasks();
      var snapshot = container.read(workspaceControllerProvider);
      expect(snapshot.activeMessages, hasLength(400));
      expect(snapshot.activeMessages.first.id, 'c1-50');
      expect(
        snapshot.messagesByChannel['c2'],
        hasLength(WorkspaceController.maxMessagesPerInactiveChannel),
      );
      expect(snapshot.hasMoreByChannel['c2'], isTrue);
      expect(repo.markedRead, ['c1']);
      repo.readBarrier!.complete();
      await _pumpMicrotasks();
      expect(repo.markedRead, ['c1', 'c1']);
      for (var i = 0; i < 40; i++) {
        insert('other-$i', i);
      }
      await _pumpMicrotasks();
      snapshot = container.read(workspaceControllerProvider);
      expect(
        snapshot.messagesByChannel,
        hasLength(WorkspaceController.maxCachedChannels),
      );
      expect(snapshot.activeMessages.last.id, 'c1-449');
      expect(snapshot.hasMoreByChannel.containsKey('c2'), isFalse);
      const typing = RtTypingEvent(
        channelId: 'c1',
        userId: 'u-2',
        username: 'Alex',
      );
      const presence = RtPresenceEvent(
        full: false,
        rows: [
          {'uid': 'u-2', 'st': 'online'},
        ],
      );
      repo.eventCtrl
        ..add(typing)
        ..add(presence);
      await _pumpMicrotasks();
      snapshot = container.read(workspaceControllerProvider);
      repo.eventCtrl
        ..add(typing)
        ..add(presence)
        ..add(const RtReadEvent(channelIds: ['untracked']))
        ..add(
          const RtServerOrChannelEvent(
            eventType: 'unread',
            table: 'unread',
            operation: 'UPDATE',
            record: {'channel_id': 'untracked', 'unread': 0, 'mentions': 0},
          ),
        );
      await _pumpMicrotasks();
      expect(container.read(workspaceControllerProvider), same(snapshot));
    },
  );

  test('applies live super reaction insert, burst upgrade, and delete events', () async {
    final fakeRepo = _FakeWorkspaceRepo();
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
        pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();

    fakeRepo.eventCtrl.add(
      const RtMessageEvent(
        operation: 'INSERT',
        record: <String, dynamic>{
          'id': 'm-super',
          'channel_id': 'c1',
          'author_id': 'u-2',
          'content': 'react to me',
          'created_at': '2026-12-30T12:58:00Z',
        },
      ),
    );
    await _pumpMicrotasks();

    // Regular reaction insert captured live from Yapin.
    fakeRepo.eventCtrl.add(
      const RtReactionEvent(
        operation: 'INSERT',
        record: <String, dynamic>{
          'id': 'r-1',
          'emoji': '🔥',
          'super': false,
          'user_id': 'u-2',
          'message_id': 'm-super',
        },
      ),
    );
    await _pumpMicrotasks();
    var reactions = container
        .read(workspaceControllerProvider)
        .reactionsByMessage['m-super']!;
    expect(reactions, hasLength(1));
    expect(reactions.single.isSuper, isFalse);

    // Upgrading to super only emits reaction_burst (no reactions UPDATE).
    fakeRepo.eventCtrl.add(
      const RtReactionEvent(
        operation: 'INSERT',
        record: <String, dynamic>{
          'id': 'r-1',
          'emoji': '🔥',
          'super': true,
          'user_id': 'u-2',
          'message_id': 'm-super',
        },
      ),
    );
    // Duplicate burst is idempotent.
    fakeRepo.eventCtrl.add(
      const RtReactionEvent(
        operation: 'INSERT',
        record: <String, dynamic>{
          'id': 'r-1',
          'emoji': '🔥',
          'super': true,
          'user_id': 'u-2',
          'message_id': 'm-super',
        },
      ),
    );
    await _pumpMicrotasks();
    reactions = container
        .read(workspaceControllerProvider)
        .reactionsByMessage['m-super']!;
    expect(reactions, hasLength(1));
    expect(reactions.single.id, 'r-1');
    expect(reactions.single.isSuper, isTrue);

    // Deleting a super reaction emits DELETE with old_record carrying id/super.
    fakeRepo.eventCtrl.add(
      const RtReactionEvent(
        operation: 'DELETE',
        record: <String, dynamic>{},
        oldRecord: <String, dynamic>{
          'id': 'r-1',
          'emoji': '🔥',
          'super': true,
          'user_id': 'u-2',
          'message_id': 'm-super',
        },
      ),
    );
    await _pumpMicrotasks();
    expect(
      container.read(workspaceControllerProvider).reactionsByMessage['m-super'],
      isEmpty,
    );

    // Current user adds a super reaction: optimistic, then server confirms.
    final ctrl = container.read(workspaceControllerProvider.notifier);
    await ctrl.toggleReaction(
      messageId: 'm-super',
      emoji: '🔥',
      superReaction: true,
    );
    expect(fakeRepo.reactionCalls.last, <String, dynamic>{
      'messageId': 'm-super',
      'emoji': '🔥',
      'add': true,
      'userId': 'u-me',
      'super': true,
    });
    reactions = container
        .read(workspaceControllerProvider)
        .reactionsByMessage['m-super']!;
    expect(reactions, hasLength(1));
    expect(reactions.single.isSuper, isTrue);

    // Server echo (or reaction_burst upgrade ack) replaces the local id.
    fakeRepo.eventCtrl.add(
      const RtReactionEvent(
        operation: 'INSERT',
        record: <String, dynamic>{
          'id': 'r-2',
          'emoji': '🔥',
          'super': true,
          'user_id': 'u-me',
          'message_id': 'm-super',
        },
      ),
    );
    await _pumpMicrotasks();
    reactions = container
        .read(workspaceControllerProvider)
        .reactionsByMessage['m-super']!;
    expect(reactions, hasLength(1));
    expect(reactions.single.id, 'r-2');
    expect(reactions.single.isSuper, isTrue);

    // Only one super reaction per user/message.
    await ctrl.toggleReaction(
      messageId: 'm-super',
      emoji: '😮',
      superReaction: true,
    );
    expect(fakeRepo.reactionCalls, hasLength(1));
    expect(
      container.read(workspaceControllerProvider).noticeMessage,
      contains('one super reaction'),
    );

    // Tapping the super pill uses the regular delete path.
    await ctrl.toggleReaction(messageId: 'm-super', emoji: '🔥');
    expect(fakeRepo.reactionCalls.last, <String, dynamic>{
      'messageId': 'm-super',
      'emoji': '🔥',
      'add': false,
      'userId': 'u-me',
      'super': false,
    });
    expect(
      container.read(workspaceControllerProvider).reactionsByMessage['m-super'],
      isEmpty,
    );
  });

  test('supports favorites, opening existing/new DMs, profile updates, and presence', () async {
    final fakeRepo = _FakeWorkspaceRepo();
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
        pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();
    final ctrl = container.read(workspaceControllerProvider.notifier);

    // Favorites navigation
    ctrl.selectFavorites();
    var state = container.read(workspaceControllerProvider);
    expect(state.navSection.name, 'favorites');
    expect(state.activeServerId, isNull);

    // Selecting a channel while in favorites keeps favorites section
    await ctrl.selectChannel('c1', keepFavorites: true);
    state = container.read(workspaceControllerProvider);
    expect(state.navSection.name, 'favorites');
    expect(state.activeChannelId, 'c1');

    // Opening existing DM reuses dm1
    await ctrl.openDmWithUser('u-2');
    state = container.read(workspaceControllerProvider);
    expect(state.navSection.name, 'dms');
    expect(state.activeChannelId, 'dm1');
    expect(state.dmChannels, hasLength(1));

    // Opening new DM appends dm2
    await ctrl.openDmWithUser('u-3');
    state = container.read(workspaceControllerProvider);
    expect(state.navSection.name, 'dms');
    expect(state.activeChannelId, 'dm2');
    expect(state.dmChannels, hasLength(2));

    // Updating profile updates state map and returns null on success
    final errOk = await ctrl.updateMyProfile(
      displayName: 'Me Updated',
      pronouns: 'they/them',
      bio: 'Flutter dev',
      customStatus: 'Shipping Piko',
      accentColor: '#10B981',
    );
    expect(errOk, isNull);
    state = container.read(workspaceControllerProvider);
    expect(state.currentProfile?.displayName, 'Me Updated');
    expect(state.currentProfile?.pronouns, 'they/them');
    expect(state.currentProfile?.bio, 'Flutter dev');
    expect(state.currentProfile?.customStatus, 'Shipping Piko');
    expect(state.currentProfile?.accentColor, '#10B981');

    // Failed profile update returns error without clobbering profile or notice
    fakeRepo.failNextProfileUpdate = true;
    final errFail = await ctrl.updateMyProfile(displayName: 'Nope');
    expect(errFail, contains('permission denied'));
    state = container.read(workspaceControllerProvider);
    expect(state.currentProfile?.displayName, 'Me Updated');
    expect(state.noticeMessage, isNull);

    // Updating presence records state & notifies repo
    ctrl.updateMyPresence('dnd');
    state = container.read(workspaceControllerProvider);
    expect(state.presenceByUser['u-me'], 'dnd');
    expect(fakeRepo.sentPresences, <String>['online', 'dnd']);
  });

  test('supports server folders, muting, and markServerRead', () async {
    final fakeRepo = _FakeWorkspaceRepo();
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
        pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();
    final ctrl = container.read(workspaceControllerProvider.notifier);

    await ctrl.addServerToFolder('s1', newFolderName: 'My Folder');
    expect(
      container.read(workspaceControllerProvider).serverFolders,
      hasLength(1),
    );
    expect(fakeRepo.savedFolders.single.name, 'My Folder');

    final folder = container
        .read(workspaceControllerProvider)
        .serverFolders
        .single;
    await ctrl.updateServerFolder(
      folder.copyWith(name: 'Projects', color: '#00AFF4'),
    );
    expect(
      container.read(workspaceControllerProvider).serverFolders.single.name,
      'Projects',
    );
    expect(fakeRepo.savedFolders.single.color, '#00AFF4');

    fakeRepo.failSaveFolders = true;
    final saveError = await ctrl.updateServerFolder(
      folder.copyWith(name: 'Unsaved name'),
    );
    expect(saveError, contains('save failed'));
    expect(container.read(workspaceControllerProvider).noticeMessage, isNull);
    expect(
      container.read(workspaceControllerProvider).serverFolders.single.name,
      'Projects',
    );
    fakeRepo.failSaveFolders = false;

    await ctrl.removeServerFromFolder('s1');
    expect(container.read(workspaceControllerProvider).serverFolders, isEmpty);

    await ctrl.toggleChannelMuted('c2');
    expect(
      container.read(workspaceControllerProvider).mutedChannelIds,
      contains('c2'),
    );
    await ctrl.toggleServerMuted('s1');
    expect(
      container.read(workspaceControllerProvider).mutedServerIds,
      contains('s1'),
    );
    expect(
      container.read(workspaceControllerProvider).unreadCountForServer('s1'),
      0,
    );

    await ctrl.markServerRead('s1');
    expect(
      container.read(workspaceControllerProvider).unreadByChannel,
      isEmpty,
    );
  });

  test('moves servers into, within, and out of server folders', () async {
    final fakeRepo = _FakeWorkspaceRepo()
      ..serverFixture = const <YapinServer>[
        YapinServer(id: 's1', name: 'Server One', ownerId: 'u-2'),
        YapinServer(id: 's2', name: 'Server Two', ownerId: 'u-2'),
        YapinServer(id: 's3', name: 'Server Three', ownerId: 'u-2'),
        YapinServer(id: 's4', name: 'Server Four', ownerId: 'u-2'),
      ]
      ..savedFolders = <YapinServerFolder>[
        const YapinServerFolder(
          id: 'f1',
          name: 'Group',
          serverIds: <String>['s1', 's2'],
        ),
      ];
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
        pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();
    final controller = container.read(workspaceControllerProvider.notifier);

    await controller.moveServer(
      's2',
      targetServerId: 's1',
      targetFolderId: 'f1',
      insertAfter: false,
      createGroup: false,
    );
    expect(
      container
          .read(workspaceControllerProvider)
          .serverFolders
          .single
          .serverIds,
      <String>['s2', 's1'],
    );

    await controller.moveServer(
      's2',
      targetServerId: 's3',
      insertAfter: false,
      createGroup: false,
    );
    expect(
      container
          .read(workspaceControllerProvider)
          .serverFolders
          .single
          .serverIds,
      <String>['s1'],
    );

    await controller.moveServer(
      's3',
      targetFolderId: 'f1',
      insertAfter: true,
      createGroup: false,
    );
    expect(
      container
          .read(workspaceControllerProvider)
          .serverFolders
          .single
          .serverIds,
      <String>['s1', 's3'],
    );
    expect(fakeRepo.savedFolders.single.serverIds, <String>['s1', 's3']);
    expect(
      container
          .read(workspaceControllerProvider)
          .servers
          .map((server) => server.id),
      <String>['s1', 's3', 's2', 's4'],
    );
    expect(fakeRepo.savedServerOrder, <String>['s1', 's3', 's2', 's4']);

    await controller.moveServer(
      's4',
      targetServerId: 's2',
      insertAfter: false,
      createGroup: true,
    );
    final groupedState = container.read(workspaceControllerProvider);
    expect(groupedState.serverFolders, hasLength(2));
    expect(groupedState.serverFolders.last.serverIds, <String>['s4', 's2']);
    expect(fakeRepo.savedFolders.last.serverIds, <String>['s4', 's2']);

    await controller.moveServerFolder(
      groupedState.serverFolders.last.id,
      targetServerId: 's1',
      insertAfter: false,
    );
    expect(
      container
          .read(workspaceControllerProvider)
          .servers
          .map((server) => server.id),
      <String>['s4', 's2', 's1', 's3'],
    );
    expect(fakeRepo.savedServerOrder, <String>['s4', 's2', 's1', 's3']);
  });

  test('allows admin and postRoles in read_only channels, hides private channels, and syncs realtime role updates', () async {
    final fakeRepo = _FakeWorkspaceRepo()
      ..bootstrapOverride = const BootstrapPayload(
        profiles: <String, YapinProfile>{
          'u-me': YapinProfile(id: 'u-me', username: 'me', displayName: 'Me'),
          'u-owner': YapinProfile(
            id: 'u-owner',
            username: 'owner',
            displayName: 'Owner',
          ),
        },
        servers: <YapinServer>[
          YapinServer(id: 's1', name: 'One', ownerId: 'u-owner'),
        ],
        categories: <ChannelCategory>[],
        channels: <YapinChannel>[
          YapinChannel(
            id: 'c-priv',
            kind: 'text',
            name: 'secret',
            serverId: 's1',
            isPrivate: true,
            position: 0,
          ),
          YapinChannel(
            id: 'c-ann',
            kind: 'text',
            name: 'announcements',
            serverId: 's1',
            readOnly: true,
            position: 1,
          ),
        ],
        dmChannels: <YapinChannel>[],
        membersByServer: <String, List<String>>{
          's1': <String>['u-me', 'u-owner'],
        },
        memberNicknames: <String, Map<String, String>>{},
        rolesByServer: <String, List<YapinRole>>{
          's1': <YapinRole>[
            YapinRole(
              id: 'r-admin',
              serverId: 's1',
              name: 'Admin',
              position: 50,
              perms: <String, dynamic>{'administrator': true},
            ),
            YapinRole(
              id: 'r-ann',
              serverId: 's1',
              name: 'Announcer',
              position: 10,
            ),
          ],
        },
        memberRolesByServer: <String, Map<String, List<String>>>{},
        friends: <String, String>{},
        blockedIds: <String>{},
        unreadByChannel: <String, int>{'c-priv': 4, 'c-ann': 2},
        mentionsByChannel: <String, int>{'c-ann': 2},
        mutedChannelIds: <String>{},
        mutedServerIds: <String>{'s1'},
        featureFlags: <String>{},
      );
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(fakeRepo),
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
        pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      ],
    );
    addTearDown(container.dispose);

    container.read(workspaceControllerProvider);
    await _pumpMicrotasks();
    final ctrl = container.read(workspaceControllerProvider.notifier);

    // Private channel is hidden and skipped during initial selection.
    var st = container.read(workspaceControllerProvider);
    expect(st.activeChannelId, 'c-ann');
    expect(st.channelsForServer('s1').map((c) => c.id), <String>['c-ann']);
    expect(st.unreadCountForServer('s1'), 0);
    expect(st.notificationCountForServer('s1'), 2);

    // Regular member cannot send in read_only #announcements.
    final ann = st.channels.firstWhere((c) => c.id == 'c-ann');
    expect(st.canSendInChannel(ann), isFalse);
    expect(st.canReactInChannel(ann), isTrue);
    await ctrl.sendMessage('blocked');
    expect(
      container.read(workspaceControllerProvider).noticeMessage,
      'This channel is read-only.',
    );

    // Realtime channel_post_roles + member_roles unlock posting.
    fakeRepo.eventCtrl.add(
      const RtServerOrChannelEvent(
        eventType: 'roles',
        table: 'channel_post_roles',
        operation: 'INSERT',
        record: <String, dynamic>{'channel_id': 'c-ann', 'role_id': 'r-ann'},
      ),
    );
    fakeRepo.eventCtrl.add(
      const RtServerOrChannelEvent(
        eventType: 'roles',
        table: 'member_roles',
        operation: 'INSERT',
        record: <String, dynamic>{
          'server_id': 's1',
          'user_id': 'u-me',
          'role_id': 'r-ann',
        },
      ),
    );
    await _pumpMicrotasks();
    st = container.read(workspaceControllerProvider);
    expect(
      st.canSendInChannel(st.channels.firstWhere((c) => c.id == 'c-ann')),
      isTrue,
    );

    // Removing announcer and granting administrator still permits posting and reveals private channel.
    fakeRepo.eventCtrl.add(
      const RtServerOrChannelEvent(
        eventType: 'roles',
        table: 'member_roles',
        operation: 'DELETE',
        oldRecord: <String, dynamic>{
          'server_id': 's1',
          'user_id': 'u-me',
          'role_id': 'r-ann',
        },
      ),
    );
    fakeRepo.eventCtrl.add(
      const RtServerOrChannelEvent(
        eventType: 'roles',
        table: 'member_roles',
        operation: 'INSERT',
        record: <String, dynamic>{
          'server_id': 's1',
          'user_id': 'u-me',
          'role_id': 'r-admin',
        },
      ),
    );
    await _pumpMicrotasks();
    st = container.read(workspaceControllerProvider);
    expect(st.channelsForServer('s1').map((c) => c.id), <String>[
      'c-priv',
      'c-ann',
    ]);
    expect(
      st.canSendInChannel(st.channels.firstWhere((c) => c.id == 'c-ann')),
      isTrue,
    );
    expect(
      st.canCreatePollInChannel(st.channels.firstWhere((c) => c.id == 'c-ann')),
      isTrue,
    );
  });

  test(
    'coalesces rapid incremental presence bursts while applying first update immediately',
    () async {
      final fakeRepo = _FakeWorkspaceRepo();
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(fakeRepo),
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
        ],
      );
      addTearDown(container.dispose);

      container.read(workspaceControllerProvider);
      await _pumpMicrotasks();

      var presenceChanges = 0;
      container.listen<Map<String, String>>(
        workspaceControllerProvider.select((s) => s.presenceByUser),
        (_, _) => presenceChanges++,
      );

      // First incremental update publishes synchronously (0 ms latency).
      fakeRepo.eventCtrl.add(
        const RtPresenceEvent(
          rows: <Map<String, dynamic>>[
            <String, dynamic>{'uid': 'u-2', 'st': 'dnd'},
          ],
          full: false,
        ),
      );
      await _pumpMicrotasks();
      expect(presenceChanges, 1);
      expect(
        container.read(workspaceControllerProvider).presenceByUser['u-2'],
        'dnd',
      );

      // Subsequent updates inside the 100 ms window coalesce into one flush.
      for (final status in <String>['idle', 'dnd', 'online']) {
        fakeRepo.eventCtrl.add(
          RtPresenceEvent(
            rows: <Map<String, dynamic>>[
              <String, dynamic>{'uid': 'u-3', 'st': status},
            ],
            full: false,
          ),
        );
      }
      await _pumpMicrotasks();
      expect(presenceChanges, 1);
      expect(
        container.read(workspaceControllerProvider).presenceByUser['u-3'],
        isNull,
      );

      await Future<void>.delayed(const Duration(milliseconds: 140));
      expect(presenceChanges, 2);
      expect(
        container.read(workspaceControllerProvider).presenceByUser['u-3'],
        'online',
      );

      // A full snapshot supersedes any queued incremental update.
      fakeRepo.eventCtrl.add(
        const RtPresenceEvent(
          rows: <Map<String, dynamic>>[
            <String, dynamic>{'uid': 'u-2', 'st': 'idle'},
          ],
          full: false,
        ),
      );
      await _pumpMicrotasks();
      expect(presenceChanges, 3);
      fakeRepo.eventCtrl.add(
        const RtPresenceEvent(
          rows: <Map<String, dynamic>>[
            <String, dynamic>{'uid': 'u-3', 'st': 'idle'},
          ],
          full: false,
        ),
      );
      fakeRepo.eventCtrl.add(
        const RtPresenceEvent(
          rows: <Map<String, dynamic>>[
            <String, dynamic>{'uid': 'u-2', 'st': 'online'},
          ],
          full: true,
        ),
      );
      await _pumpMicrotasks();
      final afterFull = presenceChanges;
      await Future<void>.delayed(const Duration(milliseconds: 140));
      expect(presenceChanges, afterFull);
      expect(
        container.read(workspaceControllerProvider).presenceByUser['u-2'],
        'online',
      );
      expect(
        container.read(workspaceControllerProvider).presenceByUser['u-3'],
        isNull,
      );
    },
  );

  test(
    'applyMemoryBudget and handleMemoryPressure release non-active caches',
    () async {
      final servers = List<YapinServer>.generate(
        5,
        (i) => YapinServer(id: 's-$i', name: 'Server $i', ownerId: 'u-me'),
      );
      final channels = <YapinChannel>[
        for (var i = 0; i < 5; i++)
          YapinChannel(id: 'c-$i', serverId: 's-$i', kind: 'text', name: 'c$i'),
      ];
      final profiles = <String, YapinProfile>{
        'u-me': const YapinProfile(
          id: 'u-me',
          username: 'me',
          displayName: 'Me',
        ),
        for (var i = 0; i < 800; i++)
          'u-$i': YapinProfile(
            id: 'u-$i',
            username: 'user_$i',
            displayName: 'User $i',
          ),
      };
      final fakeRepo = _FakeWorkspaceRepo()
        ..bootstrapOverride = BootstrapPayload(
          profiles: profiles,
          servers: servers,
          categories: const <ChannelCategory>[],
          channels: channels,
          dmChannels: const <YapinChannel>[],
          membersByServer: <String, List<String>>{
            for (final s in servers) s.id: <String>['u-me'],
          },
          memberNicknames: <String, Map<String, String>>{
            for (final s in servers) s.id: <String, String>{'u-me': 'Me'},
          },
          memberRolesByServer: <String, Map<String, List<String>>>{
            for (final s in servers)
              s.id: <String, List<String>>{
                'u-me': <String>['r-${s.id}'],
              },
          },
          rolesByServer: const <String, List<YapinRole>>{},
          friends: const <String, String>{},
          blockedIds: const <String>{},
          unreadByChannel: const <String, int>{},
          mentionsByChannel: const <String, int>{},
          mutedChannelIds: const <String>{},
          featureFlags: const <String>{},
        );
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(fakeRepo),
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
        ],
      );
      addTearDown(container.dispose);

      container.read(workspaceControllerProvider);
      await _pumpMicrotasks();
      final notifier = container.read(workspaceControllerProvider.notifier);
      for (final ch in channels) {
        await notifier.selectChannel(ch.id);
        await _pumpMicrotasks();
      }
      notifier.applyMemoryBudget(PikoMemoryBudget.low);
      await _pumpMicrotasks();
      var state = container.read(workspaceControllerProvider);
      expect(
        state.membersByServer.length,
        lessThanOrEqualTo(PikoMemoryBudget.low.maxRetainedServerMemberLists),
      );
      expect(
        state.profiles.length,
        lessThanOrEqualTo(
          PikoMemoryBudget.low.maxRetainedProfiles +
              PikoMemoryBudget.low.profilePruneSlack,
        ),
      );

      notifier.handleMemoryPressure(critical: true);
      await _pumpMicrotasks();
      state = container.read(workspaceControllerProvider);
      expect(state.membersByServer.length, lessThanOrEqualTo(1));
      expect(state.messagesByChannel.length, lessThanOrEqualTo(1));
      expect(state.inviteCardsByCode, isEmpty);
      expect(
        state.profiles.length,
        lessThanOrEqualTo(PikoMemoryBudget.low.maxRetainedProfiles ~/ 2),
      );
    },
  );
}

class _StaticAuthAdapter implements HttpClientAdapter {
  _StaticAuthAdapter(this.handler);

  final ResponseBody Function(RequestOptions) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}
