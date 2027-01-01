import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:uuid/uuid.dart';

import '../models/bootstrap_payload.dart';
import '../models/bot.dart';
import '../models/channel.dart';
import '../models/forum_post.dart';
import '../models/command.dart';
import '../models/emoji.dart';
import '../models/message.dart';
import '../models/media_picker.dart';
import '../models/profile.dart';
import '../models/yapin_privacy_settings.dart';
import '../models/yapin_notification_preferences.dart';
import '../models/yapin_authorized_app.dart';
import '../models/server.dart';
import '../models/server_member_profile.dart';
import '../models/server_notification_settings.dart';
import '../models/server_event.dart';
import '../models/server_onboarding.dart';
import '../models/server_template.dart';
import '../network/yapin_voice_api.dart';
import '../voice/demo_voice_session.dart';
import '../voice/livekit_voice_session.dart';
import '../voice/voice_session.dart';
import '../network/yapin_http_client.dart';
import '../realtime/realtime_models.dart';
import '../realtime/yapin_realtime_client.dart';

/// Member roster + role snapshot fetched via `server_members_slice`,
/// `server_role_assignments`, and `roles`.
class ServerMembersSnapshot {
  const ServerMembersSnapshot({
    this.loaded = false,
    this.memberIds = const <String>[],
    this.nicknames = const <String, String>{},
    this.memberRoles = const <String, List<String>>{},
    this.roles = const <YapinRole>[],
  });

  final bool loaded;
  final List<String> memberIds;
  final Map<String, String> nicknames;
  final Map<String, List<String>> memberRoles;
  final List<YapinRole> roles;
}

/// Uploaded attachment descriptor ready to embed in a `messages` insert.
class UploadedAttachment {
  const UploadedAttachment({
    required this.path,
    required this.name,
    required this.size,
    required this.mime,
  });

  final String path;
  final String name;
  final int size;
  final String mime;
}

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

  Future<UploadedAttachment> uploadAndScanAttachment({
    required String localPath,
    required String name,
    required String mime,
    String? serverId,
    bool voiceMessage = false,
    void Function(double progress)? onProgress,
  });

  Future<YapinMessage> sendMessage({
    required String id,
    required String channelId,
    required String authorId,
    required String content,
    String? replyToId,
    UploadedAttachment? attachment,
    double? voiceSecs,
    String? voiceWave,
  });

  Future<YapinMessage> editMessage({
    required String messageId,
    required String channelId,
    required String content,
  });

  Future<void> deleteMessage({required String messageId});

  Future<void> setMessagePinned(String messageId, {required bool pinned});

  Future<void> toggleReaction({
    required String messageId,
    required String emoji,
    required bool add,
    required String userId,
    bool superReaction = false,
  });

  Future<String> openOrCreateDm(String otherUserId);

  Future<List<YapinProfile>> fetchProfiles(List<String> userIds);

  Future<List<YapinCommunityCosmetic>> fetchCommunityCosmetics(
    YapinCosmeticKind kind,
  );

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
  });
  Future<YapinServerMemberProfile?> fetchMyServerProfile(String serverId);
  Future<void> updateMyServerProfile(
    String serverId,
    YapinServerMemberProfile profile,
  );

  Future<void> markRead(String channelId);
  Future<void> noteDevice(String deviceId);
  Future<List<YapinServerFolder>> fetchServerFolders();
  Future<void> saveServerFolders(List<YapinServerFolder> folders);
  Future<void> saveServerOrder(List<String> serverIds);
  Future<String> getOrCreateServerInvite(String serverId);
  Future<void> setChannelMuted(String channelId, bool muted);
  Future<void> setServerMuted(String serverId, bool muted);
  Future<ServerNotificationSettings> fetchServerNotificationSettings();
  Future<void> setServerNotificationLevel(String serverId, String? level);
  Future<void> setServerNotificationSuppression(
    String serverId, {
    required bool everyone,
    required bool roles,
  });
  Future<DateTime?> setServerMuteDuration(String serverId, int? minutes);
  Future<void> leaveServer(String serverId);

  /// Renames the server and/or replaces its icon (`update_server` RPC).
  /// Passing a null [iconPath] clears the icon.
  Future<void> updateServerIdentity(
    String serverId, {
    required String name,
    String? iconPath,
  });
  Future<void> setServerVerificationLevel(String serverId, int level);
  Future<void> setServerJoinApply(
    String serverId, {
    required bool enabled,
    required List<String> questions,
  });
  Future<void> setServerDiscovery(
    String serverId, {
    required bool discoverable,
    required String description,
    required List<String> tags,
  });
  Future<void> setServerLinks(String serverId, List<ServerLink> links);
  Future<void> setServerBanner(
    String serverId, {
    String? bannerPath,
    double x = 50,
    double y = 50,
    double zoom = 1.0,
  });
  Future<void> kickMember(String serverId, String userId);
  Future<void> banMember(String serverId, String userId, {String? reason});
  Future<void> unbanMember(String serverId, String userId);
  Future<void> timeoutMember(
    String serverId,
    String userId, {
    required int minutes,
    String? reason,
  });
  Future<void> assignMemberRole(String serverId, String userId, String roleId);
  Future<void> removeMemberRole(String serverId, String userId, String roleId);
  Future<void> setMemberNickname(
    String serverId,
    String userId,
    String nickname,
  );
  Future<YapinRole> createRole(
    String serverId, {
    required String name,
    String? color,
    int position = 1,
    Map<String, dynamic> perms = const <String, dynamic>{},
  });
  Future<void> updateRole(YapinRole role);
  Future<void> deleteRole(String roleId);
  Future<void> reorderRoles(String serverId, List<String> roleIds);
  Future<void> setEveryonePerms(String serverId, Map<String, dynamic> perms);
  Future<YapinOnboardingConfig> fetchServerOnboarding(String serverId);
  Future<void> saveServerOnboarding(
    String serverId,
    YapinOnboardingConfig config,
  );
  Future<List<YapinServerEvent>> fetchServerEvents(String serverId);
  Future<YapinServerEvent> saveServerEvent(
    String serverId,
    String? eventId,
    Map<String, dynamic> data,
  );
  Future<void> setEventInterest(String eventId, bool interested);
  Future<void> performEventAction(String eventId, String action);
  Future<List<YapinServerBan>> fetchServerBans(String serverId);
  Future<List<YapinServerTimeout>> fetchServerTimeouts(String serverId);
  Future<List<YapinAuditEntry>> fetchAuditLog(String serverId);
  Future<Map<String, dynamic>> fetchServerAutoMod(String serverId);
  Future<Map<String, dynamic>> saveServerAutoMod(
    String serverId,
    Map<String, dynamic> config,
  );
  Future<dynamic> testServerAutoMod(String serverId, String text);
  Future<List<Map<String, dynamic>>> fetchServerTrash(String serverId);
  Future<void> restoreServerTrashItem(String id);
  Future<String> createServerChannel(
    String serverId, {
    required String name,
    required String kind,
    String? categoryId,
  });
  Future<String> createServerCategory(String serverId, String name);
  Future<void> renameServerCategory(String categoryId, String name);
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
  });
  Future<void> deleteServerChannel(String channelId);
  Future<Set<String>> fetchParticipatedThreadIds(Iterable<String> threadIds);
  Future<List<YapinForumPost>> fetchChannelThreads(String channelId);
  Future<List<YapinForumPost>> fetchForumPosts(
    String forumId, {
    required YapinForumSort sort,
    required String query,
    required List<String> tagIds,
    YapinForumPost? before,
  });
  Future<String> createThread({
    required String parentChannelId,
    required String title,
    required String content,
    List<String> tagIds = const [],
    String? starterMessageId,
  });
  Future<void> deleteServerCategory(String categoryId);
  Future<void> setServerChannelLayout(
    String serverId, {
    required List<String> channelIds,
    required List<String?> channelCategoryIds,
    required List<String> categoryIds,
  });
  Future<Map<String, dynamic>> fetchServerLobby(String serverId);
  Future<Map<String, dynamic>> fetchServerLobbyContent(
    String serverId, {
    required bool includeFeed,
    required List<String> boardKinds,
    required bool includeGiveaways,
  });
  Future<void> setServerLobbyEnabled(String serverId, bool enabled);
  Future<Map<String, dynamic>> saveServerLobby(
    String serverId,
    Map<String, dynamic> config,
  );
  Future<List<YapinServerInvite>> fetchServerInvites(String serverId);
  Future<YapinServerInvite> createServerInviteLink(String serverId);
  Future<YapinServerInvite> createSkipApplyInvite(String serverId);
  Future<void> setVanityInvite(String serverId, String code);
  Future<void> deleteServerInvite(String code);
  Future<List<YapinEmoji>> fetchEmojisByIds(List<String> ids);
  Future<List<YapinEmoji>> fetchServerEmojis(String serverId);
  Future<YapinEmoji> createServerEmoji(
    String serverId, {
    required String name,
    required String path,
    required bool animated,
  });
  Future<void> renameServerEmoji(String emojiId, String name);
  Future<void> deleteServerEmoji(String emojiId);
  Future<YapinSticker> createServerSticker(
    String serverId, {
    required String name,
    required String path,
    required bool animated,
  });
  Future<void> renameServerSticker(String stickerId, String name);
  Future<void> deleteServerSticker(String stickerId);
  Future<List<YapinSticker>> fetchStickers({List<String>? stickerIds});
  Future<List<YapinGif>> searchGifs(String query);
  Future<YapinInviteCard?> fetchInviteCard(String code);
  Future<String> joinServerByInvite(String code);
  Future<YapinServer?> fetchPublicServerById(String serverId);
  Future<YapinServer?> fetchServerTagInfo(String serverId);
  Future<List<YapinServer>> fetchDiscoverableServers({String query = ''});
  Future<List<YapinCommunityBot>> fetchCommunityBots({
    String query = '',
    String category = '',
    String sort = 'popular',
    int offset = 0,
  });
  Future<List<YapinBotServerTarget>> fetchBotAddTargets(String botId);
  Future<void> addCommunityBot({
    required String botId,
    required String serverId,
  });
  Future<List<YapinServerBot>> fetchServerBots(String serverId);
  Future<void> setServerBot(
    String serverId,
    String bot,
    bool enabled,
    Map<String, dynamic> config,
  );
  Future<YapinServer> createServer({
    required String name,
    String description = '',
    YapinServerTemplate template = YapinServerTemplate.blank,
    String? iconPath,
  });
  Future<void> joinPublicServer(String serverId);
  Future<String?> pressMessageButton(String messageId, String customId);
  Future<List<YapinInteractionReply>> fetchInteractionReplies(
    String interactionId,
  );
  Future<List<YapinPoll>> fetchChannelPolls(String channelId);
  Future<void> createPoll(
    String channelId, {
    required String question,
    required List<String> options,
    bool multi = false,
    int? hours,
  });
  Future<YapinPoll?> votePoll(String pollId, List<String> optionIds);
  Future<List<YapinCommand>> fetchServerCommands(String serverId);
  Future<void> runBotCommand({
    required String channelId,
    required String botId,
    required String commandName,
    required String args,
  });
  Future<YapinMutuals> fetchMutuals(String otherUserId);
  Future<void> setUserBlocked(String userId, {required bool blocked});
  Future<YapinPrivacySettings> fetchPrivacySettings();
  Future<void> updatePrivacySettings({
    required YapinPrivacySettings previous,
    required YapinPrivacySettings settings,
  });
  Future<YapinNotificationPreferences> fetchNotificationPreferences();
  Future<void> updateNotificationPreferences({
    required YapinNotificationPreferences preferences,
  });
  Future<List<YapinAuthorizedApp>> fetchAuthorizedApps();
  Future<void> revokeAuthorizedApp(String appId);
  Future<String> uploadMediaAsset({
    required String bucket,
    required String localPath,
    required String name,
    required String mime,
  });
  Future<Map<String, String>> fetchFriendships();
  Future<void> sendFriendRequest({
    required String targetUsername,
    String? note,
  });
  Future<void> respondFriendRequest({
    required String otherUserId,
    required bool accept,
  });
  Future<void> removeFriend(String otherUserId);
  Future<String> openSelfChat();
  Future<YapinChannel> createGroupDm({
    required List<String> memberIds,
    String? name,
    String? iconPath,
  });
  Future<void> updateGroupDm({
    required String channelId,
    String? name,
    String? iconPath,
  });
  Future<void> addGroupMembers({
    required String channelId,
    required List<String> memberIds,
  });
  Future<void> removeGroupMember({
    required String channelId,
    required String userId,
  });
  Future<void> leaveGroupDm({required String channelId, bool block = false});
  Future<ServerMembersSnapshot> fetchServerMembers(String serverId);
  Future<Map<String, List<YapinChannelOverride>>> fetchChannelOverrides(
    List<String> serverIds,
  );
  Future<void> saveChannelOverrides({
    required String serverId,
    required String channelId,
    required List<YapinChannelOverride> overrides,
  });
  Future<List<String>> searchServerMembers(String serverId, String query);

  Stream<RealtimeEvent> get liveEvents;
  Stream<RealtimeConnectionState> get connectionStates;

  Future<void> connectRealtime(String accessToken);
  void updateSubscriptions(Set<String> topics);
  void sendTyping(String channelId);
  void sendPresence(String status);
  void askPresence({required List<String> ids, String? serverId});
  Future<Map<String, String>> fetchWhoOnline({
    String? serverId,
    List<String> extraIds = const <String>[],
  });
  Future<void> sendHeartbeat(String status);
  Future<String?> fetchMyStatusPref();
  void updateAccessToken(String token);
  Future<void> disconnectRealtime();
  Future<void> dispose();
}

/// Production repository wired to Yapin's live Supabase RPC/PostgREST backend
/// and custom `wss://rt.yapper.website/ws` gateway.
class LiveYapinRepository implements WorkspaceRepository, VoiceRepository {
  LiveYapinRepository({
    required this.httpClient,
    required this.realtimeClient,
    required this.currentUserId,
  });

  /// Explicit column list granted `SELECT` to role `authenticated` on
  /// `public.profiles` (selecting `*` or un-granted columns fails with `42501`).
  static const String profileSelectColumns =
      'id,username,discriminator,display_name,pronouns,bio,'
      'avatar_path,banner_path,banner_x,banner_y,banner_zoom,'
      'accent_color,accent_color2,custom_status,verified_as,verified_hidden,'
      'badges,plus_until,plus_badge_hidden,server_tag,tag,shown_badge,'
      'profile_effect,avatar_deco,name_style,name_banner,account_level,'
      'plus_since,gifts_given,links,created_at';

  final YapinHttpClient httpClient;
  final YapinRealtimeClient realtimeClient;

  @override
  final String currentUserId;

  @override
  bool get isDemo => false;

  @override
  Future<BootstrapPayload> bootstrap({String? openServerId}) async {
    final attempts = <(String, Map<String, dynamic>?)>[
      (
        'bootstrap_v5',
        <String, dynamic>{
          'open_sid': openServerId,
          'since': null,
          'unread_since': null,
        },
      ),
      (
        'bootstrap_v4',
        <String, dynamic>{
          'open_sid': openServerId,
          'since': null,
          'unread_since': null,
        },
      ),
      ('bootstrap_v3', <String, dynamic>{'open_sid': openServerId}),
      ('bootstrap_lazy', <String, dynamic>{'open_sid': openServerId}),
      ('bootstrap', null),
    ];

    dynamic raw;
    YapinApiException? lastMissing;
    for (final (fn, params) in attempts) {
      try {
        raw = await httpClient.rpc(fn, params: params);
        lastMissing = null;
        break;
      } on YapinApiException catch (err) {
        if (!err.isMissingFunction) rethrow;
        lastMissing = err;
      }
    }
    if (lastMissing != null) throw lastMissing;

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
  Future<UploadedAttachment> uploadAndScanAttachment({
    required String localPath,
    required String name,
    required String mime,
    String? serverId,
    bool voiceMessage = false,
    void Function(double progress)? onProgress,
  }) async {
    final file = File(localPath);
    final size = await file.length();
    final extension = _mediaExtension(name, mime);
    final randomSuffix = _uuid.v4().replaceAll('-', '').substring(0, 6);
    final voicePrefix = voiceMessage ? 'voice-' : '';
    final storagePath =
        '$currentUserId/$voicePrefix${DateTime.now().millisecondsSinceEpoch}-$randomSuffix.$extension';

    final uploadTicket = await httpClient.webApiPost(
      '/api/media/upload-url',
      <String, dynamic>{
        'bucket': 'attachments',
        'path': storagePath,
        'type': mime,
        'size': size,
        'serverId': ?serverId,
      },
    );
    final putUrl = uploadTicket['url'];
    if (putUrl is! String || putUrl.isEmpty) {
      throw YapinApiException(
        (uploadTicket['error'] as String?) ?? 'Could not obtain upload URL.',
      );
    }
    final headers = <String, String>{};
    if (uploadTicket['headers'] is Map) {
      (uploadTicket['headers'] as Map).forEach((k, v) {
        headers[k.toString()] = v.toString();
      });
    }
    headers.putIfAbsent('Content-Type', () => mime);

    await httpClient.putBinary(
      putUrl,
      file.openRead(),
      contentLength: size,
      headers: headers,
      onProgress: onProgress,
    );

    final scan = await httpClient.webApiPost(
      '/api/media/scan',
      <String, dynamic>{
        'bucket': 'attachments',
        'path': storagePath,
        'serverId': ?serverId,
      },
    );
    final verdict = scan['verdict'];
    if (verdict != null && verdict != 'ok') {
      throw YapinApiException(
        (scan['reason'] as String?) ?? 'Attachment rejected by safety scan.',
        code: 'scan_rejected',
      );
    }

    return UploadedAttachment(
      path: storagePath,
      name: name,
      size: size,
      mime: mime,
    );
  }

  static const Uuid _uuid = Uuid();

  static String _mediaExtension(String name, String mime) {
    if (mime == 'audio/mp4') return 'm4a';
    if (mime == 'audio/webm') return 'weba';
    if (mime == 'audio/mpeg') return 'mp3';
    if (mime == 'image/jpeg') return 'jpg';
    final match = RegExp(r'\.([A-Za-z0-9]{1,10})$').firstMatch(name);
    if (match != null) return match.group(1)!.toLowerCase();
    final subtype = mime.contains('/') ? mime.split('/').last : 'bin';
    final normalized = subtype.toLowerCase().replaceAll(
      RegExp('[^a-z0-9]'),
      '',
    );
    return normalized.isEmpty ? 'bin' : normalized;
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
    final row = <String, dynamic>{
      'id': id,
      'channel_id': channelId,
      'author_id': authorId,
      'content': content,
      'reply_to_id': ?replyToId,
      if (attachment != null) ...<String, dynamic>{
        'attachment_path': attachment.path,
        'attachment_name': attachment.name,
        'attachment_size': attachment.size,
      },
      if (voiceSecs != null && voiceSecs > 0)
        'voice_secs': voiceSecs.clamp(0.1, 305.0),
      if (voiceWave != null && voiceWave.isNotEmpty) 'voice_wave': voiceWave,
    };

    Future<dynamic> postRow() => httpClient.executeWithLinkCheck(
      channelId,
      content,
      () => httpClient.restPost('messages', body: row),
    );

    try {
      dynamic result;
      try {
        result = await postRow();
      } on YapinApiException catch (err) {
        if (err.hint == 'mass_ping_image' && attachment != null) {
          await httpClient.webApiPost('/api/media/read-text', <String, dynamic>{
            'bucket': 'attachments',
            'path': attachment.path,
          });
          result = await postRow();
        } else {
          rethrow;
        }
      }
      return _extractSingleMessage(result);
    } on YapinApiException catch (err) {
      if (err.code == '23505') {
        final existing = await httpClient.restGet(
          'messages',
          queryParameters: <String, dynamic>{'select': '*', 'id': 'eq.$id'},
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
  Future<void> setMessagePinned(
    String messageId, {
    required bool pinned,
  }) async {
    await httpClient.rpc(
      'pin_message',
      params: <String, dynamic>{'mid': messageId, 'pinned': pinned},
    );
  }

  @override
  Future<void> toggleReaction({
    required String messageId,
    required String emoji,
    required bool add,
    required String userId,
    bool superReaction = false,
  }) async {
    if (superReaction) {
      await httpClient.rpc(
        'react_super',
        params: <String, dynamic>{'mid': messageId, 'e': emoji},
      );
      return;
    }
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
  Future<String> openOrCreateDm(String otherUserId) async {
    final raw = await httpClient.rpc(
      'get_or_create_dm',
      params: <String, dynamic>{'other': otherUserId},
    );
    if (raw is String && raw.isNotEmpty) return raw;
    throw const YapinApiException('Could not open direct message.');
  }

  @override
  Future<List<YapinProfile>> fetchProfiles(List<String> userIds) async {
    final unique = userIds.where((id) => id.isNotEmpty).toSet().toList();
    if (unique.isEmpty) return const <YapinProfile>[];

    final outById = <String, YapinProfile>{};
    for (var i = 0; i < unique.length; i += 80) {
      final chunk = unique.sublist(
        i,
        i + 80 > unique.length ? unique.length : i + 80,
      );

      Future<void> fetch(List<String> ids, String columns) async {
        final raw = await httpClient.restGet(
          'profiles',
          queryParameters: <String, dynamic>{
            'select': columns,
            'id': 'in.(${ids.join(',')})',
          },
        );
        if (raw is List) {
          for (final row in raw) {
            if (row is Map) {
              final profile = YapinProfile.fromJson(
                Map<String, dynamic>.from(row),
              );
              if (profile.id.isNotEmpty) outById[profile.id] = profile;
            }
          }
        }
      }

      try {
        await fetch(chunk, profileSelectColumns);
      } on Object {
        // A newly added or restricted profile column should not hide every
        // member in this batch. Retry with the fields needed by list rows.
      }

      final missingFromResponse = chunk
          .where((id) => !outById.containsKey(id))
          .toList();
      if (missingFromResponse.isNotEmpty) {
        // A partial response is possible when a deployment is rolling out or
        // the endpoint has a row cap. Smaller essential-field queries recover
        // the profiles that did not make it into the first response.
        for (var j = 0; j < missingFromResponse.length; j += 20) {
          final smallChunk = missingFromResponse.sublist(
            j,
            j + 20 > missingFromResponse.length
                ? missingFromResponse.length
                : j + 20,
          );
          try {
            await fetch(smallChunk, 'id,username,display_name,avatar_path');
          } on Object {
            // Keep successful profiles from other chunks; callers can show a
            // neutral placeholder for accounts the API did not return.
          }
        }
      }
    }
    return outById.values.toList();
  }

  @override
  Future<List<YapinCommunityCosmetic>> fetchCommunityCosmetics(
    YapinCosmeticKind kind,
  ) async {
    const pageSize = 200;
    const maxEntries = 1000;
    final byValue = <String, YapinCommunityCosmetic>{};
    for (var offset = 0; byValue.length < maxEntries; offset += pageSize) {
      final rows = await httpClient.restGet(
        'community_decos',
        queryParameters: <String, dynamic>{
          'select': 'id,name,path',
          'status': 'eq.approved',
          'kind': kind.directoryFilter,
          'order': 'created_at.desc,id.asc',
          'offset': offset,
          'limit': pageSize,
        },
      );
      if (rows is! List) {
        throw const FormatException(
          'Unexpected community cosmetics directory.',
        );
      }
      for (final row in rows.whereType<Map>()) {
        final path = row['path'];
        final name = row['name'];
        if (path is! String || path.trim().isEmpty || name is! String) continue;
        final value = '${kind.prefix}$path';
        byValue[value] = YapinCommunityCosmetic(name: name, value: value);
        if (byValue.length >= maxEntries) break;
      }
      if (rows.length < pageSize) break;
    }
    return List.unmodifiable(byValue.values);
  }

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
    final hexPattern = RegExp(r'^#[0-9a-fA-F]{6}$');
    final body = <String, dynamic>{
      if (displayName != null)
        'display_name': displayName.trim().isEmpty ? null : displayName.trim(),
      if (pronouns != null)
        'pronouns': pronouns.trim().isEmpty ? null : pronouns.trim(),
      if (bio != null) 'bio': bio.trim(),
      if (customStatus != null)
        'custom_status': customStatus.trim().isEmpty
            ? null
            : customStatus.trim(),
      if (accentColor != null)
        'accent_color': hexPattern.hasMatch(accentColor.trim())
            ? accentColor.trim()
            : null,
      if (accentColor2 != null)
        'accent_color2': hexPattern.hasMatch(accentColor2.trim())
            ? accentColor2.trim()
            : null,
      if (avatarPath != null)
        'avatar_path': avatarPath.trim().isEmpty ? null : avatarPath.trim(),
      if (bannerPath != null)
        'banner_path': bannerPath.trim().isEmpty ? null : bannerPath.trim(),
      if (profileEffect != null)
        'profile_effect': profileEffect.trim().isEmpty
            ? null
            : profileEffect.trim(),
      if (avatarDeco != null)
        'avatar_deco': avatarDeco.trim().isEmpty ? null : avatarDeco.trim(),
      if (nameStyle != null) 'name_style': nameStyle.toJson(),
      if (nameBanner != null)
        'name_banner': nameBanner.trim().isEmpty ? null : nameBanner.trim(),
    };
    await httpClient.restPatch(
      'profiles',
      body: body,
      queryParameters: <String, dynamic>{'id': 'eq.$currentUserId'},
      headers: const <String, String>{'Prefer': 'return=minimal'},
    );
    final rows = await httpClient.restGet(
      'profiles',
      queryParameters: <String, dynamic>{
        'select': profileSelectColumns,
        'id': 'eq.$currentUserId',
        'limit': '1',
      },
    );
    if (rows is List && rows.isNotEmpty && rows.first is Map) {
      return YapinProfile.fromJson(
        Map<String, dynamic>.from(rows.first as Map),
      );
    }
    if (rows is Map) {
      return YapinProfile.fromJson(Map<String, dynamic>.from(rows));
    }
    throw const YapinApiException('No profile row returned by server.');
  }

  @override
  Future<YapinServerMemberProfile?> fetchMyServerProfile(
    String serverId,
  ) async {
    final raw = await httpClient.rpc(
      'server_profiles_of',
      params: <String, dynamic>{
        'sids': <String>[serverId],
      },
    );
    if (raw is! List) return null;
    for (final item in raw) {
      if (item is List &&
          item.length > 1 &&
          item[0]?.toString() == serverId &&
          item[1]?.toString() == currentUserId) {
        return YapinServerMemberProfile.fromServerRow(item);
      }
      if (item is Map &&
          item['server_id']?.toString() == serverId &&
          item['user_id']?.toString() == currentUserId) {
        return YapinServerMemberProfile.fromJson(
          Map<String, dynamic>.from(item),
        );
      }
    }
    return null;
  }

  @override
  Future<void> updateMyServerProfile(
    String serverId,
    YapinServerMemberProfile profile,
  ) async {
    await httpClient.rpc(
      'set_server_profile2',
      params: <String, dynamic>{
        'sid': serverId,
        's_deco': profile.avatarDeco,
        's_effect': profile.profileEffect,
        'a_path': profile.avatarPath,
        'a_x': profile.avatarX,
        'a_y': profile.avatarY,
        'a_zoom': profile.avatarZoom,
        'a_rot': profile.avatarRot,
        'b_path': profile.bannerPath,
        'b_x': profile.bannerX,
        'b_y': profile.bannerY,
        'b_zoom': profile.bannerZoom,
        'new_bio': profile.bio,
      },
    );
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
  Future<List<YapinServerFolder>> fetchServerFolders() async {
    final raw = await httpClient.restGet(
      'user_server_folders',
      queryParameters: <String, dynamic>{
        'select': 'folders',
        'user_id': 'eq.$currentUserId',
        'limit': '1',
      },
    );
    if (raw is List && raw.isNotEmpty && raw.first is Map) {
      final foldersRaw = (raw.first as Map)['folders'];
      if (foldersRaw is List) {
        return foldersRaw
            .whereType<Map>()
            .map(
              (e) => YapinServerFolder.fromJson(Map<String, dynamic>.from(e)),
            )
            .where((f) => f.id.isNotEmpty && f.serverIds.isNotEmpty)
            .toList();
      }
    }
    return const <YapinServerFolder>[];
  }

  @override
  Future<void> saveServerFolders(List<YapinServerFolder> folders) async {
    await httpClient.restPost(
      'user_server_folders',
      body: <String, dynamic>{
        'user_id': currentUserId,
        'folders': folders.map((f) => f.toJson()).toList(),
      },
      headers: const <String, String>{
        'Prefer': 'resolution=merge-duplicates,return=minimal',
      },
    );
  }

  @override
  Future<void> saveServerOrder(List<String> serverIds) async {
    await httpClient.restPatch(
      'profiles',
      body: <String, dynamic>{'server_order': serverIds},
      queryParameters: <String, dynamic>{'id': 'eq.$currentUserId'},
      headers: const <String, String>{'Prefer': 'return=minimal'},
    );
  }

  @override
  Future<String> getOrCreateServerInvite(String serverId) async {
    final existing = await httpClient.restGet(
      'invites',
      queryParameters: <String, dynamic>{
        'select': 'code',
        'server_id': 'eq.$serverId',
        'limit': '1',
      },
    );
    if (existing is List && existing.isNotEmpty && existing.first is Map) {
      final code = (existing.first as Map)['code']?.toString();
      if (code != null && code.isNotEmpty) {
        return 'https://www.yapin.gg/invite/$code';
      }
    }
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    final rng = Random.secure();
    final code = List<String>.generate(
      8,
      (_) => chars[rng.nextInt(chars.length)],
    ).join();
    await httpClient.restPost(
      'invites',
      body: <String, dynamic>{
        'code': code,
        'server_id': serverId,
        'created_by': currentUserId,
      },
      headers: const <String, String>{'Prefer': 'return=minimal'},
    );
    return 'https://www.yapin.gg/invite/$code';
  }

  @override
  Future<void> setChannelMuted(String channelId, bool muted) async {
    await httpClient.rpc(
      'set_muted',
      params: <String, dynamic>{'cid': channelId, 'mute': muted},
    );
  }

  @override
  Future<void> setServerMuted(String serverId, bool muted) async {
    if (muted) {
      await httpClient.restPost(
        'server_mutes',
        body: <String, dynamic>{
          'user_id': currentUserId,
          'server_id': serverId,
        },
        headers: const <String, String>{
          'Prefer': 'resolution=ignore-duplicates,return=minimal',
        },
      );
    } else {
      await httpClient.restDelete(
        'server_mutes',
        queryParameters: <String, dynamic>{
          'user_id': 'eq.$currentUserId',
          'server_id': 'eq.$serverId',
        },
      );
    }
  }

  @override
  Future<ServerNotificationSettings> fetchServerNotificationSettings() async {
    final levelRaw = await httpClient.rpc('my_notify_settings');
    final levels = <String, String>{};
    if (levelRaw is List) {
      for (final item in levelRaw.whereType<Map>()) {
        final row = Map<String, dynamic>.from(item);
        final id = row['channel_id'] == null
            ? row['server_id']?.toString()
            : null;
        final level = row['level']?.toString();
        if (id != null && id.isNotEmpty && level != null) levels[id] = level;
      }
    }
    final quietRaw = await httpClient.restGet(
      'notify_quiet',
      queryParameters: <String, dynamic>{
        'select': 'server_id,quiet_everyone,quiet_roles',
        'user_id': 'eq.$currentUserId',
        'limit': 1000,
      },
    );
    final everyone = <String>{};
    final roles = <String>{};
    if (quietRaw is List) {
      for (final item in quietRaw.whereType<Map>()) {
        final row = Map<String, dynamic>.from(item);
        final id = row['server_id']?.toString() ?? '';
        if (id.isEmpty) continue;
        if (row['quiet_everyone'] == true) everyone.add(id);
        if (row['quiet_roles'] == true) roles.add(id);
      }
    }
    final muteRaw = await httpClient.restGet(
      'server_mutes',
      queryParameters: <String, dynamic>{
        'select': 'server_id,muted_until',
        'user_id': 'eq.$currentUserId',
        'limit': 1000,
      },
    );
    final until = <String, DateTime>{};
    if (muteRaw is List) {
      for (final item in muteRaw.whereType<Map>()) {
        final row = Map<String, dynamic>.from(item);
        final id = row['server_id']?.toString() ?? '';
        final date = DateTime.tryParse(row['muted_until']?.toString() ?? '');
        if (id.isNotEmpty && date != null && date.isAfter(DateTime.now())) {
          until[id] = date.toLocal();
        }
      }
    }
    return ServerNotificationSettings(
      levels: levels,
      quietEveryone: everyone,
      quietRoles: roles,
      mutedUntil: until,
    );
  }

  @override
  Future<void> setServerNotificationLevel(
    String serverId,
    String? level,
  ) async {
    await httpClient.rpc(
      'set_notify_level',
      params: <String, dynamic>{'sid': serverId, 'cid': null, 'lvl': level},
    );
  }

  @override
  Future<void> setServerNotificationSuppression(
    String serverId, {
    required bool everyone,
    required bool roles,
  }) async {
    await httpClient.rpc(
      'set_notify_quiet',
      params: <String, dynamic>{'sid': serverId, 'every': everyone},
    );
    await httpClient.rpc(
      'set_notify_quiet',
      params: <String, dynamic>{'sid': serverId, 'roles': roles},
    );
  }

  @override
  Future<DateTime?> setServerMuteDuration(String serverId, int? minutes) async {
    final raw = await httpClient.rpc(
      'set_server_mute',
      params: <String, dynamic>{'sid': serverId, 'mins': minutes},
    );
    return raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
  }

  @override
  Future<void> leaveServer(String serverId) async {
    await httpClient.rpc(
      'leave_server',
      params: <String, dynamic>{'sid': serverId},
    );
  }

  @override
  Future<void> updateServerIdentity(
    String serverId, {
    required String name,
    String? iconPath,
  }) async {
    await httpClient.rpc(
      'update_server',
      params: <String, dynamic>{
        'sid': serverId,
        'server_name': name.trim(),
        'server_icon': iconPath,
      },
    );
  }

  @override
  Future<void> setServerVerificationLevel(String serverId, int level) async {
    await httpClient.rpc(
      'set_verification_level',
      params: <String, dynamic>{'sid': serverId, 'p_level': level},
    );
  }

  @override
  Future<void> setServerJoinApply(
    String serverId, {
    required bool enabled,
    required List<String> questions,
  }) async {
    await httpClient.rpc(
      'set_join_apply',
      params: <String, dynamic>{
        'sid': serverId,
        'p_on': enabled,
        'p_questions': questions,
      },
    );
  }

  @override
  Future<void> setServerDiscovery(
    String serverId, {
    required bool discoverable,
    required String description,
    required List<String> tags,
  }) async {
    await httpClient.rpc(
      'set_server_discovery',
      params: <String, dynamic>{
        'sid': serverId,
        'p_on': discoverable,
        'p_description': description,
        'p_tags': tags,
      },
    );
  }

  @override
  Future<void> setServerLinks(String serverId, List<ServerLink> links) async {
    await httpClient.rpc(
      'set_server_links',
      params: <String, dynamic>{
        'sid': serverId,
        'p_links': <Map<String, dynamic>>[for (final l in links) l.toJson()],
      },
    );
  }

  @override
  Future<void> setServerBanner(
    String serverId, {
    String? bannerPath,
    double x = 50,
    double y = 50,
    double zoom = 1.0,
  }) async {
    await httpClient.rpc(
      'set_server_banner',
      params: <String, dynamic>{
        'sid': serverId,
        'p': bannerPath,
        'bx': x,
        'by': y,
        'bz': zoom,
      },
    );
  }

  @override
  Future<void> kickMember(String serverId, String userId) async {
    await httpClient.rpc(
      'kick_member',
      params: <String, dynamic>{'sid': serverId, 'target': userId},
    );
  }

  @override
  Future<void> banMember(
    String serverId,
    String userId, {
    String? reason,
  }) async {
    await httpClient.rpc(
      'ban_member',
      params: <String, dynamic>{
        'sid': serverId,
        'target': userId,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
  }

  @override
  Future<void> unbanMember(String serverId, String userId) async {
    await httpClient.rpc(
      'unban_member',
      params: <String, dynamic>{'sid': serverId, 'target': userId},
    );
  }

  @override
  Future<void> timeoutMember(
    String serverId,
    String userId, {
    required int minutes,
    String? reason,
  }) async {
    await httpClient.rpc(
      'server_timeout',
      params: <String, dynamic>{
        'sid': serverId,
        'target': userId,
        'minutes': minutes.clamp(0, 10080),
        if (reason != null && reason.trim().isNotEmpty) 'why': reason.trim(),
      },
    );
  }

  @override
  Future<void> assignMemberRole(
    String serverId,
    String userId,
    String roleId,
  ) async {
    await httpClient.restPost(
      'role_assignments',
      body: <String, dynamic>{
        'server_id': serverId,
        'user_id': userId,
        'role_id': roleId,
      },
      headers: const <String, String>{'Prefer': 'return=minimal'},
    );
  }

  @override
  Future<void> removeMemberRole(
    String serverId,
    String userId,
    String roleId,
  ) async {
    await httpClient.rpc(
      'drop_member_role',
      params: <String, dynamic>{'sid': serverId, 'uid': userId, 'rid': roleId},
    );
  }

  @override
  Future<void> setMemberNickname(
    String serverId,
    String userId,
    String nickname,
  ) async {
    await httpClient.rpc(
      'set_nickname',
      params: <String, dynamic>{
        'sid': serverId,
        'target': userId,
        'nick': nickname.trim(),
      },
    );
  }

  @override
  Future<YapinRole> createRole(
    String serverId, {
    required String name,
    String? color,
    int position = 1,
    Map<String, dynamic> perms = const <String, dynamic>{},
  }) async {
    final result = await httpClient.restPost(
      'roles',
      body: <String, dynamic>{
        'server_id': serverId,
        'name': name.trim(),
        'color': color,
        'position': position,
        'perms': perms,
      },
      headers: const <String, String>{'Prefer': 'return=representation'},
    );
    if (result is List && result.isNotEmpty && result.first is Map) {
      return YapinRole.fromJson(Map<String, dynamic>.from(result.first as Map));
    }
    if (result is Map) {
      return YapinRole.fromJson(Map<String, dynamic>.from(result));
    }
    throw const YapinApiException('Unexpected createRole response.');
  }

  @override
  Future<void> updateRole(YapinRole role) async {
    await httpClient.restPatch(
      'roles',
      queryParameters: <String, dynamic>{'id': 'eq.${role.id}'},
      body: role.toJson(),
      headers: const <String, String>{'Prefer': 'return=minimal'},
    );
  }

  @override
  Future<void> deleteRole(String roleId) async {
    await httpClient.restDelete(
      'roles',
      queryParameters: <String, dynamic>{'id': 'eq.$roleId'},
    );
  }

  @override
  Future<void> reorderRoles(String serverId, List<String> roleIds) async {
    await httpClient.rpc(
      'reorder_roles',
      params: <String, dynamic>{'sid': serverId, 'ids': roleIds},
    );
  }

  @override
  Future<void> setEveryonePerms(
    String serverId,
    Map<String, dynamic> perms,
  ) async {
    await httpClient.rpc(
      'set_everyone_perms',
      params: <String, dynamic>{'sid': serverId, 'p': perms},
    );
  }

  @override
  Future<YapinOnboardingConfig> fetchServerOnboarding(String serverId) async {
    final raw = await httpClient.rpc(
      'get_onboarding',
      params: {'sid': serverId},
    );
    if (raw is! Map) {
      throw const FormatException('Invalid onboarding configuration');
    }
    return YapinOnboardingConfig.fromJson(Map<String, dynamic>.from(raw));
  }

  @override
  Future<void> saveServerOnboarding(
    String serverId,
    YapinOnboardingConfig config,
  ) async {
    await httpClient.rpc(
      'save_onboarding',
      params: {'sid': serverId, 'cfg': config.toJson()},
    );
  }

  @override
  Future<List<YapinServerEvent>> fetchServerEvents(String serverId) async {
    final raw = await httpClient.rpc(
      'server_events_list',
      params: {'sid': serverId},
    );
    if (raw is! List) throw const FormatException('Invalid event list');
    return raw
        .map(
          (row) =>
              YapinServerEvent.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList();
  }

  @override
  Future<YapinServerEvent> saveServerEvent(
    String serverId,
    String? eventId,
    Map<String, dynamic> data,
  ) async {
    final raw = await httpClient.rpc(
      'event_save',
      params: {'sid': serverId, 'eid': eventId, 'p': data},
    );
    if (raw is! Map) throw const FormatException('Invalid saved event');
    return YapinServerEvent.fromJson(Map<String, dynamic>.from(raw));
  }

  @override
  Future<void> setEventInterest(String eventId, bool interested) async {
    await httpClient.rpc(
      'event_interest_set',
      params: {'eid': eventId, 'want': interested},
    );
  }

  @override
  Future<void> performEventAction(String eventId, String action) async {
    if (!const {'start', 'end', 'cancel'}.contains(action)) {
      throw ArgumentError.value(action, 'action');
    }
    await httpClient.rpc(
      'event_action',
      params: {'eid': eventId, 'what': action},
    );
  }

  @override
  Future<List<YapinServerBan>> fetchServerBans(String serverId) async {
    final raw = await httpClient.restGet(
      'server_bans',
      queryParameters: <String, dynamic>{
        'server_id': 'eq.$serverId',
        'order': 'created_at.desc',
      },
    );
    if (raw is! List) return const <YapinServerBan>[];
    return raw
        .whereType<Map>()
        .map((e) => YapinServerBan.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<List<YapinServerTimeout>> fetchServerTimeouts(String serverId) async {
    final raw = await httpClient.restGet(
      'server_timeouts',
      queryParameters: <String, dynamic>{
        'server_id': 'eq.$serverId',
        'order': 'until.desc',
      },
    );
    if (raw is! List) return const <YapinServerTimeout>[];
    return raw
        .whereType<Map>()
        .map((e) => YapinServerTimeout.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<List<YapinAuditEntry>> fetchAuditLog(String serverId) async {
    final raw = await httpClient.restGet(
      'audit_log',
      queryParameters: <String, dynamic>{
        'server_id': 'eq.$serverId',
        'order': 'created_at.desc',
        'limit': '80',
      },
    );
    if (raw is! List) return const <YapinAuditEntry>[];
    return raw
        .whereType<Map>()
        .map((e) => YapinAuditEntry.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<Map<String, dynamic>> fetchServerAutoMod(String serverId) async {
    final raw = await httpClient.rpc(
      'server_automod_get',
      params: <String, dynamic>{'sid': serverId},
    );
    return raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>> saveServerAutoMod(
    String serverId,
    Map<String, dynamic> config,
  ) async {
    final raw = await httpClient.rpc(
      'server_automod_set',
      params: <String, dynamic>{'sid': serverId, 'cfg': config},
    );
    return raw is Map ? Map<String, dynamic>.from(raw) : config;
  }

  @override
  Future<dynamic> testServerAutoMod(String serverId, String text) async =>
      httpClient.rpc(
        'server_automod_test',
        params: <String, dynamic>{'sid': serverId, 'txt': text},
      );

  @override
  Future<List<Map<String, dynamic>>> fetchServerTrash(String serverId) async {
    final raw = await httpClient.rpc(
      'trash_list',
      params: <String, dynamic>{'sid': serverId},
    );
    if (raw is! Map || raw['items'] is! List) {
      return const <Map<String, dynamic>>[];
    }
    return (raw['items'] as List)
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  @override
  Future<void> restoreServerTrashItem(String id) async {
    await httpClient.rpc(
      'trash_restore',
      params: <String, dynamic>{'p_id': id},
    );
  }

  @override
  Future<String> createServerChannel(
    String serverId, {
    required String name,
    required String kind,
    String? categoryId,
  }) async {
    final raw = await httpClient.rpc(
      'create_channel',
      params: <String, dynamic>{
        'sid': serverId,
        'channel_name': name.trim(),
        'channel_kind': kind,
      },
    );
    final id = raw?.toString() ?? '';
    if (categoryId != null && id.isNotEmpty) {
      await httpClient.rpc(
        'set_channel_category',
        params: <String, dynamic>{'chid': id, 'cid': categoryId, 'ids': null},
      );
    }
    return id;
  }

  @override
  Future<String> createServerCategory(String serverId, String name) async {
    final raw = await httpClient.rpc(
      'create_category',
      params: <String, dynamic>{'sid': serverId, 'p_name': name.trim()},
    );
    return raw?.toString() ?? '';
  }

  @override
  Future<void> renameServerCategory(String categoryId, String name) async {
    await httpClient.rpc(
      'rename_category',
      params: <String, dynamic>{'cid': categoryId, 'p_name': name.trim()},
    );
  }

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
  }) async {
    final channelPatch = <String, dynamic>{
      if (name != null) 'name': name.trim(),
      if (topic != null) 'topic': topic.trim().isEmpty ? null : topic.trim(),
      if (categoryId != null)
        'category_id': categoryId.isEmpty ? null : categoryId,
      ...?(stage == null ? null : <String, dynamic>{'stage': stage}),
      ...?(noImages == null ? null : <String, dynamic>{'no_images': noImages}),
      ...?(noGifs == null ? null : <String, dynamic>{'no_gifs': noGifs}),
      ...?(reactionSlowmode == null
          ? null
          : <String, dynamic>{'reaction_slowmode': reactionSlowmode}),
      ...?(suggestions == null
          ? null
          : <String, dynamic>{'suggestions': suggestions}),
    };
    if (channelPatch.isNotEmpty) {
      await httpClient.restPatch(
        'channels',
        body: channelPatch,
        queryParameters: <String, dynamic>{'id': 'eq.$channelId'},
        headers: const <String, String>{'Prefer': 'return=minimal'},
      );
    }
    if (isPrivate != null || allowedRoles != null) {
      await httpClient.rpc(
        'set_channel_access',
        params: <String, dynamic>{
          'cid': channelId,
          'make_private': isPrivate,
          'role_ids': isPrivate == true
              ? allowedRoles ?? const <String>[]
              : const <String>[],
        },
      );
    }
    if (readOnly != null || postRoles != null || slowmode != null) {
      await httpClient.rpc(
        'set_channel_posting',
        params: <String, dynamic>{
          'cid': channelId,
          'make_read_only': readOnly,
          'post_role_ids': readOnly == true
              ? postRoles ?? const <String>[]
              : const <String>[],
          'slow': slowmode,
        },
      );
    }
  }

  @override
  Future<void> deleteServerChannel(String channelId) async {
    await httpClient.restDelete(
      'channels',
      queryParameters: <String, dynamic>{'id': 'eq.$channelId'},
    );
  }

  @override
  Future<Set<String>> fetchParticipatedThreadIds(
    Iterable<String> threadIds,
  ) async {
    final remaining = threadIds.toSet();
    final participated = <String>{};
    while (remaining.isNotEmpty) {
      final batch = remaining.take(50).toList();
      final raw = await httpClient.restGet(
        'messages',
        queryParameters: {
          'select': 'channel_id',
          'author_id': 'eq.$currentUserId',
          'system': 'not.is.true',
          'channel_id': 'in.(${batch.join(',')})',
          'limit': '50',
        },
      );
      if (raw is! List) break;
      final found = raw
          .whereType<Map>()
          .map((row) => row['channel_id'])
          .whereType<String>()
          .where(batch.contains)
          .toSet();
      participated.addAll(found);
      // A full page may contain many messages from one thread. Remove the
      // confirmed threads before asking for the others.
      remaining.removeAll(raw.length < 50 || found.isEmpty ? batch : found);
    }
    return participated;
  }

  @override
  Future<List<YapinForumPost>> fetchChannelThreads(String channelId) async {
    final raw = await httpClient.rpc(
      'list_threads',
      params: {
        'p_parent': channelId,
        'p_sort': 'activity',
        'p_tag': null,
        'p_before': null,
        'p_limit': 25,
        'p_before_id': null,
      },
    );
    return _parseThreadRows(raw);
  }

  @override
  Future<List<YapinForumPost>> fetchForumPosts(
    String forumId, {
    required YapinForumSort sort,
    required String query,
    required List<String> tagIds,
    YapinForumPost? before,
  }) async {
    final raw = await httpClient.rpc(
      'list_forum_posts',
      params: {
        'p_forum': forumId,
        'p_sort': sort == YapinForumSort.newest ? 'new' : 'activity',
        'p_tags': tagIds.isEmpty ? null : tagIds,
        'p_q': query.trim().isEmpty ? null : query.trim(),
        'p_following': false,
        'p_before':
            (sort == YapinForumSort.newest
                    ? before?.createdAt
                    : before?.lastMessageAt)
                ?.toUtc()
                .toIso8601String(),
        'p_before_id': before?.id,
        'p_limit': 25,
      },
    );
    return _parseThreadRows(raw);
  }

  List<YapinForumPost> _parseThreadRows(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((row) => YapinForumPost.fromJson(Map<String, dynamic>.from(row)))
        .where((post) => post.id.isNotEmpty)
        .toList();
  }

  @override
  Future<String> createThread({
    required String parentChannelId,
    required String title,
    required String content,
    List<String> tagIds = const [],
    String? starterMessageId,
  }) async {
    final raw = await httpClient.rpc(
      'create_thread',
      params: <String, dynamic>{
        'p_parent': parentChannelId,
        'p_title': title.trim(),
        'p_tags': tagIds,
        'p_message': starterMessageId,
        'p_content': content.trim(),
      },
    );
    return raw?.toString() ?? '';
  }

  @override
  Future<void> deleteServerCategory(String categoryId) async {
    await httpClient.restDelete(
      'channel_categories',
      queryParameters: <String, dynamic>{'id': 'eq.$categoryId'},
    );
  }

  @override
  Future<void> setServerChannelLayout(
    String serverId, {
    required List<String> channelIds,
    required List<String?> channelCategoryIds,
    required List<String> categoryIds,
  }) async {
    await httpClient.rpc(
      'set_channel_layout',
      params: <String, dynamic>{
        'sid': serverId,
        'ch_ids': channelIds,
        'ch_cats': channelCategoryIds,
        'cat_ids': categoryIds,
      },
    );
  }

  @override
  Future<Map<String, dynamic>> fetchServerLobby(String serverId) async {
    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      httpClient.restGet(
        'server_lobby',
        queryParameters: <String, dynamic>{
          'server_id': 'eq.$serverId',
          'limit': '1',
        },
      ),
      httpClient.restGet(
        'servers',
        queryParameters: <String, dynamic>{
          'select': 'lobby_on',
          'id': 'eq.$serverId',
          'limit': '1',
        },
      ),
    ]);
    final rawConfig = results[0] is List && (results[0] as List).isNotEmpty
        ? (results[0] as List).first
        : null;
    final rawServer = results[1] is List && (results[1] as List).isNotEmpty
        ? (results[1] as List).first
        : null;
    return <String, dynamic>{
      'enabled': rawServer is Map && rawServer['lobby_on'] == true,
      if (rawConfig is Map) ...Map<String, dynamic>.from(rawConfig),
    };
  }

  @override
  Future<Map<String, dynamic>> fetchServerLobbyContent(
    String serverId, {
    required bool includeFeed,
    required List<String> boardKinds,
    required bool includeGiveaways,
  }) async {
    Future<dynamic> optionalRpc(
      String name, [
      Map<String, dynamic> args = const {},
    ]) async {
      try {
        return await httpClient.rpc(name, params: {'sid': serverId, ...args});
      } on YapinApiException {
        return null;
      }
    }

    final requests = <String, Future<dynamic>>{
      if (includeGiveaways || boardKinds.contains('levels'))
        'extras': optionalRpc('lobby_extras'),
      if (includeFeed) 'feed': optionalRpc('lobby_feed_posts'),
      for (final kind in boardKinds)
        if (kind == 'messages' || kind == 'invites')
          kind: optionalRpc('lobby_board', {'p_kind': kind}),
    };
    return Map.fromEntries(
      await Future.wait(
        requests.entries.map(
          (entry) async => MapEntry(entry.key, await entry.value),
        ),
      ),
    );
  }

  @override
  Future<void> setServerLobbyEnabled(String serverId, bool enabled) async {
    await httpClient.rpc(
      'set_server_lobby_on',
      params: <String, dynamic>{'sid': serverId, 'p_on': enabled},
    );
  }

  @override
  Future<Map<String, dynamic>> saveServerLobby(
    String serverId,
    Map<String, dynamic> config,
  ) async {
    await httpClient.rpc(
      'set_server_lobby_v2',
      params: <String, dynamic>{
        'sid': serverId,
        'p_about': config['about'] ?? '',
        'p_faq': config['faq'] ?? <dynamic>[],
        'p_featured': config['featured'] ?? <String>[],
        'p_show_staff': config['show_staff'] ?? true,
        'p_style': config['style'] ?? <String, dynamic>{},
        'p_sections': config['sections'] ?? <dynamic>[],
      },
    );
    return config;
  }

  @override
  Future<List<YapinServerInvite>> fetchServerInvites(String serverId) async {
    final raw = await httpClient.restGet(
      'invites',
      queryParameters: <String, dynamic>{
        'server_id': 'eq.$serverId',
        'order': 'created_at.desc',
      },
    );
    if (raw is! List) return const <YapinServerInvite>[];
    return raw
        .whereType<Map>()
        .map((e) => YapinServerInvite.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<YapinServerInvite> createServerInviteLink(String serverId) async {
    final code = await getOrCreateServerInvite(serverId);
    final rawCode = code.contains('/') ? code.split('/').last : code;
    return YapinServerInvite(
      code: rawCode,
      serverId: serverId,
      createdBy: currentUserId,
      createdAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<YapinServerInvite> createSkipApplyInvite(String serverId) async {
    final raw = await httpClient.rpc(
      'skip_apply_invite',
      params: <String, dynamic>{'sid': serverId},
    );
    if (raw is Map) {
      return YapinServerInvite.fromJson(Map<String, dynamic>.from(raw));
    }
    final code = raw is String ? raw : '';
    if (code.isNotEmpty) {
      return YapinServerInvite(
        code: code,
        serverId: serverId,
        createdBy: currentUserId,
        createdAt: DateTime.now().toUtc(),
        skipApply: true,
      );
    }
    throw const YapinApiException('Could not create skip-apply invite.');
  }

  @override
  Future<void> setVanityInvite(String serverId, String code) async {
    await httpClient.rpc(
      'set_vanity_invite',
      params: <String, dynamic>{'sid': serverId, 'p_code': code.trim()},
    );
  }

  @override
  Future<void> deleteServerInvite(String code) async {
    await httpClient.restDelete(
      'invites',
      queryParameters: <String, dynamic>{'code': 'eq.$code'},
    );
  }

  @override
  Future<List<YapinEmoji>> fetchEmojisByIds(List<String> ids) async {
    final unique = ids.where((id) => id.isNotEmpty).toSet().toList();
    if (unique.isEmpty) return const <YapinEmoji>[];
    final out = <YapinEmoji>[];
    for (var i = 0; i < unique.length; i += 80) {
      final chunk = unique.sublist(
        i,
        i + 80 > unique.length ? unique.length : i + 80,
      );
      final raw = await httpClient.rpc(
        'emojis_by_ids',
        params: <String, dynamic>{'ids': chunk},
      );
      if (raw is List) {
        for (final row in raw) {
          if (row is Map) {
            out.add(YapinEmoji.fromJson(Map<String, dynamic>.from(row)));
          }
        }
      }
    }
    return out;
  }

  @override
  Future<List<YapinEmoji>> fetchServerEmojis(String serverId) async {
    final raw = await httpClient.restGet(
      'emojis',
      queryParameters: <String, dynamic>{
        'select': 'id,name,path,animated,server_id',
        'server_id': 'eq.$serverId',
        'order': 'name.asc',
        'limit': '500',
      },
    );
    if (raw is! List) return const <YapinEmoji>[];
    return raw
        .whereType<Map>()
        .map((row) => YapinEmoji.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  @override
  Future<YapinEmoji> createServerEmoji(
    String serverId, {
    required String name,
    required String path,
    required bool animated,
  }) async {
    final raw = await httpClient.restPost(
      'emojis',
      body: <String, dynamic>{
        'server_id': serverId,
        'name': name.trim(),
        'path': path,
        'animated': animated,
      },
      headers: const <String, String>{'Prefer': 'return=representation'},
    );
    if (raw is List && raw.isNotEmpty && raw.first is Map) {
      return YapinEmoji.fromJson(Map<String, dynamic>.from(raw.first as Map));
    }
    if (raw is Map) return YapinEmoji.fromJson(Map<String, dynamic>.from(raw));
    throw const YapinApiException('Unexpected create emoji response.');
  }

  @override
  Future<void> renameServerEmoji(String emojiId, String name) async =>
      httpClient.restPatch(
        'emojis',
        queryParameters: <String, dynamic>{'id': 'eq.$emojiId'},
        body: <String, dynamic>{'name': name.trim()},
      );

  @override
  Future<void> deleteServerEmoji(String emojiId) async => httpClient.restDelete(
    'emojis',
    queryParameters: <String, dynamic>{'id': 'eq.$emojiId'},
  );

  @override
  Future<YapinSticker> createServerSticker(
    String serverId, {
    required String name,
    required String path,
    required bool animated,
  }) async {
    final raw = await httpClient.restPost(
      'stickers',
      body: <String, dynamic>{
        'server_id': serverId,
        'name': name.trim(),
        'path': path,
        'animated': animated,
      },
      headers: const <String, String>{'Prefer': 'return=representation'},
    );
    if (raw is List && raw.isNotEmpty && raw.first is Map) {
      return YapinSticker.fromJson(Map<String, dynamic>.from(raw.first as Map));
    }
    if (raw is Map) {
      return YapinSticker.fromJson(Map<String, dynamic>.from(raw));
    }
    throw const YapinApiException('Unexpected create sticker response.');
  }

  @override
  Future<void> renameServerSticker(String stickerId, String name) async =>
      httpClient.restPatch(
        'stickers',
        queryParameters: <String, dynamic>{'id': 'eq.$stickerId'},
        body: <String, dynamic>{'name': name.trim()},
      );

  @override
  Future<void> deleteServerSticker(String stickerId) async =>
      httpClient.restDelete(
        'stickers',
        queryParameters: <String, dynamic>{'id': 'eq.$stickerId'},
      );

  @override
  Future<List<YapinSticker>> fetchStickers({List<String>? stickerIds}) async {
    if (stickerIds != null && stickerIds.isEmpty) {
      return const <YapinSticker>[];
    }
    final idFilter = stickerIds == null
        ? const <String, dynamic>{}
        : <String, dynamic>{'id': 'in.(${stickerIds.toSet().join(',')})'};
    dynamic raw;
    try {
      raw = await httpClient.restGet(
        'stickers',
        queryParameters: <String, dynamic>{
          'select': 'id,name,path,animated,server_id',
          'order': 'name.asc',
          'limit': '500',
          ...idFilter,
        },
      );
    } on Object {
      raw = await httpClient.restGet(
        'stickers',
        queryParameters: <String, dynamic>{
          'select': 'id,name,path,server_id',
          'order': 'name.asc',
          'limit': '500',
          ...idFilter,
        },
      );
    }
    if (raw is! List) return const <YapinSticker>[];
    return raw
        .whereType<Map>()
        .map((row) => YapinSticker.fromJson(Map<String, dynamic>.from(row)))
        .where((sticker) => sticker.id.isNotEmpty && sticker.path.isNotEmpty)
        .toList();
  }

  @override
  Future<List<YapinGif>> searchGifs(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const <YapinGif>[];
    final raw = await httpClient.webApiGet(
      '/api/gifs',
      queryParameters: <String, dynamic>{'q': trimmed, 'w': '320'},
    );
    if (raw is! Map || raw['results'] is! List) {
      return const <YapinGif>[];
    }
    return (raw['results'] as List)
        .whereType<Map>()
        .map((row) => YapinGif.fromJson(Map<String, dynamic>.from(row)))
        .where((gif) => gif.url.startsWith('https://'))
        .toList();
  }

  @override
  Future<YapinInviteCard?> fetchInviteCard(String code) async {
    final raw = await httpClient.rpc(
      'invite_card',
      params: <String, dynamic>{'invite_code': code},
    );
    if (raw is Map && raw.isNotEmpty) {
      return YapinInviteCard.fromJson(code, Map<String, dynamic>.from(raw));
    }
    return null;
  }

  @override
  Future<String> joinServerByInvite(String code) async {
    final raw = await httpClient.rpc(
      'join_server',
      params: <String, dynamic>{'invite_code': code},
    );
    if (raw is String && raw.isNotEmpty) return raw;
    throw const YapinApiException('Could not join server.');
  }

  @override
  Future<YapinServer?> fetchPublicServerById(String serverId) async {
    final raw = await httpClient.restGet(
      'servers',
      queryParameters: <String, dynamic>{
        'id': 'eq.$serverId',
        'discoverable': 'eq.true',
        'shut_down_at': 'is.null',
        'select': '*',
        'limit': '1',
      },
    );
    if (raw is! List || raw.isEmpty || raw.first is! Map) return null;
    return YapinServer.fromJson(Map<String, dynamic>.from(raw.first as Map));
  }

  @override
  Future<YapinServer?> fetchServerTagInfo(String serverId) async {
    final raw = await httpClient.rpc(
      'tag_server',
      params: <String, dynamic>{'sid': serverId},
    );
    if (raw is! Map) return null;
    return YapinServer.fromJson(Map<String, dynamic>.from(raw));
  }

  @override
  Future<List<YapinServer>> fetchDiscoverableServers({
    String query = '',
  }) async {
    final trimmed = query.trim();
    final raw = await httpClient.restGet(
      'servers',
      queryParameters: <String, dynamic>{
        'discoverable': 'eq.true',
        'shut_down_at': 'is.null',
        'select': '*',
        'order': 'member_count.desc,name.asc',
        'limit': '100',
        if (trimmed.isNotEmpty) 'name': 'ilike.*$trimmed*',
      },
    );
    if (raw is! List) return const <YapinServer>[];
    final joinedIds = <String>{};
    return raw
        .whereType<Map>()
        .map((row) => YapinServer.fromJson(Map<String, dynamic>.from(row)))
        .where((server) => server.id.isNotEmpty && joinedIds.add(server.id))
        .toList();
  }

  @override
  Future<List<YapinCommunityBot>> fetchCommunityBots({
    String query = '',
    String category = '',
    String sort = 'popular',
    int offset = 0,
  }) async {
    final raw = await httpClient.rpc(
      'public_bots',
      params: <String, dynamic>{
        'q': query.trim().isEmpty ? null : query.trim(),
        'cat': category.isEmpty ? null : category,
        'sort': sort,
        'lim': 60,
        'off': offset,
      },
    );
    if (raw is! List) return const <YapinCommunityBot>[];
    return raw
        .whereType<Map>()
        .map(
          (row) => YapinCommunityBot.fromJson(Map<String, dynamic>.from(row)),
        )
        .where((bot) => bot.id.isNotEmpty)
        .toList();
  }

  @override
  Future<List<YapinBotServerTarget>> fetchBotAddTargets(String botId) async {
    final raw = await httpClient.rpc(
      'bot_add_targets',
      params: <String, dynamic>{'bid': botId},
    );
    if (raw is! List) return const <YapinBotServerTarget>[];
    return raw
        .whereType<Map>()
        .map(
          (row) =>
              YapinBotServerTarget.fromJson(Map<String, dynamic>.from(row)),
        )
        .where((target) => target.id.isNotEmpty)
        .toList();
  }

  @override
  Future<void> addCommunityBot({
    required String botId,
    required String serverId,
  }) async {
    await httpClient.rpc(
      'bot_add_to_server',
      params: <String, dynamic>{'bid': botId, 'sid': serverId},
    );
  }

  @override
  Future<List<YapinServerBot>> fetchServerBots(String serverId) async {
    final raw = await httpClient.restGet(
      'server_bots',
      queryParameters: <String, dynamic>{
        'select': 'bot,enabled,config',
        'server_id': 'eq.$serverId',
      },
    );
    if (raw is! List) return const <YapinServerBot>[];
    return raw
        .whereType<Map>()
        .map((row) => YapinServerBot.fromJson(Map<String, dynamic>.from(row)))
        .where((bot) => bot.bot.isNotEmpty)
        .toList();
  }

  @override
  Future<void> setServerBot(
    String serverId,
    String bot,
    bool enabled,
    Map<String, dynamic> config,
  ) async {
    await httpClient.rpc(
      'set_server_bot',
      params: <String, dynamic>{
        'sid': serverId,
        'p_bot': bot,
        'p_enabled': enabled,
        'p_config': config,
      },
    );
  }

  @override
  Future<YapinServer> createServer({
    required String name,
    String description = '',
    YapinServerTemplate template = YapinServerTemplate.blank,
    String? iconPath,
  }) async {
    final safeName = name.trim();
    if (safeName.isEmpty || safeName.length > 80) {
      throw const YapinApiException('Server name must be 1–80 characters.');
    }
    final params = <String, dynamic>{
      'server_name': safeName,
      'server_icon': iconPath,
      if (template != YapinServerTemplate.blank)
        'p_layout': template.layoutPayload,
    };
    final raw = await httpClient.rpc(
      template == YapinServerTemplate.blank
          ? 'create_server'
          : 'create_server_from_layout',
      params: params,
    );
    final id = raw is String
        ? raw
        : raw is Map
        ? (raw['id'] ?? raw['server_id'] ?? '').toString()
        : raw is List && raw.isNotEmpty && raw.first is Map
        ? ((raw.first as Map)['id'] ?? (raw.first as Map)['server_id'] ?? '')
              .toString()
        : '';
    if (id.isEmpty) {
      throw const YapinApiException('The server was created without an ID.');
    }
    return YapinServer(
      id: id,
      name: safeName,
      ownerId: currentUserId,
      iconPath: iconPath,
      description: description.trim(),
      memberCount: 1,
      createdAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<void> joinPublicServer(String serverId) async {
    await httpClient.rpc(
      'join_public_server',
      params: <String, dynamic>{'sid': serverId},
    );
  }

  @override
  Future<String?> pressMessageButton(String messageId, String customId) async {
    final raw = await httpClient.rpc(
      'press_button',
      params: <String, dynamic>{'mid': messageId, 'button': customId},
    );
    if (raw is String && raw.isNotEmpty) return raw;
    if (raw is Map) {
      final id = raw['interactionId'] ?? raw['interaction_id'] ?? raw['id'];
      if (id is String && id.isNotEmpty) return id;
    }
    return null;
  }

  @override
  Future<List<YapinInteractionReply>> fetchInteractionReplies(
    String interactionId,
  ) async {
    final raw = await httpClient.restGet(
      'bot_interaction_replies',
      queryParameters: <String, dynamic>{
        'interaction_id': 'eq.$interactionId',
        'order': 'created_at.asc',
        'limit': '5',
      },
    );
    if (raw is! List) return const <YapinInteractionReply>[];
    return raw
        .whereType<Map>()
        .map(
          (r) => YapinInteractionReply.fromJson(Map<String, dynamic>.from(r)),
        )
        .toList();
  }

  @override
  Future<List<YapinPoll>> fetchChannelPolls(String channelId) async {
    final raw = await httpClient.restGet(
      'polls',
      queryParameters: <String, dynamic>{
        'channel_id': 'eq.$channelId',
        'select':
            'id,message_id,channel_id,question,options,multi,closes_at,'
            'quiz,anonymous',
        'order': 'created_at.desc',
        'limit': '25',
      },
    );
    if (raw is! List) return const <YapinPoll>[];
    final out = <YapinPoll>[];
    for (final entry in raw.whereType<Map>()) {
      final row = Map<String, dynamic>.from(entry);
      final pollId = row['id']?.toString() ?? '';
      Map<String, dynamic>? view;
      if (pollId.isNotEmpty) {
        try {
          final rawView = await httpClient.rpc(
            'poll_view',
            params: <String, dynamic>{'pid': pollId},
          );
          if (rawView is Map) {
            view = Map<String, dynamic>.from(rawView);
          }
        } on Object {
          // Fallback to base poll metadata when poll_view is unavailable.
        }
      }
      out.add(YapinPoll.fromJson(row, view: view));
    }
    return out;
  }

  @override
  Future<YapinPoll?> votePoll(String pollId, List<String> optionIds) async {
    await httpClient.rpc(
      'vote_poll',
      params: <String, dynamic>{'pid': pollId, 'option_ids': optionIds},
    );
    final rawView = await httpClient.rpc(
      'poll_view',
      params: <String, dynamic>{'pid': pollId},
    );
    if (rawView is Map) {
      return YapinPoll.fromJson(
        Map<String, dynamic>.from(rawView),
        view: Map<String, dynamic>.from(rawView),
      );
    }
    return null;
  }

  @override
  Future<void> createPoll(
    String channelId, {
    required String question,
    required List<String> options,
    bool multi = false,
    int? hours,
  }) async {
    await httpClient.rpc(
      'create_poll',
      params: <String, dynamic>{
        'cid': channelId,
        'question': question.trim(),
        'opts': options.map((option) => option.trim()).toList(),
        'multi': multi,
        'hours': hours,
      },
    );
  }

  @override
  Future<List<YapinCommand>> fetchServerCommands(String serverId) async {
    dynamic raw;
    try {
      raw = await httpClient.rpc(
        'server_command_menu',
        params: <String, dynamic>{'sid': serverId},
      );
    } on Object {
      raw = await httpClient.rpc(
        'server_bot_commands',
        params: <String, dynamic>{'sid': serverId},
      );
    }

    final commands = <YapinCommand>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final parsed = YapinCommand.fromJson(Map<String, dynamic>.from(item));
          if (parsed.name.isNotEmpty) {
            commands.add(parsed);
          }
        }
      }
    }
    if (commands.isEmpty) return commands;

    final botIds = commands
        .map((c) => c.botId)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (botIds.isEmpty) return commands;

    final optionsByKey = <String, List<YapinCommandOption>>{};
    final avatarByBotId = <String, String>{};
    try {
      final rawOpts = await httpClient.restGet(
        'bot_commands',
        queryParameters: <String, dynamic>{
          'select': 'bot_id,name,options',
          'bot_id': 'in.(${botIds.join(',')})',
        },
      );
      if (rawOpts is List) {
        for (final row in rawOpts) {
          if (row is Map && row['options'] is List) {
            final bid = (row['bot_id'] ?? '').toString();
            final name = (row['name'] ?? '').toString().toLowerCase();
            final parsedOpts = <YapinCommandOption>[];
            for (final opt in row['options'] as List) {
              if (opt is Map) {
                final o = YapinCommandOption.fromJson(
                  Map<String, dynamic>.from(opt),
                );
                if (o.name.isNotEmpty) parsedOpts.add(o);
              }
            }
            if (bid.isNotEmpty && name.isNotEmpty && parsedOpts.isNotEmpty) {
              optionsByKey['$bid:$name'] = parsedOpts;
            }
          }
        }
      }
    } on Object {
      // Optional command metadata enrichment.
    }

    try {
      final rawBots = await httpClient.restGet(
        'bots',
        queryParameters: <String, dynamic>{
          'select': 'id,avatar_path',
          'id': 'in.(${botIds.join(',')})',
        },
      );
      if (rawBots is List) {
        for (final row in rawBots) {
          if (row is Map && row['avatar_path'] is String) {
            final id = (row['id'] ?? '').toString();
            if (id.isNotEmpty) {
              avatarByBotId[id] = row['avatar_path'] as String;
            }
          }
        }
      }
    } on Object {
      // Optional bot avatar enrichment.
    }

    return commands.map((cmd) {
      final opts = optionsByKey['${cmd.botId}:${cmd.name.toLowerCase()}'];
      final avatar = avatarByBotId[cmd.botId];
      if (opts == null && avatar == null) return cmd;
      return cmd.copyWith(options: opts, botAvatarPath: avatar);
    }).toList();
  }

  @override
  Future<void> runBotCommand({
    required String channelId,
    required String botId,
    required String commandName,
    required String args,
  }) async {
    await httpClient.rpc(
      'run_command',
      params: <String, dynamic>{
        'cid': channelId,
        'bid': botId,
        'cmd': commandName,
        'cmd_args': args,
      },
    );
  }

  @override
  Future<YapinMutuals> fetchMutuals(String otherUserId) async {
    final raw = await httpClient.rpc(
      'mutuals',
      params: <String, dynamic>{'other': otherUserId},
    );
    return YapinMutuals.fromJson(raw);
  }

  @override
  Future<void> setUserBlocked(String userId, {required bool blocked}) async {
    if (blocked) {
      await httpClient.restPost(
        'blocks',
        body: <String, dynamic>{'blocker': currentUserId, 'blocked': userId},
        headers: const <String, String>{
          'Prefer': 'resolution=ignore-duplicates,return=minimal',
        },
      );
    } else {
      await httpClient.restDelete(
        'blocks',
        queryParameters: <String, dynamic>{
          'blocker': 'eq.$currentUserId',
          'blocked': 'eq.$userId',
        },
      );
    }
  }

  @override
  Future<YapinPrivacySettings> fetchPrivacySettings() async {
    final reads = await Future.wait<Object?>(<Future<Object?>>[
      httpClient.restGet(
        'profiles',
        queryParameters: <String, dynamic>{
          'select': 'dms_from,friends_from,group_adds',
          'id': 'eq.$currentUserId',
          'limit': 1,
        },
      ),
      httpClient.rpc('my_profile_comment_settings'),
      httpClient.restGet(
        'read_receipts_off',
        queryParameters: <String, dynamic>{
          'select': 'user_id',
          'user_id': 'eq.$currentUserId',
          'limit': 1,
        },
      ),
      httpClient.restGet(
        'match_settings',
        queryParameters: <String, dynamic>{
          'select': 'suggest_me',
          'user_id': 'eq.$currentUserId',
          'limit': 1,
        },
      ),
      httpClient.rpc('my_leaderboard_hidden'),
      httpClient.rpc('my_owned_servers_hidden'),
      httpClient.rpc('my_streak'),
    ]);
    final profileRaw = reads[0];
    final profile =
        profileRaw is List && profileRaw.isNotEmpty && profileRaw.first is Map
        ? Map<String, dynamic>.from(profileRaw.first as Map)
        : const <String, dynamic>{};

    final commentRaw = reads[1];
    final comment = commentRaw is Map
        ? Map<String, dynamic>.from(commentRaw)
        : const <String, dynamic>{};
    final receiptRaw = reads[2];
    final suggestionsRaw = reads[3];
    final suggestions =
        suggestionsRaw is List &&
            suggestionsRaw.isNotEmpty &&
            suggestionsRaw.first is Map
        ? Map<String, dynamic>.from(suggestionsRaw.first as Map)
        : const <String, dynamic>{};
    final hiddenFromBoards = reads[4] == true;
    final hiddenOwnedServers = reads[5] == true;
    final streakRaw = reads[6];
    final streak = streakRaw is Map
        ? Map<String, dynamic>.from(streakRaw)
        : const <String, dynamic>{};
    T enumValue<T extends Enum>(List<T> values, dynamic raw, T fallback) =>
        values.where((value) => value.name == raw).firstOrNull ?? fallback;

    return YapinPrivacySettings(
      whoCanMessage: enumValue(
        YapinWhoCanMessage.values,
        profile['dms_from'],
        YapinWhoCanMessage.servers,
      ),
      whoCanFriendRequest: enumValue(
        YapinWhoCanFriendRequest.values,
        switch (profile['friends_from']) {
          'mutual' => 'mutual',
          'fof' => 'friendsOfFriends',
          'none' => 'nobody',
          _ => 'everyone',
        },
        YapinWhoCanFriendRequest.everyone,
      ),
      whoCanAddToGroups: enumValue(
        YapinWhoCanAddToGroups.values,
        profile['group_adds'],
        YapinWhoCanAddToGroups.friends,
      ),
      whoCanComment: enumValue(
        YapinWhoCanComment.values,
        switch (comment['comments_from']) {
          'off' => 'nobody',
          'friends' => 'friends',
          _ => 'everyone',
        },
        YapinWhoCanComment.nobody,
      ),
      commentNotifications: comment['comment_notify'] != false,
      readReceiptsEnabled: !(receiptRaw is List && receiptRaw.isNotEmpty),
      showInSuggestions: suggestions['suggest_me'] != false,
      hideFromLeaderboards: hiddenFromBoards,
      showOwnedServers: !hiddenOwnedServers,
      showStreak: streak['hidden'] != true,
    );
  }

  @override
  Future<void> updatePrivacySettings({
    required YapinPrivacySettings previous,
    required YapinPrivacySettings settings,
  }) async {
    final profilePatch = <String, dynamic>{};
    if (previous.whoCanMessage != settings.whoCanMessage) {
      profilePatch['dms_from'] = settings.whoCanMessage.name;
    }
    if (previous.whoCanFriendRequest != settings.whoCanFriendRequest) {
      profilePatch['friends_from'] = switch (settings.whoCanFriendRequest) {
        YapinWhoCanFriendRequest.everyone => 'everyone',
        YapinWhoCanFriendRequest.mutual => 'mutual',
        YapinWhoCanFriendRequest.friendsOfFriends => 'fof',
        YapinWhoCanFriendRequest.nobody => 'none',
      };
    }
    if (previous.whoCanAddToGroups != settings.whoCanAddToGroups) {
      profilePatch['group_adds'] = settings.whoCanAddToGroups.name;
    }
    if (previous.whoCanComment != settings.whoCanComment) {
      profilePatch['comments_from'] = switch (settings.whoCanComment) {
        YapinWhoCanComment.nobody => 'off',
        YapinWhoCanComment.friends => 'friends',
        YapinWhoCanComment.everyone => 'everyone',
      };
    }
    if (previous.commentNotifications != settings.commentNotifications) {
      profilePatch['comment_notify'] = settings.commentNotifications;
    }
    if (previous.hideFromLeaderboards != settings.hideFromLeaderboards) {
      profilePatch['leaderboard_hidden'] = settings.hideFromLeaderboards;
    }
    if (previous.showOwnedServers != settings.showOwnedServers) {
      profilePatch['owned_servers_hidden'] = !settings.showOwnedServers;
    }
    final writes = <Future<void>>[];
    if (profilePatch.isNotEmpty) {
      writes.add(
        httpClient.restPatch(
          'profiles',
          queryParameters: <String, dynamic>{'id': 'eq.$currentUserId'},
          body: profilePatch,
          headers: const <String, String>{'Prefer': 'return=minimal'},
        ),
      );
    }
    if (previous.readReceiptsEnabled != settings.readReceiptsEnabled) {
      writes.add(
        settings.readReceiptsEnabled
            ? httpClient.restDelete(
                'read_receipts_off',
                queryParameters: <String, dynamic>{
                  'user_id': 'eq.$currentUserId',
                },
              )
            : httpClient.restPost(
                'read_receipts_off',
                body: <String, dynamic>{'user_id': currentUserId},
                queryParameters: const <String, dynamic>{
                  'on_conflict': 'user_id',
                },
                headers: const <String, String>{
                  'Prefer': 'resolution=ignore-duplicates,return=minimal',
                },
              ),
      );
    }
    if (previous.showInSuggestions != settings.showInSuggestions) {
      writes.add(
        httpClient.restPost(
          'match_settings',
          body: <String, dynamic>{
            'user_id': currentUserId,
            'suggest_me': settings.showInSuggestions,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          headers: const <String, String>{
            'Prefer': 'resolution=merge-duplicates,return=minimal',
          },
        ),
      );
    }
    if (previous.showStreak != settings.showStreak) {
      writes.add(
        httpClient.rpc(
          'set_streak_hidden',
          params: <String, dynamic>{'p_hidden': !settings.showStreak},
        ),
      );
    }
    await Future.wait<void>(writes);
  }

  @override
  Future<YapinNotificationPreferences> fetchNotificationPreferences() async {
    final raw = await httpClient.restGet(
      'notif_prefs',
      queryParameters: <String, dynamic>{
        'select': 'quiet_on,quiet_start,quiet_end,quiet_tz,friends_through',
        'user_id': 'eq.$currentUserId',
        'limit': 1,
      },
    );
    final row = raw is List && raw.isNotEmpty && raw.first is Map
        ? Map<String, dynamic>.from(raw.first as Map)
        : const <String, dynamic>{};
    return YapinNotificationPreferences(
      quietHoursEnabled: row['quiet_on'] == true,
      quietStartMinute: (row['quiet_start'] as num?)?.toInt() ?? 1320,
      quietEndMinute: (row['quiet_end'] as num?)?.toInt() ?? 480,
      timeZone: row['quiet_tz'] as String? ?? 'UTC',
      friendsCanReach: row['friends_through'] == true,
    );
  }

  @override
  Future<void> updateNotificationPreferences({
    required YapinNotificationPreferences preferences,
  }) async {
    await httpClient.rpc(
      'set_quiet_hours',
      params: <String, dynamic>{
        'on_': preferences.quietHoursEnabled,
        'start_min': preferences.quietStartMinute,
        'end_min': preferences.quietEndMinute,
        'tz': preferences.timeZone,
        'friends': preferences.friendsCanReach,
      },
    );
  }

  @override
  Future<List<YapinAuthorizedApp>> fetchAuthorizedApps() async {
    final raw = await httpClient.rpc('oauth_my_grants');
    if (raw is! List) return const <YapinAuthorizedApp>[];
    return raw
        .whereType<Map>()
        .map(
          (item) =>
              YapinAuthorizedApp.fromJson(Map<String, dynamic>.from(item)),
        )
        .where((app) => app.appId.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<void> revokeAuthorizedApp(String appId) async {
    await httpClient.rpc(
      'oauth_revoke',
      params: <String, dynamic>{'p_app_id': appId},
    );
  }

  @override
  Future<ServerMembersSnapshot> fetchServerMembers(String serverId) async {
    final memberIds = <String>[];
    final seenIds = <String>{};
    final nicknames = <String, String>{};
    final memberRoles = <String, List<String>>{};
    final roles = <YapinRole>[];
    var membersLoaded = false;

    void addRoleAssignment(String sid, String uid, String rid) {
      if (sid != serverId || uid.isEmpty || rid.isEmpty) return;
      final list = memberRoles.putIfAbsent(uid, () => <String>[]);
      if (!list.contains(rid)) list.add(rid);
    }

    try {
      final rawMembers = await httpClient.rpc(
        'server_members_slice',
        params: <String, dynamic>{
          'sids': <String>[serverId],
        },
      );
      if (rawMembers is List) {
        membersLoaded = true;
        for (final row in rawMembers) {
          if (row is Map) {
            final uid = (row['user_id'] ?? '').toString();
            if (uid.isNotEmpty && seenIds.add(uid)) {
              memberIds.add(uid);
              final nick = row['nickname'];
              if (nick is String && nick.trim().isNotEmpty) {
                nicknames[uid] = nick.trim();
              }
            }
          }
        }
      }
    } on Object {
      // Fall back to keeping any bootstrap members.
    }

    var assignmentsLoaded = false;
    try {
      final rawAssigns = await httpClient.rpc(
        'server_role_assignments',
        params: <String, dynamic>{
          'sids': <String>[serverId],
        },
      );
      if (rawAssigns is List) {
        assignmentsLoaded = true;
        for (final entry in rawAssigns) {
          if (entry is List && entry.length >= 3) {
            addRoleAssignment(
              entry[0]?.toString() ?? '',
              entry[1]?.toString() ?? '',
              entry[2]?.toString() ?? '',
            );
          } else if (entry is Map) {
            addRoleAssignment(
              entry['server_id']?.toString() ?? serverId,
              entry['user_id']?.toString() ?? '',
              entry['role_id']?.toString() ?? '',
            );
          }
        }
      }
    } on Object {
      // Fall back to REST member_roles below.
    }

    if (!assignmentsLoaded) {
      try {
        final rawRows = await httpClient.restGet(
          'member_roles',
          queryParameters: <String, dynamic>{
            'server_id': 'eq.$serverId',
            'select': 'server_id,user_id,role_id',
          },
        );
        if (rawRows is List) {
          for (final entry in rawRows) {
            if (entry is Map) {
              addRoleAssignment(
                entry['server_id']?.toString() ?? serverId,
                entry['user_id']?.toString() ?? '',
                entry['role_id']?.toString() ?? '',
              );
            }
          }
        }
      } on Object {
        // Optional role assignments enrichment.
      }
    }

    try {
      final rawRoles = await httpClient.restGet(
        'roles',
        queryParameters: <String, dynamic>{
          'server_id': 'eq.$serverId',
          'select':
              'id,server_id,name,color,color2,position,manage_server,'
              'manage_messages,mentionable,auto,perms',
        },
      );
      if (rawRoles is List) {
        for (final item in rawRoles) {
          if (item is Map) {
            final role = YapinRole.fromJson(Map<String, dynamic>.from(item));
            if (role.id.isNotEmpty) roles.add(role);
          }
        }
        roles.sort((a, b) => b.position.compareTo(a.position));
      }
    } on Object {
      // Optional roles refresh.
    }

    return ServerMembersSnapshot(
      loaded: membersLoaded,
      memberIds: memberIds,
      nicknames: nicknames,
      memberRoles: memberRoles,
      roles: roles,
    );
  }

  @override
  Future<Map<String, List<YapinChannelOverride>>> fetchChannelOverrides(
    List<String> serverIds,
  ) async {
    final unique = serverIds.where((id) => id.isNotEmpty).toSet().toList();
    if (unique.isEmpty) {
      return const <String, List<YapinChannelOverride>>{};
    }
    final raw = await httpClient.restGet(
      'channel_overrides',
      queryParameters: <String, dynamic>{
        'server_id': 'in.(${unique.join(',')})',
        'select': 'id,server_id,channel_id,category_id,role_id,allow,deny',
      },
    );
    if (raw is! List) {
      return const <String, List<YapinChannelOverride>>{};
    }
    final grouped = <String, List<YapinChannelOverride>>{};
    for (final item in raw) {
      if (item is Map) {
        final ov = YapinChannelOverride.fromJson(
          Map<String, dynamic>.from(item),
        );
        if (ov.id.isNotEmpty && ov.serverId.isNotEmpty) {
          grouped
              .putIfAbsent(ov.serverId, () => <YapinChannelOverride>[])
              .add(ov);
        }
      }
    }
    return grouped;
  }

  @override
  Future<void> saveChannelOverrides({
    required String serverId,
    required String channelId,
    required List<YapinChannelOverride> overrides,
  }) async {
    await httpClient.rpc(
      'save_channel_overrides',
      params: <String, dynamic>{
        'p_channel': channelId,
        'p_category': null,
        'p_rows': overrides
            .where(
              (override) =>
                  override.allow.isNotEmpty || override.deny.isNotEmpty,
            )
            .map(
              (override) => <String, dynamic>{
                'role_id': override.roleId,
                'allow': override.allow.toList()..sort(),
                'deny': override.deny.toList()..sort(),
              },
            )
            .toList(),
      },
    );
  }

  @override
  Future<List<String>> searchServerMembers(
    String serverId,
    String query,
  ) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const <String>[];
    final raw = await httpClient.rpc(
      'find_server_members',
      params: <String, dynamic>{
        'sid': serverId,
        'q': trimmed,
        'with_display': true,
        'lim': 25,
      },
    );
    final ids = <String>[];
    if (raw is List) {
      for (final row in raw) {
        if (row is Map) {
          final uid = (row['user_id'] ?? '').toString();
          if (uid.isNotEmpty) ids.add(uid);
        }
      }
    }
    return ids;
  }

  @override
  VoiceSession createVoiceSession() => LiveKitVoiceSession();

  @override
  Future<YapinVoiceTicket> requestVoiceTicket(String channelId, {Uri? lostServer}) =>
      YapinVoiceApi(httpClient).requestTicket(channelId, fast: true, lostServer: lostServer);

  @override
  bool sendVoicePresence({
    required String serverId,
    required String? channelId,
    required bool muted,
    required bool deafened,
    bool sharing = false,
  }) => realtimeClient.sendVoicePresence(
    serverId: serverId,
    channelId: channelId,
    muted: muted,
    deafened: deafened,
    sharing: sharing,
  );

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
  void sendPresence(String status) {
    final pref = status == 'off' ? 'invisible' : status;
    if (const <String>{'online', 'idle', 'dnd', 'invisible'}.contains(pref)) {
      unawaited(
        httpClient
            .rpc('set_status_pref', params: <String, dynamic>{'p': pref})
            .catchError((_) {}),
      );
    }
    realtimeClient.sendPresence(pref == 'invisible' ? 'off' : pref);
  }

  @override
  void askPresence({required List<String> ids, String? serverId}) {
    realtimeClient.sendPresenceAsk(ids: ids, serverId: serverId, bots: true);
  }

  @override
  Future<String> uploadMediaAsset({
    required String bucket,
    required String localPath,
    required String name,
    required String mime,
  }) async {
    final file = File(localPath);
    final size = await file.length();
    final extension = _mediaExtension(name, mime);
    final randomSuffix = _uuid.v4().replaceAll('-', '').substring(0, 6);
    final storagePath =
        '$currentUserId/${DateTime.now().millisecondsSinceEpoch}-$randomSuffix.$extension';

    final uploadTicket = await httpClient.webApiPost(
      '/api/media/upload-url',
      <String, dynamic>{
        'bucket': bucket,
        'path': storagePath,
        'type': mime,
        'size': size,
      },
    );
    final putUrl = uploadTicket['url'];
    if (putUrl is! String || putUrl.isEmpty) {
      throw YapinApiException(
        (uploadTicket['error'] as String?) ?? 'Could not obtain upload URL.',
      );
    }
    final headers = <String, String>{};
    if (uploadTicket['headers'] is Map) {
      (uploadTicket['headers'] as Map).forEach((k, v) {
        headers[k.toString()] = v.toString();
      });
    }
    headers.putIfAbsent('Content-Type', () => mime);

    await httpClient.putBinary(
      putUrl,
      file.openRead(),
      contentLength: size,
      headers: headers,
    );

    final scan = await httpClient.webApiPost(
      '/api/media/scan',
      <String, dynamic>{'bucket': bucket, 'path': storagePath},
    );
    final verdict = scan['verdict'];
    if (verdict != null && verdict != 'ok') {
      throw YapinApiException(
        (scan['reason'] as String?) ?? 'Image rejected by safety scan.',
        code: 'scan_rejected',
      );
    }
    return storagePath;
  }

  @override
  Future<Map<String, String>> fetchFriendships() async {
    final raw = await httpClient.restGet(
      'friendships',
      queryParameters: const <String, dynamic>{
        'select': 'requester,addressee,status',
        'limit': '1000',
      },
    );
    final out = <String, String>{};
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final requester = item['requester']?.toString() ?? '';
        final addressee = item['addressee']?.toString() ?? '';
        final status = item['status']?.toString() ?? '';
        final other = requester == currentUserId ? addressee : requester;
        if (other.isEmpty || other == currentUserId) continue;
        out[other] = status == 'accepted'
            ? 'accepted'
            : (requester == currentUserId ? 'outgoing' : 'incoming');
      }
    }
    return out;
  }

  @override
  Future<void> sendFriendRequest({
    required String targetUsername,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    await httpClient.rpc(
      'send_friend_request',
      params: <String, dynamic>{
        'target_username': targetUsername.trim(),
        if (trimmedNote != null && trimmedNote.isNotEmpty) 'note': trimmedNote,
      },
    );
  }

  @override
  Future<void> respondFriendRequest({
    required String otherUserId,
    required bool accept,
  }) async {
    await httpClient.rpc(
      'respond_friend_request',
      params: <String, dynamic>{'other': otherUserId, 'accept': accept},
    );
  }

  @override
  Future<void> removeFriend(String otherUserId) async {
    await httpClient.rpc(
      'remove_friend',
      params: <String, dynamic>{'other': otherUserId},
    );
  }

  @override
  Future<String> openSelfChat() async {
    final raw = await httpClient.rpc('open_self_chat');
    if (raw is String && raw.isNotEmpty) return raw;
    if (raw is Map && raw['id'] is String && (raw['id'] as String).isNotEmpty) {
      return raw['id'] as String;
    }
    throw const YapinApiException('Could not open Saved Notes.');
  }

  @override
  Future<YapinChannel> createGroupDm({
    required List<String> memberIds,
    String? name,
    String? iconPath,
  }) async {
    final trimmedName = name?.trim();
    final raw = await httpClient.rpc(
      'create_group',
      params: <String, dynamic>{
        'group_name': (trimmedName != null && trimmedName.isNotEmpty)
            ? trimmedName
            : null,
        'group_icon': iconPath,
        'member_ids': memberIds,
      },
    );
    final cid = raw is String
        ? raw
        : (raw is Map
              ? (raw['id'] ?? raw['channel_id'])?.toString() ?? ''
              : '');
    if (cid.isEmpty) {
      throw const YapinApiException('Could not create group conversation.');
    }
    final dedupMembers = <String>[
      currentUserId,
      ...memberIds.where((id) => id.isNotEmpty && id != currentUserId).toSet(),
    ];
    return YapinChannel(
      id: cid,
      kind: 'group',
      name: (trimmedName != null && trimmedName.isNotEmpty)
          ? trimmedName
          : null,
      iconPath: iconPath,
      memberIds: dedupMembers,
      lastMessageAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<void> updateGroupDm({
    required String channelId,
    String? name,
    String? iconPath,
  }) async {
    await httpClient.rpc(
      'update_group',
      params: <String, dynamic>{
        'cid': channelId,
        'group_name': name,
        'group_icon': iconPath,
      },
    );
  }

  @override
  Future<void> addGroupMembers({
    required String channelId,
    required List<String> memberIds,
  }) async {
    await httpClient.rpc(
      'add_group_members',
      params: <String, dynamic>{'cid': channelId, 'member_ids': memberIds},
    );
  }

  @override
  Future<void> removeGroupMember({
    required String channelId,
    required String userId,
  }) async {
    await httpClient.rpc(
      'remove_group_member',
      params: <String, dynamic>{'cid': channelId, 'uid': userId},
    );
  }

  @override
  Future<void> leaveGroupDm({
    required String channelId,
    bool block = false,
  }) async {
    await httpClient.rpc(
      block ? 'leave_group_block' : 'leave_group',
      params: <String, dynamic>{'cid': channelId},
    );
  }

  @override
  Future<Map<String, String>> fetchWhoOnline({
    String? serverId,
    List<String> extraIds = const <String>[],
  }) async {
    final raw = await httpClient.rpc(
      'who_online',
      params: <String, dynamic>{
        'sid': serverId,
        'extra': extraIds.where((id) => id.isNotEmpty).take(500).toList(),
        'since': null,
      },
    );
    final result = <String, String>{};
    if (raw is Map && raw['rows'] is List) {
      for (final row in raw['rows'] as List) {
        if (row is List && row.length >= 2) {
          final uid = row[0]?.toString() ?? '';
          final st = row[1]?.toString() ?? 'off';
          if (uid.isNotEmpty) {
            result[uid] = st;
          }
        } else if (row is Map) {
          final uid = (row['uid'] ?? row['user_id'] ?? '').toString();
          final st = (row['st'] ?? row['status'] ?? 'off').toString();
          if (uid.isNotEmpty) {
            result[uid] = st;
          }
        }
      }
    }
    return result;
  }

  @override
  Future<void> sendHeartbeat(String status) async {
    final st = status == 'off' ? 'invisible' : status;
    await httpClient.rpc(
      'heartbeat',
      params: <String, dynamic>{'st': st, 'act': null},
    );
  }

  @override
  Future<String?> fetchMyStatusPref() async {
    final raw = await httpClient.rpc('my_status_pref');
    if (raw is String &&
        const <String>{'online', 'idle', 'dnd', 'invisible'}.contains(raw)) {
      return raw;
    }
    return null;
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
    httpClient.dispose();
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
class DemoWorkspaceRepository implements WorkspaceRepository, VoiceRepository {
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

  late BootstrapPayload _bootstrap;
  List<String> _demoDefaultServerOrder = <String>[];
  final Map<String, YapinProfile> _profiles = <String, YapinProfile>{};
  final Map<String, String> _friends = <String, String>{};
  final List<YapinChannel> _dmChannels = <YapinChannel>[];
  final Map<String, List<YapinMessage>> _messages =
      <String, List<YapinMessage>>{};
  final Map<String, List<YapinReaction>> _reactions =
      <String, List<YapinReaction>>{};
  final Map<String, YapinPoll> _polls = <String, YapinPoll>{};
  final Map<String, List<YapinInteractionReply>> _interactionReplies =
      <String, List<YapinInteractionReply>>{};
  final Map<String, Map<String, dynamic>> _serverEvents = {};
  final Map<String, Map<String, dynamic>> _serverOnboarding = {};
  final Map<String, Set<String>> _demoCommunityBotIdsByServer = {};
  final Map<String, Map<String, YapinServerBot>> _demoServerBotsByServer = {};
  final Map<String, List<YapinServerBan>> _bans =
      <String, List<YapinServerBan>>{};
  final Map<String, List<YapinServerTimeout>> _timeouts =
      <String, List<YapinServerTimeout>>{};
  final Map<String, List<YapinAuditEntry>> _auditLog =
      <String, List<YapinAuditEntry>>{};
  final Map<String, Map<String, dynamic>> _demoAutoMod =
      <String, Map<String, dynamic>>{};
  final Map<String, Map<String, dynamic>> _demoLobby =
      <String, Map<String, dynamic>>{};
  final Map<String, List<Map<String, dynamic>>> _demoTrash =
      <String, List<Map<String, dynamic>>>{};
  YapinPrivacySettings _privacySettings = const YapinPrivacySettings();
  final Map<String, List<YapinServerInvite>> _invites =
      <String, List<YapinServerInvite>>{};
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
    const lucasId = '00000000-0000-4000-8000-000000000007';
    const noahId = '00000000-0000-4000-8000-000000000008';

    _profiles.addAll(<String, YapinProfile>{
      demoUserId: YapinProfile(
        id: demoUserId,
        username: 'kari',
        discriminator: '0001',
        displayName: 'Kari',
        pronouns: 'he/him',
        bio:
            'Building **Piko** — a crisp native desktop client for `Yapin\'`.\n'
            'Check out https://github.com/ilyeshdz/piko for updates.',
        customStatus: 'Writing code',
        accentColor: '#4E5CF6',
        accentColor2: '#9B5CF6',
        plusUntil: now.add(const Duration(days: 120)),
        plusSince: DateTime.utc(2026, 6, 1),
        tag: 'PIKO',
        accountLevel: 18,
        avatarDeco: 'fx:neon',
        nameStyle: const YapinNameStyle(
          font: 'rounded',
          color: '#818CF8',
          color2: '#22D3EE',
        ),
        links: const <YapinProfileLink>[
          YapinProfileLink(
            label: 'GitHub',
            url: 'https://github.com/ilyeshdz/piko',
          ),
        ],
        createdAt: DateTime.utc(2026, 12, 5),
      ),
      alexId: YapinProfile(
        id: alexId,
        username: 'alex',
        discriminator: '1337',
        displayName: 'Alex Chen',
        pronouns: 'they/them',
        bio: 'Desktop architecture, Swift/macOS integration, and realtime gateways.',
        customStatus: 'Shipping Flutter desktop builds',
        accentColor: '#10B981',
        accentColor2: '#047857',
        plusUntil: now.add(const Duration(days: 90)),
        plusSince: DateTime.utc(2026, 3, 14),
        avatarDeco: 'crown',
        accountLevel: 24,
        nameStyle: const YapinNameStyle(font: 'mono', color: '#34D399'),
        links: const <YapinProfileLink>[
          YapinProfileLink(label: 'Website', url: 'https://example.com/alex'),
        ],
        createdAt: DateTime.utc(2026, 2, 19),
      ),
      mayaId: YapinProfile(
        id: mayaId,
        username: 'maya',
        discriminator: '0420',
        displayName: 'Maya Patel',
        pronouns: 'she/her',
        bio: 'UI systems, **typography**, OLED themes, and micro-interactions.',
        customStatus: 'Tuning OLED surfaces',
        accentColor: '#F59E0B',
        accentColor2: '#EC4899',
        avatarDeco: 'fx:sparkle',
        accountLevel: 15,
        nameStyle: const YapinNameStyle(
          font: 'serif',
          color: '#FBBF24',
          color2: '#F472B6',
        ),
        createdAt: DateTime.utc(2026, 4, 11),
      ),
      samId: YapinProfile(
        id: samId,
        username: 'sam',
        discriminator: '0088',
        displayName: 'Sam Rivera',
        pronouns: 'he/him',
        bio: 'Reading yapper-db SQL migrations and hardening RLS policies.',
        customStatus: 'Auditing bootstrap_v5',
        accentColor: '#EC4899',
        verifiedAs: 'Staff',
        badges: const <String>['staff', 'early'],
        accountLevel: 31,
        createdAt: DateTime.utc(2026, 6, 3),
      ),
      priyaId: YapinProfile(
        id: priyaId,
        username: 'priya',
        discriminator: '2048',
        displayName: 'Priya Nair',
        pronouns: 'she/her',
        bio: 'WebRTC, LiveKit SFrame, and ECDH P-256 voice room encryption.',
        customStatus: 'Reviewing E2EE key rotation',
        accentColor: '#3B82F6',
        createdAt: DateTime.utc(2026, 8, 22),
      ),
      botId: YapinProfile(
        id: botId,
        username: 'piko-bot',
        discriminator: '0000',
        displayName: 'Piko Status',
        bio: 'In-development utility bot for Piko. Tracks builds, protocol diffs, and test runs.',
        customStatus: 'Monitoring 6 servers',
        badges: const <String>['bot'],
        accentColor: '#4E5CF6',
        createdAt: DateTime.utc(2026, 1, 12),
      ),
      lucasId: YapinProfile(
        id: lucasId,
        username: 'lucas',
        discriminator: '7741',
        displayName: 'Lucas Meyer',
        bio: 'Rust DSP & low-latency audio pipelines.',
        customStatus: 'Mixing Opus streams',
        accentColor: '#14B8A6',
        createdAt: DateTime.utc(2026, 9, 14),
      ),
      noahId: YapinProfile(
        id: noahId,
        username: 'noah',
        discriminator: '9001',
        displayName: 'Noah Brooks',
        bio: 'Co-op indie games & late-night builds.',
        accentColor: '#8B5CF6',
        createdAt: DateTime.utc(2026, 10, 29),
      ),
    });

    const s1 = 'srv-piko-hq';
    const s2 = 'srv-flutter';
    const s3 = 'srv-yapin-devs';
    const s4 = 'srv-design';
    const s5 = 'srv-rust-audio';
    const s6 = 'srv-gaming';

    final servers = <YapinServer>[
      YapinServer(
        id: s1,
        name: 'Piko HQ',
        ownerId: alexId,
        description: 'Core architecture and desktop client prototyping.',
        memberCount: 8,
        createdAt: now.subtract(const Duration(days: 42)),
        partnerSince: now.subtract(const Duration(days: 30)),
      ),
      YapinServer(
        id: s2,
        name: 'Flutter Builders',
        ownerId: demoUserId,
        description: 'Native desktop performance, layout polish, and testing.',
        memberCount: 5,
        createdAt: now.subtract(const Duration(days: 90)),
      ),
      YapinServer(
        id: s3,
        name: "Yapin' Devs",
        ownerId: samId,
        description: 'API exploration, RLS checks, and protocol updates.',
        memberCount: 6,
        createdAt: now.subtract(const Duration(days: 75)),
      ),
      YapinServer(
        id: s4,
        name: 'Design Systems',
        ownerId: mayaId,
        description: 'Reusable component tokens, typography, and OLED craft.',
        memberCount: 4,
        createdAt: now.subtract(const Duration(days: 60)),
      ),
      YapinServer(
        id: s5,
        name: 'Rust & Audio',
        ownerId: lucasId,
        description: 'LiveKit SFU experiments and Opus tuning.',
        memberCount: 4,
        createdAt: now.subtract(const Duration(days: 105)),
      ),
      YapinServer(
        id: s6,
        name: 'Late Night Gaming',
        ownerId: noahId,
        description: 'Co-op sessions and voice lounge tests.',
        memberCount: 5,
        createdAt: now.subtract(const Duration(days: 120)),
      ),
    ];

    final categories = <ChannelCategory>[
      const ChannelCategory(
        id: 'cat-piko-info',
        serverId: s1,
        name: 'Start Here',
        position: 0,
      ),
      const ChannelCategory(
        id: 'cat-piko-dev',
        serverId: s1,
        name: 'Community',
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
        id: 'cat-yapin-api',
        serverId: s3,
        name: 'Protocol',
        position: 0,
      ),
      const ChannelCategory(
        id: 'cat-design-kit',
        serverId: s4,
        name: 'Components',
        position: 0,
      ),
      const ChannelCategory(
        id: 'cat-audio-gen',
        serverId: s5,
        name: 'Voice & DSP',
        position: 0,
      ),
      const ChannelCategory(
        id: 'cat-gaming-gen',
        serverId: s6,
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
        id: 'ch-announcements',
        kind: 'text',
        name: 'announcements',
        serverId: s1,
        categoryId: 'cat-piko-info',
        position: 1,
        topic: 'Release notes and desktop UI updates.',
        lastMessageAt: now.subtract(const Duration(hours: 4)),
      ),
      YapinChannel(
        id: 'ch-general',
        kind: 'text',
        name: 'general',
        serverId: s1,
        categoryId: 'cat-piko-dev',
        position: 0,
        topic: "Piko desktop prototype — native macOS client powered by Yapin's API",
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
        topic: 'OLED density, typography, and shortcuts.',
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
        id: 'ch-yapin-rpc',
        kind: 'text',
        name: 'rpc-reference',
        serverId: s3,
        categoryId: 'cat-yapin-api',
        position: 0,
        topic:
            'Mapping bootstrap_v5, channel_messages, and mark_read signatures.',
        lastMessageAt: now.subtract(const Duration(minutes: 34)),
      ),
      YapinChannel(
        id: 'ch-yapin-ws',
        kind: 'text',
        name: 'realtime-v2',
        serverId: s3,
        categoryId: 'cat-yapin-api',
        position: 1,
        topic: 'MessagePack dictionary & custom ext decoding notes.',
        lastMessageAt: now.subtract(const Duration(hours: 2)),
      ),
      YapinChannel(
        id: 'ch-design-tokens',
        kind: 'text',
        name: 'tokens',
        serverId: s4,
        categoryId: 'cat-design-kit',
        position: 0,
        topic:
            'Colors, radii, keycaps, tooltips, and popover surface elevation.',
        lastMessageAt: now.subtract(const Duration(minutes: 45)),
      ),
      YapinChannel(
        id: 'ch-audio-e2ee',
        kind: 'text',
        name: 'yapper-e2ee',
        serverId: s5,
        categoryId: 'cat-audio-gen',
        position: 0,
        topic: 'ECDH P-256 + AES-GCM key exchange over LiveKit DataChannels.',
        lastMessageAt: now.subtract(const Duration(hours: 6)),
      ),
      YapinChannel(
        id: 'ch-gaming-lfg',
        kind: 'text',
        name: 'lfg',
        serverId: s6,
        categoryId: 'cat-gaming-gen',
        position: 0,
        topic: 'Drop your game tag when you want to squad up.',
        lastMessageAt: now.subtract(const Duration(hours: 2)),
      ),
      const YapinChannel(
        id: 'ch-gaming-voice',
        kind: 'voice',
        name: 'Squad Call',
        serverId: s6,
        categoryId: 'cat-gaming-gen',
        position: 1,
      ),
    ];

    _dmChannels.addAll(<YapinChannel>[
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
      YapinChannel(
        id: 'dm-bot',
        kind: 'dm',
        memberIds: const <String>[demoUserId, botId],
        lastMessageAt: now.subtract(const Duration(days: 1)),
      ),
    ]);

    _messages['ch-general'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-1',
        channelId: 'ch-general',
        authorId: alexId,
        content: 'Welcome to Piko! Try **Ctrl/⌘K** to jump between servers and channels, **Ctrl/⌘,** for Settings, and click any member or avatar to open their profile card.',
        createdAt: now.subtract(const Duration(hours: 2, minutes: 10)),
        pinnedAt: now.subtract(const Duration(hours: 2)),
      ),
      YapinMessage(
        id: 'msg-2',
        channelId: 'ch-general',
        authorId: alexId,
        content: 'The live repository speaks `bootstrap_v5`, Hetzner failover, and the custom WebSocket gateway (including binary `?v=2` frames).',
        createdAt: now.subtract(const Duration(hours: 2, minutes: 9)),
        editedAt: now.subtract(const Duration(hours: 2, minutes: 8)),
      ),
      YapinMessage(
        id: 'msg-3',
        channelId: 'ch-general',
        authorId: mayaId,
        content: 'Click the `+` button in the composer for quick actions, or star this channel in the header to pin it to **Favorites**.',
        createdAt: now.subtract(const Duration(minutes: 38)),
        replyToId: 'msg-1',
      ),
      YapinMessage(
        id: 'msg-4',
        channelId: 'ch-general',
        authorId: samId,
        content: 'Verified against `yapper-db`: `bootstrap_v5` falls back cleanly to `bootstrap_lazy` and `bootstrap` if an RPC changes.',
        createdAt: now.subtract(const Duration(minutes: 15)),
      ),
      YapinMessage(
        id: 'msg-5',
        channelId: 'ch-general',
        authorId: botId,
        content: 'All unit, UI kit, protocol, and widget tests pass locally. Native macOS traffic lights are now integrated into the top bar.',
        createdAt: now.subtract(const Duration(minutes: 2)),
      ),
    ];

    _messages['ch-welcome'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-w1',
        channelId: 'ch-welcome',
        authorId: botId,
        content: 'Piko is an independent, lightweight Flutter desktop client for Yapin\'.',
        createdAt: now.subtract(const Duration(days: 1)),
        pinnedAt: now.subtract(const Duration(days: 1)),
      ),
      YapinMessage(
        id: 'msg-w2',
        channelId: 'ch-welcome',
        authorId: priyaId,
        content:
            'Hey <@$demoUserId>, check out <#ch-general> or share https://www.yapin.gg/invite/piko-demo!',
        createdAt: now.subtract(const Duration(minutes: 4)),
      ),
      YapinMessage(
        id: 'msg-w3',
        channelId: 'ch-welcome',
        authorId: botId,
        content: '',
        createdAt: now.subtract(const Duration(minutes: 2)),
        webhook: const YapinWebhookInfo(id: 'wh-build', name: 'Piko Build Bot'),
        embeds: <YapinEmbed>[
          YapinEmbed(
            title: '🚀 Piko Desktop · Repository update',
            url: 'https://github.com/ilyeshdz/piko',
            description:
                'Native desktop shell synced with **Yapin\'** backend.',
            color: '#EA580C',
            fields: const <YapinEmbedField>[
              YapinEmbedField(
                name: 'Repository',
                value: 'ilyeshdz/piko',
                inline: true,
              ),
              YapinEmbedField(name: 'Ref', value: 'branch: main', inline: true),
              YapinEmbedField(
                name: 'Status',
                value: 'All tests green',
                inline: true,
              ),
            ],
            footerText: 'Piko Build Bot · GitHub push notifications',
            timestamp: now.subtract(const Duration(minutes: 2)),
          ),
        ],
        components: const <YapinComponentRow>[
          YapinComponentRow(
            buttons: <YapinComponentButton>[
              YapinComponentButton(
                label: 'Open Repo',
                style: 'link',
                url: 'https://github.com/ilyeshdz/piko',
              ),
              YapinComponentButton(
                label: 'Acknowledge',
                style: 'primary',
                customId: 'ack-build',
              ),
            ],
          ),
        ],
      ),
    ];

    _messages['ch-announcements'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-a1',
        channelId: 'ch-announcements',
        authorId: alexId,
        content: 'New **Piko UI** design library shipped in `lib/ui/`: `PikoButton`, `PikoTooltip` with keycaps, `PikoPopoverSurface`, `PikoRolePill`, and `PikoSwitch`.',
        createdAt: now.subtract(const Duration(hours: 4)),
        pinnedAt: now.subtract(const Duration(hours: 4)),
      ),
    ];

    _messages['ch-protocol'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-p1',
        channelId: 'ch-protocol',
        authorId: samId,
        content: 'Realtime gateway uses `wss://rt.yapper.website/ws` with 25s ping/pong heartbeats and topic namespaces: `all`, `user:<id>`, `server:<id>`, `chan:<id>`.',
        createdAt: now.subtract(const Duration(minutes: 22)),
      ),
    ];

    _messages['ch-flutter-chat'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-f1',
        channelId: 'ch-flutter-chat',
        authorId: mayaId,
        content: 'OLED `#000000` rail + `#060608` sidebars + `#0B0B0D` canvas gives effortless hierarchy without heavy shadows.',
        createdAt: now.subtract(const Duration(hours: 1)),
      ),
    ];

    _messages['ch-flutter-tests'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-ft1',
        channelId: 'ch-flutter-tests',
        authorId: alexId,
        content: 'Every component in `lib/ui/` and every protocol module runs deterministically with zero external network calls.',
        createdAt: now.subtract(const Duration(hours: 3)),
      ),
    ];

    _messages['ch-yapin-rpc'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-yr1',
        channelId: 'ch-yapin-rpc',
        authorId: samId,
        content: 'Use `get_or_create_dm({ other })` to open a 1:1 DM; if it throws `captcha:...`, surface the browser check.',
        createdAt: now.subtract(const Duration(minutes: 34)),
      ),
    ];

    _messages['ch-yapin-ws'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-yw1',
        channelId: 'ch-yapin-ws',
        authorId: priyaId,
        content: 'Binary `?v=2` uses a 92-entry static string dictionary plus UUID, microsecond timestamp, dict, and prefixed-UUID ext types.',
        createdAt: now.subtract(const Duration(hours: 2)),
      ),
    ];

    _messages['ch-design-tokens'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-dt1',
        channelId: 'ch-design-tokens',
        authorId: mayaId,
        content: 'Switch between **OLED Black**, **Obsidian**, and **Light** inside Settings → Appearance!',
        createdAt: now.subtract(const Duration(minutes: 45)),
      ),
    ];

    _messages['ch-audio-e2ee'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-ae1',
        channelId: 'ch-audio-e2ee',
        authorId: lucasId,
        content: 'Each participant generates a 32-byte media key distributed via ECDH P-256 + AES-256-GCM over LiveKit DataChannels.',
        createdAt: now.subtract(const Duration(hours: 6)),
      ),
    ];

    _messages['ch-gaming-lfg'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-g1',
        channelId: 'ch-gaming-lfg',
        authorId: noahId,
        content: 'Anyone up for a match once the macOS build wraps up?',
        createdAt: now.subtract(const Duration(hours: 2)),
      ),
    ];

    _messages['dm-alex'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-dm1',
        channelId: 'dm-alex',
        authorId: alexId,
        content: 'Hey! Send a message here to see the simulated realtime typing indicator and reply.',
        createdAt: now.subtract(const Duration(minutes: 9)),
      ),
    ];

    _messages['dm-maya'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-dm2',
        channelId: 'dm-maya',
        authorId: mayaId,
        content:
            'Check out the new Profile preview card inside Settings → Profile!',
        createdAt: now.subtract(const Duration(hours: 5)),
      ),
    ];

    _messages['dm-bot'] = <YapinMessage>[
      YapinMessage(
        id: 'msg-dm3',
        channelId: 'dm-bot',
        authorId: botId,
        content: 'Everything looks healthy. Demo workspace ready.',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
    ];

    _reactions['msg-1'] = const <YapinReaction>[
      YapinReaction(id: 'r-1', messageId: 'msg-1', userId: alexId, emoji: '👍'),
      YapinReaction(id: 'r-2', messageId: 'msg-1', userId: mayaId, emoji: '👍'),
      YapinReaction(id: 'r-3', messageId: 'msg-1', userId: samId, emoji: '🚀'),
    ];

    _reactions['msg-3'] = const <YapinReaction>[
      YapinReaction(id: 'r-4', messageId: 'msg-3', userId: priyaId, emoji: '✨'),
    ];

    _polls['poll-1'] = YapinPoll(
      id: 'poll-1',
      messageId: 'msg-2',
      channelId: 'ch-general',
      question: 'Which feature should we ship next in Piko?',
      closesAt: now.add(const Duration(days: 3)),
      options: const <YapinPollOption>[
        YapinPollOption(
          id: 'opt-1',
          text: 'Voice messages',
          votes: 4,
          mine: true,
        ),
        YapinPollOption(id: 'opt-2', text: 'Drag & drop uploads', votes: 6),
        YapinPollOption(id: 'opt-3', text: 'Full server settings', votes: 5),
      ],
    );

    _bootstrap = BootstrapPayload(
      profiles: _profiles,
      servers: servers,
      categories: categories,
      channels: channels,
      dmChannels: _dmChannels,
      membersByServer: const <String, List<String>>{
        s1: <String>[
          demoUserId,
          alexId,
          mayaId,
          samId,
          priyaId,
          botId,
          lucasId,
          noahId,
        ],
        s2: <String>[demoUserId, alexId, mayaId, priyaId, botId],
        s3: <String>[demoUserId, alexId, samId, priyaId, lucasId, botId],
        s4: <String>[demoUserId, mayaId, alexId, priyaId],
        s5: <String>[demoUserId, lucasId, priyaId, samId],
        s6: <String>[demoUserId, noahId, alexId, samId, lucasId],
      },
      memberNicknames: const <String, Map<String, String>>{
        s1: <String, String>{samId: 'Sam (SQL)'},
      },
      rolesByServer: const <String, List<YapinRole>>{
        s1: <YapinRole>[
          YapinRole(
            id: 'role-owner',
            serverId: s1,
            name: 'Owner',
            color: '#F472B6',
            position: 40,
            manageServer: true,
            manageMessages: true,
          ),
          YapinRole(
            id: 'role-staff',
            serverId: s1,
            name: 'Piko Staff',
            color: '#60A5FA',
            position: 30,
            manageServer: true,
            manageMessages: true,
          ),
          YapinRole(
            id: 'role-mod',
            serverId: s1,
            name: 'Moderator',
            color: '#34D399',
            position: 20,
            manageMessages: true,
          ),
          YapinRole(
            id: 'role-bot',
            serverId: s1,
            name: 'Bots',
            color: '#A78BFA',
            position: 10,
          ),
        ],
        s2: <YapinRole>[
          YapinRole(
            id: 'role-f-lead',
            serverId: s2,
            name: 'Maintainers',
            color: '#60A5FA',
            position: 30,
            manageServer: true,
            manageMessages: true,
          ),
        ],
        s3: <YapinRole>[
          YapinRole(
            id: 'role-y-dev',
            serverId: s3,
            name: 'Core Devs',
            color: '#34D399',
            position: 25,
          ),
        ],
      },
      memberRolesByServer: const <String, Map<String, List<String>>>{
        s1: <String, List<String>>{
          alexId: <String>['role-owner', 'role-staff'],
          mayaId: <String>['role-staff'],
          samId: <String>['role-mod'],
          priyaId: <String>['role-mod'],
          botId: <String>['role-bot'],
        },
        s2: <String, List<String>>{
          mayaId: <String>['role-f-lead'],
          alexId: <String>['role-f-lead'],
        },
        s3: <String, List<String>>{
          samId: <String>['role-y-dev'],
          alexId: <String>['role-y-dev'],
        },
      },
      friends: const <String, String>{
        alexId: 'accepted',
        mayaId: 'accepted',
        priyaId: 'accepted',
        samId: 'incoming',
      },
      blockedIds: const <String>{},
      unreadByChannel: const <String, int>{
        'ch-general': 3,
        'ch-protocol': 2,
        'ch-yapin-rpc': 4,
        'dm-alex': 1,
      },
      mentionsByChannel: const <String, int>{'dm-alex': 1},
      mutedChannelIds: const <String>{},
      featureFlags: const <String>{'demo_mode', 'api_hetzner'},
    );
    _demoDefaultServerOrder = _bootstrap.servers
        .map((server) => server.id)
        .toList();
    _friends
      ..clear()
      ..addAll(_bootstrap.friends);
  }

  @override
  Future<BootstrapPayload> bootstrap({String? openServerId}) async {
    return BootstrapPayload(
      profiles: _bootstrap.profiles,
      servers: _bootstrap.servers,
      categories: _bootstrap.categories,
      channels: _bootstrap.channels,
      dmChannels: List<YapinChannel>.from(_dmChannels),
      membersByServer: _bootstrap.membersByServer,
      memberNicknames: _bootstrap.memberNicknames,
      rolesByServer: _bootstrap.rolesByServer,
      memberRolesByServer: _bootstrap.memberRolesByServer,
      friends: Map<String, String>.from(_friends),
      blockedIds: _bootstrap.blockedIds,
      unreadByChannel: _bootstrap.unreadByChannel,
      mentionsByChannel: _bootstrap.mentionsByChannel,
      mutedChannelIds: _bootstrap.mutedChannelIds,
      mutedServerIds: _bootstrap.mutedServerIds,
      emojis: _bootstrap.emojis,
      featureFlags: _bootstrap.featureFlags,
    );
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
        .map((id) => _profiles[id])
        .whereType<YapinProfile>()
        .toList();
    return ChannelMessagesPage(
      messages: List<YapinMessage>.from(page),
      profiles: pageProfiles,
      reactions: pageReactions,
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
    onProgress?.call(0.5);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    onProgress?.call(1.0);
    return UploadedAttachment(
      path:
          '$demoUserId/${voiceMessage ? 'voice-' : ''}${DateTime.now().millisecondsSinceEpoch}-demo.${name.split('.').last}',
      name: name,
      size: 1024,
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
    final msg = YapinMessage(
      id: id,
      channelId: channelId,
      authorId: authorId,
      content: content,
      createdAt: DateTime.now().toUtc(),
      replyToId: replyToId,
      attachmentPath: attachment?.path,
      attachmentName: attachment?.name,
      attachmentSize: attachment?.size,
      voiceSecs: voiceSecs,
      voiceWave: voiceWave,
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
  Future<void> setMessagePinned(
    String messageId, {
    required bool pinned,
  }) async {
    final now = DateTime.now().toUtc();
    for (final list in _messages.values) {
      final idx = list.indexWhere((m) => m.id == messageId);
      if (idx != -1) {
        list[idx] = list[idx].copyWith(
          pinnedAt: pinned ? now : null,
          clearPinned: !pinned,
        );
        return;
      }
    }
  }

  @override
  Future<void> toggleReaction({
    required String messageId,
    required String emoji,
    required bool add,
    required String userId,
    bool superReaction = false,
  }) async {
    final list = _reactions.putIfAbsent(messageId, () => <YapinReaction>[]);
    if (superReaction) {
      if (list.any((r) => r.userId == userId && r.isSuper)) {
        throw StateError('One super reaction per message.');
      }
      list.removeWhere((r) => r.userId == userId && r.emoji == emoji);
      list.add(
        YapinReaction(
          id: _uuid.v4(),
          messageId: messageId,
          userId: userId,
          emoji: emoji,
          isSuper: true,
        ),
      );
      return;
    }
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
  Future<String> openOrCreateDm(String otherUserId) async {
    for (final dm in _dmChannels) {
      if (dm.memberIds.length == 2 &&
          dm.memberIds.contains(demoUserId) &&
          dm.memberIds.contains(otherUserId)) {
        return dm.id;
      }
    }
    final newId = 'dm-$otherUserId';
    _dmChannels.add(
      YapinChannel(
        id: newId,
        kind: 'dm',
        memberIds: <String>[demoUserId, otherUserId],
        lastMessageAt: DateTime.now().toUtc(),
      ),
    );
    return newId;
  }

  @override
  Future<List<YapinProfile>> fetchProfiles(List<String> userIds) async {
    return userIds
        .map((id) => _profiles[id])
        .whereType<YapinProfile>()
        .toList();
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
    final current = _profiles[demoUserId]!;
    final hexPattern = RegExp(r'^#[0-9a-fA-F]{6}$');
    final nextDisplayName = displayName == null
        ? current.displayName
        : (displayName.trim().isEmpty ? null : displayName.trim());
    final nextPronouns = pronouns == null
        ? current.pronouns
        : (pronouns.trim().isEmpty ? null : pronouns.trim());
    final nextBio = bio == null ? current.bio : bio.trim();
    final nextStatus = customStatus == null
        ? current.customStatus
        : (customStatus.trim().isEmpty ? null : customStatus.trim());
    final nextAccent = accentColor == null
        ? current.accentColor
        : (hexPattern.hasMatch(accentColor.trim()) ? accentColor.trim() : null);
    final nextAccent2 = accentColor2 == null
        ? current.accentColor2
        : (hexPattern.hasMatch(accentColor2.trim())
              ? accentColor2.trim()
              : null);
    final updated = YapinProfile(
      id: current.id,
      username: current.username,
      displayName: nextDisplayName,
      bio: nextBio,
      avatarPath: avatarPath == null
          ? current.avatarPath
          : (avatarPath.trim().isEmpty ? null : avatarPath.trim()),
      bannerPath: bannerPath == null
          ? current.bannerPath
          : (bannerPath.trim().isEmpty ? null : bannerPath.trim()),
      bannerX: current.bannerX,
      bannerY: current.bannerY,
      bannerZoom: current.bannerZoom,
      customStatus: nextStatus,
      pronouns: nextPronouns,
      accentColor: nextAccent,
      accentColor2: nextAccent2,
      profileEffect: profileEffect == null
          ? current.profileEffect
          : (profileEffect.trim().isEmpty ? null : profileEffect.trim()),
      avatarDeco: avatarDeco == null
          ? current.avatarDeco
          : (avatarDeco.trim().isEmpty ? null : avatarDeco.trim()),
      nameStyle: nameStyle == null
          ? current.nameStyle
          : (nameStyle.isEmpty ? null : nameStyle),
      nameBanner: nameBanner == null
          ? current.nameBanner
          : (nameBanner.trim().isEmpty ? null : nameBanner.trim()),
      plusUntil: current.plusUntil,
      plusBadgeHidden: current.plusBadgeHidden,
      plusSince: current.plusSince,
      verifiedAs: current.verifiedAs,
      verifiedHidden: current.verifiedHidden,
      serverTag: current.serverTag,
      tag: current.tag,
      shownBadge: current.shownBadge,
      discriminator: current.discriminator,
      createdAt: current.createdAt,
      badges: current.badges,
      serverOrder: current.serverOrder,
      accountLevel: current.accountLevel,
      giftsGiven: current.giftsGiven,
      links: current.links,
    );
    _profiles[demoUserId] = updated;
    return updated;
  }

  final Map<String, YapinServerMemberProfile> _serverMemberProfiles =
      <String, YapinServerMemberProfile>{};

  @override
  Future<YapinServerMemberProfile?> fetchMyServerProfile(
    String serverId,
  ) async => _serverMemberProfiles[serverId];

  @override
  Future<void> updateMyServerProfile(
    String serverId,
    YapinServerMemberProfile profile,
  ) async {
    _serverMemberProfiles[serverId] = profile;
  }

  @override
  Future<void> markRead(String channelId) async {}

  @override
  Future<void> noteDevice(String deviceId) async {}

  List<YapinServerFolder> _demoFolders = <YapinServerFolder>[
    const YapinServerFolder(
      id: 'fld-craft',
      name: 'Craft',
      color: '#4e5cf6',
      serverIds: <String>['srv-design', 'srv-rust-audio'],
    ),
  ];

  @override
  Future<List<YapinServerFolder>> fetchServerFolders() async =>
      List<YapinServerFolder>.from(_demoFolders);

  @override
  Future<void> saveServerFolders(List<YapinServerFolder> folders) async {
    _demoFolders = List<YapinServerFolder>.from(folders);
  }

  @override
  Future<void> saveServerOrder(List<String> serverIds) async {
    final order = serverIds.isEmpty ? _demoDefaultServerOrder : serverIds;
    final byId = <String, YapinServer>{
      for (final server in _bootstrap.servers) server.id: server,
    };
    final seen = <String>{};
    final orderedIds = <String>[
      for (final id in order)
        if (byId.containsKey(id) && seen.add(id)) id,
      for (final server in _bootstrap.servers)
        if (seen.add(server.id)) server.id,
    ];
    _bootstrap.servers
      ..clear()
      ..addAll(orderedIds.map((id) => byId[id]!));
  }

  @override
  Future<String> getOrCreateServerInvite(String serverId) async =>
      'https://www.yapin.gg/invite/piko-demo';

  @override
  Future<void> setChannelMuted(String channelId, bool muted) async {}

  @override
  Future<void> setServerMuted(String serverId, bool muted) async {}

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
  ) async =>
      minutes == null ? null : DateTime.now().add(Duration(minutes: minutes));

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

  void _recordAudit(
    String serverId,
    String action, {
    String? targetId,
    String? details,
  }) {
    _auditLog
        .putIfAbsent(serverId, () => <YapinAuditEntry>[])
        .insert(
          0,
          YapinAuditEntry(
            id: _uuid.v4(),
            serverId: serverId,
            actorId: demoUserId,
            action: action,
            targetId: targetId,
            details: details,
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }

  @override
  Future<void> kickMember(String serverId, String userId) async {
    _recordAudit(serverId, 'member_kick', targetId: userId);
  }

  @override
  Future<void> banMember(
    String serverId,
    String userId, {
    String? reason,
  }) async {
    _bans
        .putIfAbsent(serverId, () => <YapinServerBan>[])
        .removeWhere((b) => b.userId == userId);
    _bans[serverId]!.insert(
      0,
      YapinServerBan(
        serverId: serverId,
        userId: userId,
        reason: reason,
        bannedBy: demoUserId,
        createdAt: DateTime.now().toUtc(),
      ),
    );
    _recordAudit(serverId, 'member_ban', targetId: userId, details: reason);
  }

  @override
  Future<void> unbanMember(String serverId, String userId) async {
    _bans[serverId]?.removeWhere((b) => b.userId == userId);
    _recordAudit(serverId, 'member_unban', targetId: userId);
  }

  @override
  Future<void> timeoutMember(
    String serverId,
    String userId, {
    required int minutes,
    String? reason,
  }) async {
    final list = _timeouts.putIfAbsent(serverId, () => <YapinServerTimeout>[]);
    list.removeWhere((t) => t.userId == userId);
    if (minutes > 0) {
      list.insert(
        0,
        YapinServerTimeout(
          serverId: serverId,
          userId: userId,
          until: DateTime.now().toUtc().add(Duration(minutes: minutes)),
          reason: reason,
          by: demoUserId,
          createdAt: DateTime.now().toUtc(),
        ),
      );
      _recordAudit(
        serverId,
        'member_timeout',
        targetId: userId,
        details: '${minutes}m',
      );
    } else {
      _recordAudit(serverId, 'member_timeout_clear', targetId: userId);
    }
  }

  @override
  Future<void> assignMemberRole(
    String serverId,
    String userId,
    String roleId,
  ) async {
    _recordAudit(serverId, 'role_assign', targetId: userId, details: roleId);
  }

  @override
  Future<void> removeMemberRole(
    String serverId,
    String userId,
    String roleId,
  ) async {
    _recordAudit(serverId, 'role_remove', targetId: userId, details: roleId);
  }

  @override
  Future<void> setMemberNickname(
    String serverId,
    String userId,
    String nickname,
  ) async {
    _recordAudit(
      serverId,
      'nickname_change',
      targetId: userId,
      details: nickname,
    );
  }

  @override
  Future<YapinRole> createRole(
    String serverId, {
    required String name,
    String? color,
    int position = 1,
    Map<String, dynamic> perms = const <String, dynamic>{},
  }) async {
    final role = YapinRole(
      id: 'role-${_uuid.v4().substring(0, 8)}',
      serverId: serverId,
      name: name,
      color: color,
      position: position,
      perms: perms,
    );
    _recordAudit(serverId, 'role_create', targetId: role.id, details: name);
    return role;
  }

  @override
  Future<void> updateRole(YapinRole role) async {
    _recordAudit(
      role.serverId,
      'role_update',
      targetId: role.id,
      details: role.name,
    );
  }

  @override
  Future<void> deleteRole(String roleId) async {}

  @override
  Future<void> reorderRoles(String serverId, List<String> roleIds) async {
    _recordAudit(serverId, 'role_reorder');
  }

  @override
  Future<void> setEveryonePerms(
    String serverId,
    Map<String, dynamic> perms,
  ) async {
    _recordAudit(serverId, 'everyone_perms_update');
  }

  @override
  Future<YapinOnboardingConfig> fetchServerOnboarding(String serverId) async =>
      YapinOnboardingConfig.fromJson(
        _serverOnboarding[serverId] ?? const <String, dynamic>{},
      );

  @override
  Future<void> saveServerOnboarding(
    String serverId,
    YapinOnboardingConfig config,
  ) async {
    _serverOnboarding[serverId] = config.toJson();
  }

  @override
  Future<List<YapinServerEvent>> fetchServerEvents(String serverId) async =>
      _serverEvents.values
          .where(
            (row) =>
                row['server_id'] == serverId &&
                row['status'] != 'canceled' &&
                row['status'] != 'ended',
          )
          .map(YapinServerEvent.fromJson)
          .toList()
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  @override
  Future<YapinServerEvent> saveServerEvent(
    String serverId,
    String? eventId,
    Map<String, dynamic> data,
  ) async {
    final id = eventId ?? _uuid.v4();
    final old = _serverEvents[id];
    if (eventId != null && (old == null || old['server_id'] != serverId)) {
      throw StateError('Event not found');
    }
    final row = <String, dynamic>{
      ...?old,
      ...data,
      'id': id,
      'server_id': serverId,
      'status': old?['status'] ?? 'scheduled',
    };
    final event = YapinServerEvent.fromJson(row);
    _serverEvents[id] = row;
    return event;
  }

  @override
  Future<void> setEventInterest(String eventId, bool interested) async {
    final row = _serverEvents[eventId];
    if (row == null) throw StateError('Event not found');
    final previous = row['me'] == true;
    final count = (row['interested_count'] as int?) ?? 0;
    row['me'] = interested;
    row['interested_count'] = max(
      0,
      count +
          (previous == interested
              ? 0
              : interested
              ? 1
              : -1),
    );
  }

  @override
  Future<void> performEventAction(String eventId, String action) async {
    final row = _serverEvents[eventId];
    if (row == null) throw StateError('Event not found');
    if (!const {'start', 'end', 'cancel'}.contains(action)) {
      throw ArgumentError.value(action, 'action');
    }
    row['status'] = switch (action) {
      'start' => 'active',
      'end' => 'ended',
      _ => 'canceled',
    };
  }

  @override
  Future<List<YapinServerBan>> fetchServerBans(String serverId) async {
    return List<YapinServerBan>.from(
      _bans[serverId] ?? const <YapinServerBan>[],
    );
  }

  @override
  Future<List<YapinServerTimeout>> fetchServerTimeouts(String serverId) async {
    return (_timeouts[serverId] ?? const <YapinServerTimeout>[])
        .where((t) => t.isActive)
        .toList();
  }

  @override
  Future<List<YapinAuditEntry>> fetchAuditLog(String serverId) async {
    return List<YapinAuditEntry>.from(
      _auditLog[serverId] ?? const <YapinAuditEntry>[],
    );
  }

  @override
  Future<Map<String, dynamic>> fetchServerAutoMod(String serverId) async =>
      Map<String, dynamic>.from(
        _demoAutoMod.putIfAbsent(
          serverId,
          () => <String, dynamic>{
            'enabled': false,
            'words': <String>[],
            'swears': false,
            'links': 'off',
            'link_sites': <String>[],
            'allow_sites': <String>[],
            'invites': false,
            'max_mentions': null,
            'exempt_roles': <String>[],
            'exempt_channels': <String>[],
            'alert_channel': null,
            'timeout_minutes': 0,
            'block_message': null,
            'names': false,
            'evasion': false,
          },
        ),
      );

  @override
  Future<Map<String, dynamic>> saveServerAutoMod(
    String serverId,
    Map<String, dynamic> config,
  ) async {
    _demoAutoMod[serverId] = Map<String, dynamic>.from(config);
    return Map<String, dynamic>.from(config);
  }

  @override
  Future<dynamic> testServerAutoMod(String serverId, String text) async =>
      <String, dynamic>{'matched': false, 'reason': null};

  @override
  Future<List<Map<String, dynamic>>> fetchServerTrash(String serverId) async =>
      List<Map<String, dynamic>>.from(
        _demoTrash[serverId] ?? const <Map<String, dynamic>>[],
      );

  @override
  Future<void> restoreServerTrashItem(String id) async {
    for (final items in _demoTrash.values) {
      items.removeWhere((item) => item['id']?.toString() == id);
    }
  }

  @override
  Future<String> createServerChannel(
    String serverId, {
    required String name,
    required String kind,
    String? categoryId,
  }) async {
    final id = 'demo-${_uuid.v4()}';
    _bootstrap = BootstrapPayload(
      profiles: _bootstrap.profiles,
      servers: _bootstrap.servers,
      categories: _bootstrap.categories,
      channels: <YapinChannel>[
        ..._bootstrap.channels,
        YapinChannel(
          id: id,
          kind: kind,
          name: name.trim(),
          serverId: serverId,
          categoryId: categoryId,
          position:
              _bootstrap.channels
                  .where((channel) => channel.serverId == serverId)
                  .length +
              1,
        ),
      ],
      dmChannels: _bootstrap.dmChannels,
      membersByServer: _bootstrap.membersByServer,
      memberNicknames: _bootstrap.memberNicknames,
      rolesByServer: _bootstrap.rolesByServer,
      memberRolesByServer: _bootstrap.memberRolesByServer,
      featureFlagsByKey: _bootstrap.featureFlagsByKey,
      unreadByChannel: _bootstrap.unreadByChannel,
      mentionsByChannel: _bootstrap.mentionsByChannel,
      mutedChannelIds: _bootstrap.mutedChannelIds,
      mutedServerIds: _bootstrap.mutedServerIds,
      blockedIds: _bootstrap.blockedIds,
      friends: _bootstrap.friends,
      emojis: _bootstrap.emojis,
      featureFlags: _bootstrap.featureFlags,
    );
    return id;
  }

  @override
  Future<String> createServerCategory(String serverId, String name) async {
    final id = 'demo-category-${_uuid.v4()}';
    _bootstrap = BootstrapPayload(
      profiles: _bootstrap.profiles,
      servers: _bootstrap.servers,
      categories: <ChannelCategory>[
        ..._bootstrap.categories,
        ChannelCategory(
          id: id,
          serverId: serverId,
          name: name.trim(),
          position:
              _bootstrap.categories
                  .where((category) => category.serverId == serverId)
                  .length +
              1,
        ),
      ],
      channels: _bootstrap.channels,
      dmChannels: _bootstrap.dmChannels,
      membersByServer: _bootstrap.membersByServer,
      memberNicknames: _bootstrap.memberNicknames,
      rolesByServer: _bootstrap.rolesByServer,
      memberRolesByServer: _bootstrap.memberRolesByServer,
      featureFlagsByKey: _bootstrap.featureFlagsByKey,
      unreadByChannel: _bootstrap.unreadByChannel,
      mentionsByChannel: _bootstrap.mentionsByChannel,
      mutedChannelIds: _bootstrap.mutedChannelIds,
      mutedServerIds: _bootstrap.mutedServerIds,
      blockedIds: _bootstrap.blockedIds,
      friends: _bootstrap.friends,
      emojis: _bootstrap.emojis,
      featureFlags: _bootstrap.featureFlags,
    );
    return id;
  }

  @override
  Future<void> renameServerCategory(String categoryId, String name) async {
    _bootstrap = BootstrapPayload(
      profiles: _bootstrap.profiles,
      servers: _bootstrap.servers,
      categories: _bootstrap.categories
          .map(
            (category) => category.id == categoryId
                ? ChannelCategory(
                    id: category.id,
                    serverId: category.serverId,
                    name: name.trim(),
                    position: category.position,
                  )
                : category,
          )
          .toList(),
      channels: _bootstrap.channels,
      dmChannels: _bootstrap.dmChannels,
      membersByServer: _bootstrap.membersByServer,
      memberNicknames: _bootstrap.memberNicknames,
      rolesByServer: _bootstrap.rolesByServer,
      memberRolesByServer: _bootstrap.memberRolesByServer,
      featureFlagsByKey: _bootstrap.featureFlagsByKey,
      unreadByChannel: _bootstrap.unreadByChannel,
      mentionsByChannel: _bootstrap.mentionsByChannel,
      mutedChannelIds: _bootstrap.mutedChannelIds,
      mutedServerIds: _bootstrap.mutedServerIds,
      blockedIds: _bootstrap.blockedIds,
      friends: _bootstrap.friends,
      emojis: _bootstrap.emojis,
      featureFlags: _bootstrap.featureFlags,
    );
  }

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
  }) async {
    _replaceDemoLayout(
      channels: _bootstrap.channels
          .map(
            (channel) => channel.id == channelId
                ? channel.copyWith(
                    name: name?.trim(),
                    topic: topic?.trim(),
                    categoryId: categoryId,
                    isPrivate: isPrivate,
                    allowedRoles: allowedRoles,
                    readOnly: readOnly,
                    postRoles: postRoles,
                    slowmode: slowmode,
                    stage: stage,
                    noImages: noImages,
                    noGifs: noGifs,
                    reactionSlowmode: reactionSlowmode,
                    suggestions: suggestions,
                  )
                : channel,
          )
          .toList(),
    );
  }

  @override
  Future<void> deleteServerChannel(String channelId) async {
    _replaceDemoLayout(
      channels: _bootstrap.channels
          .where((channel) => channel.id != channelId)
          .toList(),
    );
  }

  final _demoThreadTags = <String, List<String>>{};

  @override
  Future<Set<String>> fetchParticipatedThreadIds(
    Iterable<String> threadIds,
  ) async => {
    for (final id in threadIds)
      if (_messages[id]?.any(
            (message) => message.authorId == currentUserId && !message.system,
          ) ??
          false)
        id,
  };

  @override
  Future<List<YapinForumPost>> fetchChannelThreads(String channelId) =>
      fetchForumPosts(
        channelId,
        sort: YapinForumSort.activity,
        query: '',
        tagIds: const [],
      );

  @override
  Future<List<YapinForumPost>> fetchForumPosts(
    String forumId, {
    required YapinForumSort sort,
    required String query,
    required List<String> tagIds,
    YapinForumPost? before,
  }) async {
    final posts = <YapinForumPost>[];
    for (final thread in _bootstrap.channels) {
      if (thread.parentId != forumId) continue;
      final messages = _messages[thread.id] ?? const <YapinMessage>[];
      final first = messages.firstOrNull;
      if (first == null) continue;
      final tags = _demoThreadTags[thread.id] ?? const <String>[];
      final title = thread.name ?? 'Untitled post';
      if (tagIds.isNotEmpty && !tagIds.any(tags.contains)) continue;
      if (!'$title ${first.content}'.toLowerCase().contains(
        query.trim().toLowerCase(),
      )) {
        continue;
      }
      posts.add(
        YapinForumPost(
          id: thread.id,
          title: title,
          createdAt: first.createdAt,
          lastMessageAt: messages.last.createdAt,
          authorId: first.authorId,
          firstMessage: first,
          starterMessageId: thread.starterMessageId,
          replyCount: messages.length - 1,
          tagIds: tags,
        ),
      );
    }
    DateTime timestamp(YapinForumPost post) => sort == YapinForumSort.newest
        ? post.createdAt
        : post.lastMessageAt ?? post.createdAt;
    posts.sort((a, b) => timestamp(b).compareTo(timestamp(a)));
    final start = before == null
        ? 0
        : posts.indexWhere((post) => post.id == before.id) + 1;
    return posts.skip(start).take(25).toList();
  }

  @override
  Future<String> createThread({
    required String parentChannelId,
    required String title,
    required String content,
    List<String> tagIds = const [],
    String? starterMessageId,
  }) async {
    final parent = _bootstrap.channels.firstWhere(
      (channel) => channel.id == parentChannelId,
    );
    final id = 'demo-thread-${_uuid.v4()}';
    final message = YapinMessage(
      id: _uuid.v4(),
      channelId: id,
      authorId: currentUserId,
      content: content,
      createdAt: DateTime.now().toUtc(),
    );
    _messages[id] = [message];
    _demoThreadTags[id] = List.of(tagIds);
    _replaceDemoLayout(
      channels: [
        ..._bootstrap.channels,
        YapinChannel(
          id: id,
          kind: 'thread',
          name: title,
          serverId: parent.serverId,
          parentId: parent.id,
          starterMessageId: starterMessageId,
          threadCreatorId: currentUserId,
          threadCreatedAt: message.createdAt,
          lastMessageAt: message.createdAt,
        ),
      ],
    );
    return id;
  }

  @override
  Future<void> deleteServerCategory(String categoryId) async {
    _replaceDemoLayout(
      categories: _bootstrap.categories
          .where((category) => category.id != categoryId)
          .toList(),
      channels: _bootstrap.channels
          .map(
            (channel) => channel.categoryId == categoryId
                ? YapinChannel(
                    id: channel.id,
                    kind: channel.kind,
                    name: channel.name,
                    serverId: channel.serverId,
                    position: channel.position,
                    topic: channel.topic,
                  )
                : channel,
          )
          .toList(),
    );
  }

  @override
  Future<void> setServerChannelLayout(
    String serverId, {
    required List<String> channelIds,
    required List<String?> channelCategoryIds,
    required List<String> categoryIds,
  }) async {
    final order = <String, int>{
      for (var index = 0; index < channelIds.length; index++)
        channelIds[index]: index,
    };
    final categoryOrder = <String, int>{
      for (var index = 0; index < categoryIds.length; index++)
        categoryIds[index]: index,
    };
    final categoryByChannel = <String, String?>{
      for (var index = 0; index < channelIds.length; index++)
        channelIds[index]: channelCategoryIds[index],
    };
    _replaceDemoLayout(
      channels: _bootstrap.channels.map((channel) {
        if (channel.serverId != serverId || !order.containsKey(channel.id)) {
          return channel;
        }
        return YapinChannel(
          id: channel.id,
          kind: channel.kind,
          name: channel.name,
          serverId: channel.serverId,
          categoryId: categoryByChannel[channel.id],
          position: order[channel.id]!,
          topic: channel.topic,
        );
      }).toList(),
      categories: _bootstrap.categories.map((category) {
        if (category.serverId != serverId ||
            !categoryOrder.containsKey(category.id)) {
          return category;
        }
        return ChannelCategory(
          id: category.id,
          serverId: category.serverId,
          name: category.name,
          position: categoryOrder[category.id]!,
        );
      }).toList(),
    );
  }

  void _replaceDemoLayout({
    List<YapinChannel>? channels,
    List<ChannelCategory>? categories,
  }) {
    _bootstrap = BootstrapPayload(
      profiles: _bootstrap.profiles,
      servers: _bootstrap.servers,
      categories: categories ?? _bootstrap.categories,
      channels: channels ?? _bootstrap.channels,
      dmChannels: _bootstrap.dmChannels,
      membersByServer: _bootstrap.membersByServer,
      memberNicknames: _bootstrap.memberNicknames,
      rolesByServer: _bootstrap.rolesByServer,
      memberRolesByServer: _bootstrap.memberRolesByServer,
      featureFlagsByKey: _bootstrap.featureFlagsByKey,
      unreadByChannel: _bootstrap.unreadByChannel,
      mentionsByChannel: _bootstrap.mentionsByChannel,
      mutedChannelIds: _bootstrap.mutedChannelIds,
      mutedServerIds: _bootstrap.mutedServerIds,
      blockedIds: _bootstrap.blockedIds,
      friends: _bootstrap.friends,
      emojis: _bootstrap.emojis,
      featureFlags: _bootstrap.featureFlags,
    );
  }

  @override
  Future<Map<String, dynamic>> fetchServerLobby(String serverId) async =>
      Map<String, dynamic>.from(
        _demoLobby.putIfAbsent(
          serverId,
          () => <String, dynamic>{
            'enabled': false,
            'about': '',
            'faq': <Map<String, dynamic>>[],
            'featured': <String>[],
            'show_staff': true,
            'style': <String, dynamic>{},
            'sections': <Map<String, dynamic>>[],
          },
        ),
      );

  @override
  Future<Map<String, dynamic>> fetchServerLobbyContent(
    String serverId, {
    required bool includeFeed,
    required List<String> boardKinds,
    required bool includeGiveaways,
  }) async => const {};

  @override
  Future<void> setServerLobbyEnabled(String serverId, bool enabled) async {
    final config = _demoLobby.putIfAbsent(
      serverId,
      () => <String, dynamic>{'about': '', 'faq': <dynamic>[]},
    );
    config['enabled'] = enabled;
  }

  @override
  Future<Map<String, dynamic>> saveServerLobby(
    String serverId,
    Map<String, dynamic> config,
  ) async {
    _demoLobby[serverId] = Map<String, dynamic>.from(config);
    return Map<String, dynamic>.from(config);
  }

  @override
  Future<List<YapinServerInvite>> fetchServerInvites(String serverId) async {
    return List<YapinServerInvite>.from(
      _invites.putIfAbsent(
        serverId,
        () => <YapinServerInvite>[
          YapinServerInvite(
            code: 'piko-demo',
            serverId: serverId,
            createdBy: demoUserId,
            createdAt: DateTime.now().toUtc().subtract(const Duration(days: 2)),
            uses: 12,
          ),
        ],
      ),
    );
  }

  @override
  Future<YapinServerInvite> createServerInviteLink(String serverId) async {
    final inv = YapinServerInvite(
      code: 'piko-${_uuid.v4().substring(0, 6)}',
      serverId: serverId,
      createdBy: demoUserId,
      createdAt: DateTime.now().toUtc(),
    );
    _invites.putIfAbsent(serverId, () => <YapinServerInvite>[]).insert(0, inv);
    return inv;
  }

  @override
  Future<YapinServerInvite> createSkipApplyInvite(String serverId) async {
    final inv = YapinServerInvite(
      code: 'skip-${_uuid.v4().substring(0, 6)}',
      serverId: serverId,
      createdBy: demoUserId,
      createdAt: DateTime.now().toUtc(),
      skipApply: true,
    );
    _invites.putIfAbsent(serverId, () => <YapinServerInvite>[]).insert(0, inv);
    return inv;
  }

  @override
  Future<void> setVanityInvite(String serverId, String code) async {
    final list = _invites.putIfAbsent(serverId, () => <YapinServerInvite>[]);
    list.removeWhere((i) => i.vanity);
    list.insert(
      0,
      YapinServerInvite(
        code: code.trim(),
        serverId: serverId,
        createdBy: demoUserId,
        createdAt: DateTime.now().toUtc(),
        vanity: true,
      ),
    );
  }

  @override
  Future<void> deleteServerInvite(String code) async {
    for (final list in _invites.values) {
      list.removeWhere((i) => i.code == code);
    }
  }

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
    id: _uuid.v4(),
    name: name,
    path: path,
    animated: animated,
    serverId: serverId,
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
    id: _uuid.v4(),
    name: name,
    path: path,
    animated: animated,
    serverId: serverId,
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
  Future<YapinInviteCard?> fetchInviteCard(String code) async {
    return YapinInviteCard(
      code: code,
      serverId: 'srv-piko-hq',
      name: 'Piko HQ',
      createdAt: DateTime.utc(2026, 11, 1),
      memberCount: 128,
      onlineCount: 42,
      alreadyMember: true,
      partner: true,
    );
  }

  @override
  Future<String> joinServerByInvite(String code) async => 'srv-piko-hq';

  @override
  Future<YapinServer?> fetchPublicServerById(String serverId) async =>
      _demoDiscoverableServers.where((s) => s.id == serverId).firstOrNull;

  @override
  Future<YapinServer?> fetchServerTagInfo(String serverId) async =>
      _demoDiscoverableServers.where((s) => s.id == serverId).firstOrNull;

  @override
  Future<List<YapinServer>> fetchDiscoverableServers({
    String query = '',
  }) async => <YapinServer>[
    for (final server in _demoDiscoverableServers)
      if (query.trim().isEmpty ||
          server.name.toLowerCase().contains(query.trim().toLowerCase()))
        server,
  ];

  @override
  Future<List<YapinCommunityBot>> fetchCommunityBots({
    String query = '',
    String category = '',
    String sort = 'popular',
    int offset = 0,
  }) async {
    const bots = <YapinCommunityBot>[
      YapinCommunityBot(
        id: 'demo-bot-moderator',
        name: 'Modmate',
        ownerName: 'Piko Team',
        description: 'A tidy moderation and audit companion.',
        category: 'Moderation',
        serverCount: 128,
      ),
      YapinCommunityBot(
        id: 'demo-bot-party',
        name: 'Party Pal',
        ownerName: 'Community Labs',
        description: 'Games and little moments for your community.',
        category: 'Fun',
        serverCount: 74,
      ),
    ];
    final q = query.trim().toLowerCase();
    return bots
        .where((bot) => category.isEmpty || bot.category == category)
        .where(
          (bot) =>
              q.isEmpty ||
              '${bot.name} ${bot.description} ${bot.ownerName}'
                  .toLowerCase()
                  .contains(q),
        )
        .skip(offset)
        .take(60)
        .toList();
  }

  @override
  Future<List<YapinBotServerTarget>> fetchBotAddTargets(String botId) async =>
      _demoDiscoverableServers
          .where((server) => server.ownerId == demoUserId)
          .map(
            (server) => YapinBotServerTarget(
              id: server.id,
              name: server.name,
              added:
                  _demoCommunityBotIdsByServer[server.id]?.contains(botId) ??
                  false,
            ),
          )
          .toList();

  @override
  Future<void> addCommunityBot({
    required String botId,
    required String serverId,
  }) async {
    final server = _demoDiscoverableServers
        .where((item) => item.id == serverId && item.ownerId == demoUserId)
        .firstOrNull;
    if (server == null) {
      throw StateError('Manage Server permission is required.');
    }
    _demoCommunityBotIdsByServer
        .putIfAbsent(serverId, () => <String>{})
        .add(botId);
  }

  @override
  Future<List<YapinServerBot>> fetchServerBots(String serverId) async =>
      (_demoServerBotsByServer[serverId]?.values ?? const <YapinServerBot>[])
          .toList();

  @override
  Future<void> setServerBot(
    String serverId,
    String bot,
    bool enabled,
    Map<String, dynamic> config,
  ) async {
    _demoServerBotsByServer.putIfAbsent(
      serverId,
      () => <String, YapinServerBot>{},
    )[bot] = YapinServerBot(
      bot: bot,
      enabled: enabled,
      config: Map<String, dynamic>.from(config),
    );
  }

  final List<YapinServer> _demoDiscoverableServers = <YapinServer>[
    const YapinServer(
      id: 'demo-discover-piko',
      name: 'Piko Community',
      ownerId: demoUserId,
      description: 'Chat about Piko, desktop apps, and community projects.',
      memberCount: 128,
      discoverable: true,
    ),
    const YapinServer(
      id: 'demo-discover-gaming',
      name: 'Co-op Corner',
      ownerId: 'demo-owner',
      description: 'Find teammates for relaxed co-op games.',
      memberCount: 74,
      discoverable: true,
    ),
  ];

  @override
  Future<YapinServer> createServer({
    required String name,
    String description = '',
    YapinServerTemplate template = YapinServerTemplate.blank,
    String? iconPath,
  }) async {
    final safeName = name.trim();
    if (safeName.isEmpty || safeName.length > 80) {
      throw const YapinApiException('Server name must be 1–80 characters.');
    }
    final server = YapinServer(
      id: 'demo-server-${_uuid.v4().substring(0, 8)}',
      name: safeName,
      ownerId: demoUserId,
      description: description.trim(),
      iconPath: iconPath,
      memberCount: 1,
      createdAt: DateTime.now().toUtc(),
    );
    _demoDiscoverableServers.add(server);
    _addDemoServerToWorkspace(server, template);
    return server;
  }

  @override
  Future<void> joinPublicServer(String serverId) async {
    final server = _demoDiscoverableServers
        .where((candidate) => candidate.id == serverId)
        .firstOrNull;
    if (server == null) {
      throw const YapinApiException('This demo server is no longer available.');
    }
    _addDemoServerToWorkspace(server);
  }

  void _addDemoServerToWorkspace(
    YapinServer server, [
    YapinServerTemplate template = YapinServerTemplate.blank,
  ]) {
    if (_bootstrap.servers.any((existing) => existing.id == server.id)) return;
    _demoDefaultServerOrder = <String>[..._demoDefaultServerOrder, server.id];
    final categoryId = 'demo-category-${server.id}';
    final channelId = 'demo-channel-${server.id}';
    final members = Map<String, List<String>>.from(_bootstrap.membersByServer)
      ..[server.id] = <String>[demoUserId];
    _bootstrap = BootstrapPayload(
      profiles: _bootstrap.profiles,
      servers: <YapinServer>[..._bootstrap.servers, server],
      categories: <ChannelCategory>[
        ..._bootstrap.categories,
        ChannelCategory(
          id: categoryId,
          serverId: server.id,
          name: template == YapinServerTemplate.blank
              ? 'General'
              : template.categoryName,
          position: 0,
        ),
      ],
      channels: <YapinChannel>[
        ..._bootstrap.channels,
        YapinChannel(
          id: channelId,
          kind: 'text',
          name: template.channels.first,
          serverId: server.id,
          categoryId: categoryId,
          position: 0,
        ),
        for (var index = 1; index < template.channels.length; index++)
          YapinChannel(
            id: 'demo-channel-${server.id}-$index',
            kind: template.isVoice(template.channels[index]) ? 'voice' : 'text',
            name: template.channels[index],
            serverId: server.id,
            categoryId: categoryId,
            position: index,
          ),
      ],
      dmChannels: _bootstrap.dmChannels,
      membersByServer: members,
      memberNicknames: _bootstrap.memberNicknames,
      rolesByServer: _bootstrap.rolesByServer,
      memberRolesByServer: _bootstrap.memberRolesByServer,
      friends: _bootstrap.friends,
      blockedIds: _bootstrap.blockedIds,
      unreadByChannel: _bootstrap.unreadByChannel,
      mentionsByChannel: _bootstrap.mentionsByChannel,
      mutedChannelIds: _bootstrap.mutedChannelIds,
      mutedServerIds: _bootstrap.mutedServerIds,
      emojis: _bootstrap.emojis,
      featureFlags: _bootstrap.featureFlags,
    );
  }

  @override
  Future<String?> pressMessageButton(String messageId, String customId) async {
    final iid = 'demo-interaction-${_uuid.v4()}';
    _interactionReplies[iid] = <YapinInteractionReply>[
      YapinInteractionReply(
        id: _uuid.v4(),
        interactionId: iid,
        botName: 'Base',
        content: 'Triggered `$customId` on message `$messageId`!',
        createdAt: DateTime.now().toUtc(),
      ),
    ];
    return iid;
  }

  @override
  Future<List<YapinInteractionReply>> fetchInteractionReplies(
    String interactionId,
  ) async {
    return _interactionReplies[interactionId] ??
        const <YapinInteractionReply>[];
  }

  @override
  Future<List<YapinPoll>> fetchChannelPolls(String channelId) async {
    return _polls.values.where((p) => p.channelId == channelId).toList();
  }

  @override
  Future<void> createPoll(
    String channelId, {
    required String question,
    required List<String> options,
    bool multi = false,
    int? hours,
  }) async {
    throw const YapinApiException(
      'Poll creation is unavailable in the demo repository.',
    );
  }

  @override
  Future<YapinPoll?> votePoll(String pollId, List<String> optionIds) async {
    final current = _polls[pollId];
    if (current == null) return null;
    final updated = current.copyWith(
      options: current.options.map((opt) {
        final selected = optionIds.contains(opt.id);
        final delta = (selected ? 1 : 0) - (opt.mine ? 1 : 0);
        return opt.copyWith(
          mine: selected,
          votes: (opt.votes + delta).clamp(0, 1 << 30),
        );
      }).toList(),
    );
    _polls[pollId] = updated;
    return updated;
  }

  @override
  Future<List<YapinCommand>> fetchServerCommands(String serverId) async {
    return const <YapinCommand>[
      YapinCommand(
        name: 'ban',
        description: 'Ban a member from the server',
        botName: 'Base',
        botId: 'bot-base',
        options: <YapinCommandOption>[
          YapinCommandOption(
            name: 'user',
            description: 'Member',
            required: true,
          ),
          YapinCommandOption(name: 'reason', description: 'Optional reason'),
        ],
      ),
      YapinCommand(
        name: 'kick',
        description: 'Remove a member from the server',
        botName: 'Base',
        botId: 'bot-base',
        options: <YapinCommandOption>[
          YapinCommandOption(
            name: 'user',
            description: 'Member',
            required: true,
          ),
          YapinCommandOption(name: 'reason', description: 'Optional reason'),
        ],
      ),
      YapinCommand(
        name: 'help',
        description: 'List available server commands',
        botName: 'Base',
        botId: 'bot-base',
      ),
      YapinCommand(
        name: 'analytics',
        description: 'View server activity summary',
        botName: 'Base',
        botId: 'bot-base',
      ),
      YapinCommand(
        name: 'fight',
        description: 'Challenge someone to a quick duel',
        botName: 'Battles Game',
        botId: 'bot-battles',
        options: <YapinCommandOption>[
          YapinCommandOption(
            name: 'target',
            description: 'Opponent',
            required: true,
          ),
        ],
      ),
      YapinCommand(
        name: 'daily',
        description: 'Claim your daily reward',
        botName: 'Battles Game',
        botId: 'bot-battles',
      ),
      YapinCommand(
        name: 'vote',
        description: 'Support the server and earn bonus XP',
        botName: 'Battles Game',
        botId: 'bot-battles',
      ),
    ];
  }

  @override
  Future<void> runBotCommand({
    required String channelId,
    required String botId,
    required String commandName,
    required String args,
  }) async {
    final now = DateTime.now().toUtc();
    final msg = YapinMessage(
      id: _uuid.v4(),
      channelId: channelId,
      authorId: '00000000-0000-4000-8000-000000000006',
      content: args.trim().isEmpty
          ? 'Ran `/$commandName` successfully.'
          : 'Ran `/$commandName ${args.trim()}` successfully.',
      createdAt: now,
      webhook: YapinWebhookInfo(
        id: botId,
        name: botId == 'bot-battles' ? 'Battles Game' : 'Base',
      ),
    );
    _messages.putIfAbsent(channelId, () => <YapinMessage>[]).add(msg);
    if (!_disposed) {
      _events.add(
        RtMessageEvent(
          operation: 'INSERT',
          record: <String, dynamic>{
            'id': msg.id,
            'channel_id': msg.channelId,
            'author_id': msg.authorId,
            'content': msg.content,
            'created_at': msg.createdAt.toIso8601String(),
            'webhook': <String, dynamic>{
              'id': msg.webhook!.id,
              'name': msg.webhook!.name,
            },
          },
        ),
      );
    }
  }

  @override
  Future<YapinMutuals> fetchMutuals(String otherUserId) async {
    return const YapinMutuals(
      friendIds: <String>[
        '00000000-0000-4000-8000-000000000003',
        '00000000-0000-4000-8000-000000000004',
      ],
      serverIds: <String>['srv-piko-hq', 'srv-flutter'],
    );
  }

  @override
  Future<void> setUserBlocked(String userId, {required bool blocked}) async {}

  @override
  Future<YapinPrivacySettings> fetchPrivacySettings() async => _privacySettings;

  @override
  Future<void> updatePrivacySettings({
    required YapinPrivacySettings previous,
    required YapinPrivacySettings settings,
  }) async {
    _privacySettings = settings;
  }

  YapinNotificationPreferences _notificationPreferences =
      const YapinNotificationPreferences();

  @override
  Future<YapinNotificationPreferences> fetchNotificationPreferences() async =>
      _notificationPreferences;

  @override
  Future<void> updateNotificationPreferences({
    required YapinNotificationPreferences preferences,
  }) async {
    _notificationPreferences = preferences;
  }

  @override
  Future<List<YapinAuthorizedApp>> fetchAuthorizedApps() async =>
      const <YapinAuthorizedApp>[];

  @override
  Future<void> revokeAuthorizedApp(String appId) async {}

  @override
  Future<ServerMembersSnapshot> fetchServerMembers(String serverId) async {
    final memberIds = _bootstrap.membersByServer[serverId] ?? const <String>[];
    return ServerMembersSnapshot(
      loaded: memberIds.isNotEmpty,
      memberIds: List<String>.from(memberIds),
      nicknames: Map<String, String>.from(
        _bootstrap.memberNicknames[serverId] ?? const <String, String>{},
      ),
      memberRoles: Map<String, List<String>>.from(
        _bootstrap.memberRolesByServer[serverId] ??
            const <String, List<String>>{},
      ),
      roles: List<YapinRole>.from(
        _bootstrap.rolesByServer[serverId] ?? const <YapinRole>[],
      ),
    );
  }

  @override
  Future<Map<String, List<YapinChannelOverride>>> fetchChannelOverrides(
    List<String> serverIds,
  ) async {
    return const <String, List<YapinChannelOverride>>{};
  }

  @override
  Future<void> saveChannelOverrides({
    required String serverId,
    required String channelId,
    required List<YapinChannelOverride> overrides,
  }) async {
    return;
  }

  @override
  Future<String> uploadMediaAsset({
    required String bucket,
    required String localPath,
    required String name,
    required String mime,
  }) async {
    return '$demoUserId/demo-${DateTime.now().millisecondsSinceEpoch}-$name';
  }

  @override
  Future<Map<String, String>> fetchFriendships() async {
    return Map<String, String>.from(_friends);
  }

  @override
  Future<void> sendFriendRequest({
    required String targetUsername,
    String? note,
  }) async {
    final normalized = targetUsername.trim().toLowerCase();
    if (normalized.isEmpty) {
      throw const YapinApiException('Enter a username.');
    }
    final match = _profiles.values
        .where(
          (p) => p.id != demoUserId && p.username.toLowerCase() == normalized,
        )
        .firstOrNull;
    if (match != null) {
      _friends[match.id] = 'outgoing';
      return;
    }
    final id = _uuid.v4();
    _profiles[id] = YapinProfile(
      id: id,
      username: targetUsername.trim(),
      displayName: targetUsername.trim(),
    );
    _friends[id] = 'outgoing';
  }

  @override
  Future<void> respondFriendRequest({
    required String otherUserId,
    required bool accept,
  }) async {
    if (accept) {
      _friends[otherUserId] = 'accepted';
    } else {
      _friends.remove(otherUserId);
    }
  }

  @override
  Future<void> removeFriend(String otherUserId) async {
    _friends.remove(otherUserId);
  }

  @override
  Future<String> openSelfChat() async {
    const selfDmId = 'dm-self-notes';
    if (!_dmChannels.any((c) => c.id == selfDmId)) {
      _dmChannels.insert(
        0,
        YapinChannel(
          id: selfDmId,
          kind: 'dm',
          name: 'Saved Notes',
          memberIds: const <String>[demoUserId],
          lastMessageAt: DateTime.now().toUtc(),
        ),
      );
    }
    return selfDmId;
  }

  @override
  Future<YapinChannel> createGroupDm({
    required List<String> memberIds,
    String? name,
    String? iconPath,
  }) async {
    final trimmedName = name?.trim();
    final created = YapinChannel(
      id: 'grp-${_uuid.v4().substring(0, 8)}',
      kind: 'group',
      name: (trimmedName != null && trimmedName.isNotEmpty)
          ? trimmedName
          : null,
      iconPath: iconPath,
      memberIds: <String>[
        demoUserId,
        ...memberIds.where((id) => id != demoUserId).toSet(),
      ],
      lastMessageAt: DateTime.now().toUtc(),
    );
    _dmChannels.insert(0, created);
    return created;
  }

  @override
  Future<void> updateGroupDm({
    required String channelId,
    String? name,
    String? iconPath,
  }) async {
    final idx = _dmChannels.indexWhere((c) => c.id == channelId);
    if (idx != -1) {
      _dmChannels[idx] = _dmChannels[idx].copyWith(
        name: name,
        iconPath: iconPath ?? _dmChannels[idx].iconPath,
      );
    }
  }

  @override
  Future<void> addGroupMembers({
    required String channelId,
    required List<String> memberIds,
  }) async {
    final idx = _dmChannels.indexWhere((c) => c.id == channelId);
    if (idx != -1) {
      final merged = <String>{
        ..._dmChannels[idx].memberIds,
        ...memberIds,
      }.toList();
      _dmChannels[idx] = _dmChannels[idx].copyWith(memberIds: merged);
    }
  }

  @override
  Future<void> removeGroupMember({
    required String channelId,
    required String userId,
  }) async {
    final idx = _dmChannels.indexWhere((c) => c.id == channelId);
    if (idx != -1) {
      final updated = _dmChannels[idx].memberIds
          .where((id) => id != userId)
          .toList();
      _dmChannels[idx] = _dmChannels[idx].copyWith(memberIds: updated);
    }
  }

  @override
  Future<void> leaveGroupDm({
    required String channelId,
    bool block = false,
  }) async {
    _dmChannels.removeWhere((c) => c.id == channelId);
  }

  @override
  Future<List<String>> searchServerMembers(
    String serverId,
    String query,
  ) async {
    final q = query.trim().toLowerCase();
    if (q.length < 2) return const <String>[];
    final members = _bootstrap.membersByServer[serverId] ?? const <String>[];
    return members.where((uid) {
      final p = _profiles[uid];
      if (p == null) return false;
      return p.username.toLowerCase().contains(q) ||
          p.effectiveName.toLowerCase().contains(q);
    }).toList();
  }

  @override
  VoiceSession createVoiceSession() => DemoVoiceSession();

  @override
  Future<YapinVoiceTicket> requestVoiceTicket(String channelId, {Uri? lostServer}) async =>
      YapinVoiceTicket(
        url: Uri.parse('wss://demo.invalid'),
        token: '',
        encrypted: true,
        serverMuted: false,
        usesCloudflare: false,
        isFallback: false,
      );

  @override
  bool sendVoicePresence({
    required String serverId,
    required String? channelId,
    required bool muted,
    required bool deafened,
    bool sharing = false,
  }) => true;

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
            'st': 'online',
          },
          <String, dynamic>{
            'uid': '00000000-0000-4000-8000-000000000004',
            'st': 'dnd',
          },
          <String, dynamic>{
            'uid': '00000000-0000-4000-8000-000000000005',
            'st': 'idle',
          },
          <String, dynamic>{
            'uid': '00000000-0000-4000-8000-000000000006',
            'st': 'online',
          },
          <String, dynamic>{
            'uid': '00000000-0000-4000-8000-000000000007',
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
  void sendPresence(String status) {
    if (!_disposed) {
      _events.add(
        RtPresenceEvent(
          full: false,
          rows: <Map<String, dynamic>>[
            <String, dynamic>{'uid': demoUserId, 'st': status},
          ],
        ),
      );
    }
  }

  @override
  void askPresence({required List<String> ids, String? serverId}) {}

  @override
  Future<Map<String, String>> fetchWhoOnline({
    String? serverId,
    List<String> extraIds = const <String>[],
  }) async {
    return const <String, String>{
      '00000000-0000-4000-8000-000000000001': 'online',
      '00000000-0000-4000-8000-000000000002': 'online',
      '00000000-0000-4000-8000-000000000003': 'online',
      '00000000-0000-4000-8000-000000000004': 'dnd',
      '00000000-0000-4000-8000-000000000005': 'idle',
      '00000000-0000-4000-8000-000000000006': 'online',
      '00000000-0000-4000-8000-000000000007': 'online',
    };
  }

  @override
  Future<void> sendHeartbeat(String status) async {}

  @override
  Future<String?> fetchMyStatusPref() async => 'online';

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
