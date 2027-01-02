// Current plugins retain the single-window adapter used by Piko's native
// desktop shell while the nativeapi migration settles.
// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart' show windowManager;
import 'package:uuid/uuid.dart';

import '../../core/cache/piko_cache_store.dart';
import '../../core/models/channel.dart';
import '../../core/models/forum_post.dart';
import '../../core/models/bot.dart';
import '../../core/models/command.dart';
import '../../core/models/emoji.dart';
import '../../core/models/message.dart';
import '../../core/models/media_picker.dart';
import '../../core/models/profile.dart';
import '../../core/models/server.dart';
import '../../core/models/server_member_profile.dart';
import '../../core/models/server_event.dart';
import '../../core/models/server_onboarding.dart';
import '../../core/models/server_template.dart';
import '../../core/network/yapin_http_client.dart';
import '../../core/platform/native_media_bridge.dart';
import '../../core/platform/desktop_notifications.dart';
import '../../core/platform/memory_budget.dart';
import '../../core/realtime/realtime_models.dart';
import '../../core/realtime/yapin_realtime_client.dart';
import '../../core/repositories/workspace_repository.dart';
import '../auth/auth_controller.dart';
import '../settings/settings_controller.dart';
import 'widgets/rich_text_renderer.dart';
import 'message_history.dart';
import 'workspace_state.dart';

final workspaceRepositoryProvider = Provider<WorkspaceRepository?>((ref) {
  final (status, userId) = ref.watch(
    authControllerProvider.select((a) => (a.status, a.session?.user.id)),
  );
  if (status == AuthStatus.demo) {
    final repo = DemoWorkspaceRepository();
    ref.onDispose(() {
      unawaited(repo.dispose());
    });
    return repo;
  }
  if (status == AuthStatus.authenticated && userId != null) {
    final httpClient = YapinHttpClient(
      getAccessToken: () =>
          ref.read(authControllerProvider).session?.accessToken,
      refreshAccessToken: () =>
          ref.read(authControllerProvider.notifier).refreshActiveSession(),
      onMfaRequired: () =>
          ref.read(authControllerProvider.notifier).markMfaRequired(),
      useHetznerProxyGetter: () =>
          ref.read(settingsControllerProvider).useHetznerProxy,
    );
    final realtimeClient = YapinRealtimeClient(
      useBinaryV2: ref.read(settingsControllerProvider).useBinaryRealtime,
    );
    final repo = LiveYapinRepository(
      httpClient: httpClient,
      realtimeClient: realtimeClient,
      currentUserId: userId,
    );
    ref.onDispose(() {
      unawaited(repo.dispose());
    });
    return repo;
  }
  return null;
});

final serverLobbyProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>(
      (ref, serverId) => ref
          .watch(workspaceControllerProvider.notifier)
          .fetchServerLobby(serverId),
    );

final serverLobbyContentProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, serverId) async {
      final config = await ref.watch(serverLobbyProvider(serverId).future);
      if (!ref.mounted || config['enabled'] != true) return const {};
      return ref
          .read(workspaceControllerProvider.notifier)
          .fetchServerLobbyContent(serverId, config);
    });

final workspaceControllerProvider =
    NotifierProvider<WorkspaceController, WorkspaceState>(
      WorkspaceController.new,
    );

class WorkspaceController extends Notifier<WorkspaceState> {
  static const Uuid _uuid = Uuid();
  static const int maxCachedChannels = 6;
  static const int maxMessagesPerInactiveChannel = 60;
  static const int maxMessagesPerActiveChannel = 400;
  static const int maxRetainedServerMemberLists = 3;
  static const int maxRetainedProfiles = 900;

  PikoMemoryBudget _budget = PikoMemoryBudget.standard;

  /// Applies an adaptive memory budget and trims retained workspace caches.
  void applyMemoryBudget(PikoMemoryBudget budget) {
    _budget = budget;
    if (_recentServerMemberLists.length > _budget.maxRetainedServerMemberLists) {
      _recentServerMemberLists.removeRange(
        _budget.maxRetainedServerMemberLists,
        _recentServerMemberLists.length,
      );
    }
    _enforceServerMemberListBudget();
    final bounded = _boundedHistory(state);
    if (!identical(bounded, state)) state = bounded;
    _pruneInviteCardsIfNeeded();
    _pruneProfilesIfNeeded();
  }

  /// Drops non-essential cached histories, member lists, roles, commands,
  /// invite cards, presence entries, and profiles on OS memory pressure.
  void handleMemoryPressure({bool critical = false}) {
    final activeServer = state.activeServerId ?? state.activeChannel?.serverId;
    _recentServerMemberLists.clear();
    if (activeServer != null && activeServer.isNotEmpty) {
      _recentServerMemberLists.add(activeServer);
    }
    _enforceServerMemberListBudget();

    final activeChannel = state.activeChannelId;
    if (state.messagesByChannel.length > 1 && activeChannel != null) {
      final keepRows = state.messagesByChannel[activeChannel];
      final retained = <String, List<YapinMessage>>{
        activeChannel: ?keepRows,
        for (final entry in state.messagesByChannel.entries)
          if (entry.key != activeChannel &&
              entry.value.any((m) => m.sendStatus != MessageSendStatus.sent))
            entry.key: entry.value,
      };
      final retainedIds = <String>{
        for (final rows in retained.values)
          for (final row in rows) row.id,
      };
      Map<String, T> keepByMsg<T>(Map<String, T> source) {
        if (source.isEmpty) return source;
        return Map<String, T>.from(source)
          ..removeWhere((id, _) => !retainedIds.contains(id));
      }

      _recentChannelIds
        ..clear()
        ..add(activeChannel);
      _loadedHistoryChannels.removeWhere((id) => !retained.containsKey(id));
      state = state.copyWith(
        messagesByChannel: retained,
        reactionsByMessage: keepByMsg(state.reactionsByMessage),
        pollsByMessageId: keepByMsg(state.pollsByMessageId),
        ephemeralRepliesByMessage: keepByMsg(state.ephemeralRepliesByMessage),
        inviteCardsByCode: critical
            ? const <String, YapinInviteCard>{}
            : state.inviteCardsByCode,
      );
    } else if (critical && state.inviteCardsByCode.isNotEmpty) {
      state = state.copyWith(
        inviteCardsByCode: const <String, YapinInviteCard>{},
      );
    }

    final targetProfiles = critical
        ? (_budget.maxRetainedProfiles ~/ 2)
        : _budget.maxRetainedProfiles;
    _pruneProfilesIfNeeded(maxEntriesOverride: targetProfiles, slackOverride: 0);
  }

  WorkspaceRepository? _repo;
  StreamSubscription<RealtimeEvent>? _eventSub;
  StreamSubscription<RealtimeConnectionState>? _connSub;
  Timer? _heartbeatTimer;
  Timer? _discoverSearchTimer;
  Timer? _discoverBotSearchTimer;
  int _discoverRequestGeneration = 0;
  int _discoverBotRequestGeneration = 0;
  bool _stickersHydrated = false;
  final Map<String, Timer> _typingTimers = <String, Timer>{};
  final Map<String, Timer> _serverMuteTimers = <String, Timer>{};
  Timer? _presenceFlushTimer;
  Map<String, String>? _pendingPresenceUpdates;
  final Set<String> _reading = {};
  final Set<String> _readAgain = {};
  final List<String> _recentChannelIds = <String>[];
  final List<String> _recentServerMemberLists = <String>[];
  final Set<String> _loadedHistoryChannels = <String>{};
  final Set<String> _hydratedMembersServers = <String>{};
  final Set<String> _inFlightEmojiIds = <String>{};
  final Map<String, Future<void>> _memberLoads = <String, Future<void>>{};
  final Map<String, Future<YapinProfile?>> _profileLoads =
      <String, Future<YapinProfile?>>{};
  int _generation = 0;

  @override
  WorkspaceState build() {
    final repo = ref.watch(workspaceRepositoryProvider);
    final previous = _repo;
    _repo = repo;
    if (!identical(previous, repo)) {
      _cancelSubscriptions();
      _resetRuntimeCaches();
    }

    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      final nextToken = next.session?.accessToken;
      final prevToken = prev?.session?.accessToken;
      if (next.status == AuthStatus.authenticated &&
          nextToken != null &&
          nextToken != prevToken) {
        _repo?.updateAccessToken(nextToken);
      }
    });

    ref.onDispose(_cancelSubscriptions);

    final gen = ++_generation;
    if (repo == null) {
      return const WorkspaceState();
    }

    Future<void>.microtask(() => _initialize(repo, gen));
    return WorkspaceState(
      isBootstrapping: true,
      isDemo: repo.isDemo,
      currentUserId: repo.currentUserId,
    );
  }

  void _resetRuntimeCaches() {
    _stickersHydrated = false;
    _recentChannelIds.clear();
    _recentServerMemberLists.clear();
    _loadedHistoryChannels.clear();
    _hydratedMembersServers.clear();
    _inFlightEmojiIds.clear();
    _memberLoads.clear();
    _profileLoads.clear();
  }

  void _cancelSubscriptions() {
    ++_generation;
    _reading.clear();
    _readAgain.clear();
    _eventSub?.cancel();
    _eventSub = null;
    _connSub?.cancel();
    _connSub = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _discoverSearchTimer?.cancel();
    _discoverBotSearchTimer?.cancel();
    _discoverSearchTimer = null;
    _discoverRequestGeneration++;
    for (final timer in _typingTimers.values) {
      timer.cancel();
    }
    _typingTimers.clear();
    for (final timer in _serverMuteTimers.values) {
      timer.cancel();
    }
    _serverMuteTimers.clear();
    _presenceFlushTimer?.cancel();
    _presenceFlushTimer = null;
    _pendingPresenceUpdates = null;
  }

  Future<void> _initialize(WorkspaceRepository repo, int gen) async {
    try {
      final auth = ref.read(authControllerProvider);
      if (!repo.isDemo && auth.deviceId != null) {
        unawaited(repo.noteDevice(auth.deviceId!).catchError((_) {}));
      }

      final cache = ref.read(pikoCacheStoreProvider);
      // Start the network request alongside independent disk reads.
      final (payload, mergedProfiles, mergedEmojis) = await (
        repo.bootstrap(),
        cache.getCachedProfiles(),
        cache.getCachedEmojis(),
      ).wait;
      if (!ref.mounted || gen != _generation) return;
      unawaited(cache.putProfiles(payload.profiles.values));
      if (payload.emojis.isNotEmpty) {
        unawaited(
          cache.putEmojiMaps(payload.emojis.map((e) => e.toCacheJson())),
        );
      }

      for (final entry in payload.profiles.entries) {
        final existing = mergedProfiles[entry.key];
        mergedProfiles[entry.key] = existing != null
            ? existing.mergeWith(entry.value)
            : entry.value;
      }
      for (final emoji in payload.emojis) {
        mergedEmojis[emoji.id] = emoji;
      }

      String? initialServerId;
      String? initialChannelId;
      if (payload.servers.isNotEmpty) {
        initialServerId = payload.servers.first.id;
      } else if (payload.dmChannels.isNotEmpty) {
        initialChannelId = payload.dmChannels.first.id;
      }

      var initialState = WorkspaceState(
        isBootstrapping: false,
        isDemo: repo.isDemo,
        currentUserId: repo.currentUserId,
        navSection: initialServerId != null
            ? WorkspaceNavSection.server
            : WorkspaceNavSection.dms,
        profiles: mergedProfiles,
        servers: payload.servers,
        categories: payload.categories,
        channels: payload.channels,
        dmChannels: payload.dmChannels,
        membersByServer: payload.membersByServer,
        memberNicknames: payload.memberNicknames,
        rolesByServer: payload.rolesByServer,
        memberRolesByServer: payload.memberRolesByServer,
        featureFlagsByKey: payload.featureFlagsByKey,
        unreadByChannel: payload.unreadByChannel,
        mentionsByChannel: payload.mentionsByChannel,
        mutedChannelIds: payload.mutedChannelIds,
        mutedServerIds: payload.mutedServerIds,
        blockedUserIds: payload.blockedIds,
        friends: payload.friends,
        showingFriendsView: initialServerId == null && initialChannelId == null,
        emojisById: mergedEmojis,
        activeServerId: initialServerId,
        activeChannelId: initialChannelId,
      );
      if (initialServerId != null) {
        final visibleTextChannels = initialState
            .channelsForServer(initialServerId)
            .where((c) => c.isTextLike)
            .toList();
        if (visibleTextChannels.isNotEmpty) {
          initialChannelId = visibleTextChannels.first.id;
          initialState = initialState.copyWith(
            activeChannelId: initialChannelId,
            showingFriendsView: false,
          );
        }
      }
      state = initialState;
      unawaited(_hydrateServerNotificationSettings(repo, gen));
      _primeServerMemberListRecency(initialServerId);
      _pruneProfilesIfNeeded();
      final friendAndBlockIds = <String>{
        ...payload.friends.keys,
        ...payload.blockedIds,
      }.where((id) => !mergedProfiles.containsKey(id)).toList();
      if (friendAndBlockIds.isNotEmpty) {
        unawaited(_fetchProfilesDeduplicated(repo, friendAndBlockIds));
      }

      _eventSub = repo.liveEvents.listen((event) {
        if (gen == _generation) _handleRealtimeEvent(event);
      });
      var initialPresenceSent = false;
      _connSub = repo.connectionStates.listen((connState) {
        if (gen == _generation && ref.mounted) {
          final wasConnected =
              state.connectionState == RealtimeConnectionState.connected;
          state = state.copyWith(connectionState: connState);
          if (connState == RealtimeConnectionState.connected) {
            if (!wasConnected && !repo.isDemo) {
              // A reconnect can leave a gap in server-side change delivery.
              // Refresh the active roster and allow other rosters to refresh
              // the next time their server is opened.
              _hydratedMembersServers.clear();
              final activeServerId = state.activeServerId;
              if (activeServerId != null) {
                unawaited(
                  _hydrateServerMembers(activeServerId, gen, force: true),
                );
              }
            }
            if (!repo.isDemo && initialPresenceSent && !wasConnected) {
              final myStatus = ref
                  .read(settingsControllerProvider)
                  .presenceStatus;
              repo.sendPresence(myStatus);
            }
            unawaited(
              _refreshPresence(serverId: state.activeServerId, gen: gen),
            );
            final activeCid = state.activeChannelId;
            if (initialPresenceSent &&
                !wasConnected &&
                activeCid != null &&
                _loadedHistoryChannels.contains(activeCid)) {
              unawaited(loadMessages(activeCid));
            }
          }
        }
      });

      final token = auth.session?.accessToken ?? 'demo-token';
      await repo.connectRealtime(token);
      if (gen != _generation) return;
      _syncTopics();

      final settingsCtrl = ref.read(settingsControllerProvider.notifier);
      var myStatus = ref.read(settingsControllerProvider).presenceStatus;
      if (!repo.isDemo) {
        try {
          final serverPref = await repo.fetchMyStatusPref();
          if (gen == _generation && serverPref != null) {
            myStatus = serverPref;
            settingsCtrl.setPresenceStatus(serverPref);
          }
        } on Object {
          // Non-fatal.
        }
      }
      if (gen != _generation) return;
      final initialPresence = Map<String, String>.from(state.presenceByUser)
        ..[repo.currentUserId] = myStatus == 'invisible' ? 'off' : myStatus;
      state = state.copyWith(presenceByUser: initialPresence);
      if (!repo.isDemo) {
        repo.sendPresence(myStatus);
        initialPresenceSent = true;
        unawaited(repo.sendHeartbeat(myStatus).catchError((_) {}));
        _heartbeatTimer?.cancel();
        _heartbeatTimer = Timer.periodic(const Duration(seconds: 45), (_) {
          if (gen != _generation || !ref.mounted) return;
          final st = ref.read(settingsControllerProvider).presenceStatus;
          unawaited(repo.sendHeartbeat(st).catchError((_) {}));
        });
      }
      unawaited(_refreshPresence(serverId: initialServerId, gen: gen));
      unawaited(_loadServerFolders(gen));
      unawaited(
        _hydrateReferencedEntities(<String>[
          for (final p in mergedProfiles.values) ...<String>[
            if (p.customStatus != null) p.customStatus!,
            p.bio,
          ],
        ], gen),
      );

      final overrideServerIds = payload.servers
          .where(
            (s) => state.isFeatureFlagEnabled('channel_perms', serverId: s.id),
          )
          .map((s) => s.id)
          .toList();
      if (overrideServerIds.isNotEmpty) {
        unawaited(_hydrateChannelOverrides(overrideServerIds, gen));
      }
      if (initialChannelId != null) {
        await loadMessages(initialChannelId);
        if (!ref.mounted || gen != _generation) return;
      }
      if (initialServerId != null) {
        unawaited(_hydrateServerMembers(initialServerId, gen));
        unawaited(_loadServerCommands(initialServerId, gen));
      }
    } on Object catch (err) {
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        isBootstrapping: false,
        errorMessage: err.toString(),
      );
    }
  }

  Future<void> reload() async {
    final repo = _repo;
    if (repo == null) return;
    _cancelSubscriptions();
    _resetRuntimeCaches();
    final gen = ++_generation;
    state = state.copyWith(isBootstrapping: true, clearError: true);
    await _initialize(repo, gen);
  }

  void openServerLobby(String serverId) {
    if (state.activeServerId != serverId ||
        state.navSection != WorkspaceNavSection.server) {
      return;
    }
    state = state.copyWith(
      activeChannelId: null,
      showingServerLobby: true,
      messageSearchQuery: '',
      clearNotice: true,
    );
    _syncTopics();
  }

  Future<void> selectServer(String? serverId) async {
    final targetSection = serverId == null
        ? WorkspaceNavSection.dms
        : WorkspaceNavSection.server;
    if (serverId == state.activeServerId && state.navSection == targetSection) {
      return;
    }
    String? nextChannelId;
    if (serverId == null) {
      final dms = state.filteredDmChannels;
      if (dms.isNotEmpty) nextChannelId = dms.first.id;
    } else {
      final list = state
          .channelsForServer(serverId)
          .where((c) => c.isTextLike)
          .toList();
      if (list.isNotEmpty) nextChannelId = list.first.id;
    }

    state = state.copyWith(
      navSection: targetSection,
      activeServerId: serverId,
      activeChannelId: nextChannelId,
      showingServerLobby: false,
      showingFriendsView: serverId == null && nextChannelId == null,
      messageSearchQuery: '',
      channelFilter: '',
      clearNotice: true,
    );
    if (serverId != null) {
      _rememberServerMemberList(serverId);
    }
    _syncTopics();
    if (nextChannelId != null) {
      await _openAndMarkRead(nextChannelId);
    }
    if (serverId != null) {
      unawaited(_hydrateServerMembers(serverId, _generation));
      if (!state.commandsByServer.containsKey(serverId)) {
        unawaited(_loadServerCommands(serverId, _generation));
      }
    }
    unawaited(_refreshPresence(serverId: serverId, gen: _generation));
  }

  Future<void> _refreshPresence({
    required String? serverId,
    required int gen,
  }) async {
    final repo = _repo;
    if (repo == null || gen != _generation) return;

    final extra = <String>{};
    for (final dm in state.dmChannels) {
      extra.addAll(dm.memberIds);
    }
    if (serverId != null) {
      extra.addAll(
        (state.membersByServer[serverId] ?? const <String>[]).take(300),
      );
    }
    extra.remove(state.currentUserId);
    final extraList = extra.take(500).toList();
    repo.askPresence(ids: extraList, serverId: serverId);

    try {
      final onlineMap = await repo.fetchWhoOnline(
        serverId: serverId,
        extraIds: extraList,
      );
      if (gen != _generation || onlineMap.isEmpty) return;
      final next = Map<String, String>.from(state.presenceByUser)
        ..addAll(onlineMap);
      final selfPref = ref.read(settingsControllerProvider).presenceStatus;
      next[state.currentUserId] = selfPref == 'invisible' ? 'off' : selfPref;
      state = state.copyWith(presenceByUser: next);
    } on Object {
      // Non-fatal presence refresh.
    }
  }

  Future<void> _hydrateChannelOverrides(List<String> serverIds, int gen) async {
    final repo = _repo;
    if (repo == null || serverIds.isEmpty || gen != _generation) return;
    try {
      final fetched = await repo.fetchChannelOverrides(serverIds);
      if (gen != _generation || !ref.mounted) return;
      final next = Map<String, List<YapinChannelOverride>>.from(
        state.channelOverridesByServer,
      );
      for (final sid in serverIds) {
        next[sid] = fetched[sid] ?? const <YapinChannelOverride>[];
      }
      state = state.copyWith(channelOverridesByServer: next);
      _ensureActiveChannelVisible();
    } on Object {
      // Non-fatal: fall back to base server and channel flags.
    }
  }

  void _ensureActiveChannelVisible() {
    if (state.navSection != WorkspaceNavSection.server ||
        state.showingServerLobby) {
      return;
    }
    final active = state.activeChannel;
    if (active != null && (active.isDm || state.canViewChannel(active))) {
      return;
    }
    final sid = state.activeServerId ?? active?.serverId;
    if (sid == null) return;
    final fallback = state
        .channelsForServer(sid)
        .where((c) => c.isTextLike)
        .firstOrNull;
    if (active == null && fallback == null) return;
    if (active?.id == fallback?.id) return;
    state = state.copyWith(activeChannelId: fallback?.id);
    _syncTopics();
    if (fallback != null) {
      unawaited(_openAndMarkRead(fallback.id));
    }
  }

  Future<void> _hydrateServerMembers(
    String serverId,
    int gen, {
    bool force = false,
  }) {
    final pending = _memberLoads[serverId];
    if (pending != null) return pending;
    final request = _hydrateServerMembersOnce(serverId, gen, force: force);
    _memberLoads[serverId] = request;
    return request.whenComplete(() {
      if (identical(_memberLoads[serverId], request)) {
        _memberLoads.remove(serverId);
      }
    });
  }

  Future<void> _hydrateServerMembersOnce(
    String serverId,
    int gen, {
    bool force = false,
  }) async {
    final repo = _repo;
    if (repo == null || gen != _generation) return;
    if (!force && _hydratedMembersServers.contains(serverId)) {
      // Member profiles are hydrated lazily by the visible rows that need them.
      return;
    }

    final loading = Set<String>.from(state.loadingMembersServers)
      ..add(serverId);
    state = state.copyWith(loadingMembersServers: loading);

    try {
      ServerMembersSnapshot? snap;
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final response = await repo.fetchServerMembers(serverId);
          if (response.loaded) {
            snap = response;
            break;
          }
        } on Object {
          if (attempt == 1) rethrow;
        }
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          if (gen != _generation) return;
        }
      }
      if (gen != _generation) return;
      if (snap == null) {
        state = state.copyWith(
          loadingMembersServers: Set<String>.from(state.loadingMembersServers)
            ..remove(serverId),
          memberLoadErrors: Set<String>.from(state.memberLoadErrors)
            ..add(serverId),
        );
        return;
      }

      final nextMembers = Map<String, List<String>>.from(state.membersByServer)
        ..[serverId] = snap.memberIds;
      final nextNicks = Map<String, Map<String, String>>.from(
        state.memberNicknames,
      );
      final nextMemberRoles = Map<String, Map<String, List<String>>>.from(
        state.memberRolesByServer,
      );
      final nextRoles = Map<String, List<YapinRole>>.from(state.rolesByServer);
      if (snap.memberIds.isEmpty) {
        nextNicks[serverId] = const <String, String>{};
        nextMemberRoles[serverId] = const <String, List<String>>{};
        nextRoles[serverId] = const <YapinRole>[];
      } else {
        nextNicks[serverId] = snap.nicknames;
        if (snap.memberRoles.isNotEmpty) {
          nextMemberRoles[serverId] = snap.memberRoles;
        }
        if (snap.roles.isNotEmpty) nextRoles[serverId] = snap.roles;
      }

      state = state.copyWith(
        membersByServer: nextMembers,
        memberNicknames: nextNicks,
        memberRolesByServer: nextMemberRoles,
        rolesByServer: nextRoles,
        memberLoadErrors: Set<String>.from(state.memberLoadErrors)
          ..remove(serverId),
      );
      _ensureActiveChannelVisible();
      if (gen != _generation) return;
      _hydratedMembersServers.add(serverId);
      _enforceServerMemberListBudget();
      state = state.copyWith(
        loadingMembersServers: Set<String>.from(state.loadingMembersServers)
          ..remove(serverId),
      );
      unawaited(_refreshPresence(serverId: serverId, gen: gen));
    } on Object {
      if (gen == _generation) {
        state = state.copyWith(
          loadingMembersServers: Set<String>.from(state.loadingMembersServers)
            ..remove(serverId),
          memberLoadErrors: Set<String>.from(state.memberLoadErrors)
            ..add(serverId),
        );
      }
    }
  }

  Future<List<String>> searchServerMembers(
    String serverId,
    String query,
  ) async {
    final repo = _repo;
    if (repo == null) return const <String>[];
    final gen = _generation;
    final ids = await repo.searchServerMembers(serverId, query);
    if (!ref.mounted || gen != _generation) return ids;
    final missing = ids.where((id) => !state.profiles.containsKey(id)).toList();
    if (missing.isNotEmpty) {
      final fetched = await _fetchProfilesDeduplicated(repo, missing);
      if (!ref.mounted || gen != _generation) return ids;
      if (fetched.isNotEmpty) {
        unawaited(ref.read(pikoCacheStoreProvider).putProfiles(fetched));
        final profiles = Map<String, YapinProfile>.from(state.profiles);
        for (final p in fetched) {
          final existing = profiles[p.id];
          profiles[p.id] = existing != null ? existing.mergeWith(p) : p;
        }
        state = state.copyWith(profiles: profiles);
        _pruneProfilesIfNeeded();
      }
    }
    return ids;
  }

  /// Lazily fetches profiles for the given user ids (e.g. rows that just
  /// scrolled into view) without hydrating an entire server upfront.
  Future<void> ensureProfiles(Iterable<String> ids) async {
    final repo = _repo;
    if (repo == null) return;
    final missing = ids
        .where((id) => id.isNotEmpty && !state.profiles.containsKey(id))
        .toSet()
        .toList();
    if (missing.isEmpty) return;
    await _fetchProfilesDeduplicated(repo, missing);
  }

  Future<List<YapinProfile>> _fetchProfilesDeduplicated(
    WorkspaceRepository repo,
    List<String> ids,
  ) async {
    final gen = _generation;
    final uniqueIds = ids.toSet().toList();
    final toFetch = uniqueIds
        .where(
          (id) =>
              !state.profiles.containsKey(id) && !_profileLoads.containsKey(id),
        )
        .toList();
    if (toFetch.isNotEmpty) {
      final batch = repo.fetchProfiles(toFetch);
      for (final id in toFetch) {
        _profileLoads[id] = batch.then(
          (profiles) =>
              profiles.where((profile) => profile.id == id).firstOrNull,
          onError: (Object error, StackTrace stack) => null,
        );
      }
      try {
        final fetched = await batch;
        if (!ref.mounted || gen != _generation) return const <YapinProfile>[];
        if (fetched.isNotEmpty) {
          unawaited(ref.read(pikoCacheStoreProvider).putProfiles(fetched));
          final profiles = Map<String, YapinProfile>.from(state.profiles);
          for (final profile in fetched) {
            final existing = profiles[profile.id];
            profiles[profile.id] = existing != null
                ? existing.mergeWith(profile)
                : profile;
          }
          state = state.copyWith(profiles: profiles);
          _pruneProfilesIfNeeded();
        }
      } finally {
        for (final id in toFetch) {
          unawaited(_profileLoads.remove(id));
        }
      }
    }
    if (!ref.mounted || gen != _generation) return const <YapinProfile>[];
    final results = <YapinProfile>[];
    for (final id in uniqueIds) {
      final cached = state.profiles[id];
      if (cached != null) {
        results.add(cached);
        continue;
      }
      final pending = _profileLoads[id];
      if (pending == null) continue;
      final profile = await pending;
      if (!ref.mounted || gen != _generation) return const <YapinProfile>[];
      if (profile != null) results.add(profile);
    }
    return results;
  }

  void selectFavorites() {
    state = state.copyWith(
      navSection: WorkspaceNavSection.favorites,
      activeServerId: null,
      showingFriendsView: false,
      channelFilter: '',
      clearNotice: true,
    );
  }

  Future<void> selectDiscover() async {
    state = state.copyWith(
      navSection: WorkspaceNavSection.discover,
      clearNotice: true,
    );
    await loadDiscoverableServers(query: state.discoverQuery);
  }

  void selectExploreSection(WorkspaceExploreSection section) {
    state = state.copyWith(exploreSection: section);
    if (section == WorkspaceExploreSection.bots &&
        state.discoverableBots.isEmpty &&
        !state.isLoadingDiscoverBots) {
      unawaited(loadDiscoverableBots());
    }
  }

  Future<void> loadDiscoverableServers({String query = ''}) async {
    final repo = _repo;
    if (repo == null) return;
    final request = ++_discoverRequestGeneration;
    state = state.copyWith(discoverQuery: query, isLoadingDiscover: true);
    try {
      final servers = await repo.fetchDiscoverableServers(query: query);
      if (!ref.mounted || request != _discoverRequestGeneration) return;
      state = state.copyWith(
        discoverableServers: servers,
        isLoadingDiscover: false,
      );
    } on Object catch (err) {
      if (!ref.mounted || request != _discoverRequestGeneration) return;
      state = state.copyWith(
        isLoadingDiscover: false,
        noticeMessage: 'Could not load Discover: $err',
      );
    }
  }

  Future<void> loadDiscoverableBots({
    String query = '',
    String category = '',
    String sort = 'popular',
  }) async {
    final repo = _repo;
    if (repo == null) return;
    final request = ++_discoverBotRequestGeneration;
    state = state.copyWith(isLoadingDiscoverBots: true);
    try {
      final bots = await repo.fetchCommunityBots(
        query: query,
        category: category,
        sort: sort,
      );
      if (!ref.mounted || request != _discoverBotRequestGeneration) return;
      state = state.copyWith(
        discoverableBots: bots,
        isLoadingDiscoverBots: false,
      );
    } on Object catch (err) {
      if (!ref.mounted || request != _discoverBotRequestGeneration) return;
      state = state.copyWith(
        isLoadingDiscoverBots: false,
        noticeMessage: 'Could not load bots: $err',
      );
    }
  }

  void setDiscoverBotQuery(
    String query, {
    String category = '',
    String sort = 'popular',
  }) {
    _discoverBotSearchTimer?.cancel();
    _discoverBotSearchTimer = Timer(const Duration(milliseconds: 260), () {
      if (ref.mounted && state.navSection == WorkspaceNavSection.discover) {
        unawaited(
          loadDiscoverableBots(query: query, category: category, sort: sort),
        );
      }
    });
  }

  Future<List<YapinBotServerTarget>> fetchBotAddTargets(String botId) async {
    final repo = _repo;
    if (repo == null) throw StateError('Not connected to a workspace.');
    return repo.fetchBotAddTargets(botId);
  }

  Future<String?> addCommunityBot({
    required String botId,
    required String serverId,
  }) async {
    if (!state.hasPermission(serverId, 'manage_server')) {
      return 'Manage Server permission is required.';
    }
    final repo = _repo;
    if (repo == null) return 'You are not connected to a workspace.';
    try {
      await repo.addCommunityBot(botId: botId, serverId: serverId);
      return null;
    } on Object catch (err) {
      return 'Could not add bot: $err';
    }
  }

  Future<List<YapinServerBot>> fetchServerBots(String serverId) async {
    final repo = _repo;
    if (!state.hasPermission(serverId, 'manage_server')) {
      throw StateError('Manage Server permission is required.');
    }
    if (repo == null) throw StateError('Not connected to a workspace.');
    return repo.fetchServerBots(serverId);
  }

  Future<String?> setServerBot(
    String serverId,
    String bot,
    bool enabled,
    Map<String, dynamic> config,
  ) async {
    if (!state.hasPermission(serverId, 'manage_server')) {
      return 'Manage Server permission is required.';
    }
    final repo = _repo;
    if (repo == null) return 'You are not connected to a workspace.';
    try {
      await repo.setServerBot(serverId, bot, enabled, config);
      return null;
    } on Object catch (err) {
      return 'Could not update bot: $err';
    }
  }

  void setDiscoverQuery(String query) {
    state = state.copyWith(discoverQuery: query);
    _discoverSearchTimer?.cancel();
    _discoverSearchTimer = Timer(const Duration(milliseconds: 260), () {
      if (ref.mounted && state.navSection == WorkspaceNavSection.discover) {
        unawaited(loadDiscoverableServers(query: query));
      }
    });
  }

  Future<String?> createServer({
    required String name,
    String description = '',
    YapinServerTemplate template = YapinServerTemplate.blank,
    PickedLocalFile? iconFile,
  }) async {
    final repo = _repo;
    if (repo == null) return 'You are not connected to a workspace.';
    try {
      String? iconPath;
      if (iconFile != null) {
        iconPath = await repo.uploadMediaAsset(
          bucket: 'icons',
          localPath: iconFile.path,
          name: iconFile.name,
          mime: iconFile.mime,
        );
        if (!ref.mounted) {
          return 'The workspace closed before upload completed.';
        }
      }
      final server = await repo.createServer(
        name: name,
        description: description,
        template: template,
        iconPath: iconPath,
      );
      if (!ref.mounted) {
        return 'The workspace closed before the server was created.';
      }
      await reload();
      if (!ref.mounted) {
        return 'The workspace closed before the server was selected.';
      }
      await selectServer(server.id);
      if (!ref.mounted) {
        return 'The workspace closed before the server was selected.';
      }
      state = state.copyWith(noticeMessage: 'Server created.');
      return null;
    } on Object catch (err) {
      final message = 'Could not create server: $err';
      if (ref.mounted) state = state.copyWith(noticeMessage: message);
      return message;
    }
  }

  void selectFriendsView() {
    state = state.copyWith(
      navSection: WorkspaceNavSection.dms,
      activeServerId: null,
      showingFriendsView: true,
      clearNotice: true,
    );
  }

  Future<void> _loadServerFolders(int gen) async {
    final repo = _repo;
    if (repo == null) return;
    try {
      final folders = await repo.fetchServerFolders();
      if (gen != _generation) return;
      state = state.copyWith(serverFolders: folders);
    } on Object {
      // Folders may not be enabled for every account.
    }
  }

  Future<void> _loadServerCommands(String serverId, int gen) async {
    final repo = _repo;
    if (repo == null || gen != _generation) return;
    try {
      final commands = await repo.fetchServerCommands(serverId);
      if (gen != _generation) return;
      final next = Map<String, List<YapinCommand>>.from(state.commandsByServer)
        ..[serverId] = commands;
      state = state.copyWith(commandsByServer: next);
    } on Object {
      // Non-fatal: built-in commands remain available.
    }
  }

  Future<void> runBotCommand({
    required String channelId,
    required String botId,
    required String commandName,
    required String args,
  }) async {
    final repo = _repo;
    if (repo == null) return;
    try {
      await repo.runBotCommand(
        channelId: channelId,
        botId: botId,
        commandName: commandName,
        args: args,
      );
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Command failed: $err');
    }
  }

  Future<YapinMutuals> fetchMutuals(String otherUserId) async {
    final repo = _repo;
    if (repo == null) return const YapinMutuals();
    try {
      return await repo.fetchMutuals(otherUserId);
    } on Object {
      return const YapinMutuals();
    }
  }

  Future<void> toggleBlockUser(String userId) async {
    final repo = _repo;
    if (repo == null || userId == state.currentUserId) return;
    final previous = state.blockedUserIds;
    final next = Set<String>.from(previous);
    final block = !next.contains(userId);
    if (block) {
      next.add(userId);
    } else {
      next.remove(userId);
    }
    state = state.copyWith(blockedUserIds: next);
    try {
      await repo.setUserBlocked(userId, blocked: block);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        blockedUserIds: previous,
        noticeMessage: 'Could not update block: $err',
      );
    }
  }

  void markChannelRead(String channelId) {
    final repo = _repo;
    if (repo == null) return;
    final unread = Map<String, int>.from(state.unreadByChannel);
    final mentions = Map<String, int>.from(state.mentionsByChannel);
    final removedUnread = unread.remove(channelId);
    final removedMention = mentions.remove(channelId);
    if (removedUnread != null || removedMention != null) {
      state = state.copyWith(
        unreadByChannel: unread,
        mentionsByChannel: mentions,
      );
    }
    unawaited(repo.markRead(channelId).catchError((_) {}));
  }

  Future<void> markServerRead(String serverId) async {
    final repo = _repo;
    if (repo == null) return;
    final unread = Map<String, int>.from(state.unreadByChannel);
    final mentions = Map<String, int>.from(state.mentionsByChannel);
    final targets = <String>[];
    for (final c in state.channels) {
      if (c.serverId == serverId && unread.containsKey(c.id)) {
        unread.remove(c.id);
        mentions.remove(c.id);
        targets.add(c.id);
      }
    }
    state = state.copyWith(
      unreadByChannel: unread,
      mentionsByChannel: mentions,
    );
    for (final cid in targets) {
      unawaited(repo.markRead(cid).catchError((_) {}));
    }
  }

  Future<void> jumpToFirstUnreadInServer(String serverId) async {
    final first = state.channelsForServer(serverId).where((c) {
      return c.isTextLike && (state.unreadByChannel[c.id] ?? 0) > 0;
    }).firstOrNull;
    if (first != null) {
      await selectChannel(first.id);
    } else {
      await selectServer(serverId);
    }
  }

  Future<void> toggleChannelMuted(String channelId) async {
    final repo = _repo;
    if (repo == null) return;
    final previous = state.mutedChannelIds;
    final next = Set<String>.from(previous);
    final mute = !next.contains(channelId);
    if (mute) {
      next.add(channelId);
    } else {
      next.remove(channelId);
    }
    state = state.copyWith(mutedChannelIds: next);
    try {
      await repo.setChannelMuted(channelId, mute);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        mutedChannelIds: previous,
        noticeMessage: 'Could not update mute: $err',
      );
    }
  }

  Future<void> toggleServerMuted(String serverId) async {
    final repo = _repo;
    if (repo == null) return;
    final previous = state.mutedServerIds;
    final next = Set<String>.from(previous);
    final mute = !next.contains(serverId);
    if (mute) {
      next.add(serverId);
    } else {
      next.remove(serverId);
    }
    state = state.copyWith(mutedServerIds: next);
    try {
      await repo.setServerMuted(serverId, mute);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        mutedServerIds: previous,
        noticeMessage: 'Could not mute server: $err',
      );
    }
  }

  Future<void> _hydrateServerNotificationSettings(
    WorkspaceRepository repo,
    int gen,
  ) async {
    try {
      final settings = await repo.fetchServerNotificationSettings();
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        serverNotificationLevels: settings.levels,
        serverQuietEveryoneIds: settings.quietEveryone,
        serverQuietRoleIds: settings.quietRoles,
        serverMuteUntil: settings.mutedUntil,
        mutedServerIds: <String>{
          ...state.mutedServerIds,
          ...settings.mutedUntil.keys,
        },
      );
      for (final entry in settings.mutedUntil.entries) {
        _scheduleServerMuteExpiry(entry.key, entry.value);
      }
    } on Object catch (_) {
      // Older accounts or a partial backend may not expose these optional
      // settings yet; existing workspace behavior remains available.
    }
  }

  Future<void> setServerNotificationLevel(
    String serverId,
    String? level,
  ) async {
    final repo = _repo;
    if (repo == null) return;
    final previous = state.serverNotificationLevels;
    final next = Map<String, String>.from(previous);
    if (level == null) {
      next.remove(serverId);
    } else {
      next[serverId] = level;
    }
    state = state.copyWith(serverNotificationLevels: next);
    try {
      await repo.setServerNotificationLevel(serverId, level);
      if (!ref.mounted) return;
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        serverNotificationLevels: previous,
        noticeMessage: 'Could not update server notifications: $err',
      );
    }
  }

  Future<void> setServerNotificationSuppression(
    String serverId, {
    required bool everyone,
    required bool roles,
  }) async {
    final repo = _repo;
    if (repo == null) return;
    final previousEveryone = state.serverQuietEveryoneIds;
    final previousRoles = state.serverQuietRoleIds;
    final nextEveryone = Set<String>.from(previousEveryone);
    final nextRoles = Set<String>.from(previousRoles);
    everyone ? nextEveryone.add(serverId) : nextEveryone.remove(serverId);
    roles ? nextRoles.add(serverId) : nextRoles.remove(serverId);
    state = state.copyWith(
      serverQuietEveryoneIds: nextEveryone,
      serverQuietRoleIds: nextRoles,
    );
    try {
      await repo.setServerNotificationSuppression(
        serverId,
        everyone: everyone,
        roles: roles,
      );
      if (!ref.mounted) return;
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        serverQuietEveryoneIds: previousEveryone,
        serverQuietRoleIds: previousRoles,
        noticeMessage: 'Could not update mention notifications: $err',
      );
    }
  }

  Future<void> setServerMuteDuration(String serverId, int? minutes) async {
    final repo = _repo;
    if (repo == null) return;
    final previousIds = state.mutedServerIds;
    final previousUntil = state.serverMuteUntil;
    final muted = minutes != 0;
    final nextIds = Set<String>.from(previousIds);
    if (muted) {
      nextIds.add(serverId);
    } else {
      nextIds.remove(serverId);
    }
    final nextUntil = Map<String, DateTime>.from(previousUntil);
    if (minutes != null && minutes > 0) {
      nextUntil[serverId] = DateTime.now().add(Duration(minutes: minutes));
    } else {
      nextUntil.remove(serverId);
    }
    state = state.copyWith(mutedServerIds: nextIds, serverMuteUntil: nextUntil);
    try {
      final until = await repo.setServerMuteDuration(serverId, minutes);
      if (!ref.mounted) return;
      if (muted && until != null) {
        state = state.copyWith(
          serverMuteUntil: <String, DateTime>{
            ...state.serverMuteUntil,
            serverId: until,
          },
        );
      }
      _scheduleServerMuteExpiry(serverId, muted ? until : null);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        mutedServerIds: previousIds,
        serverMuteUntil: previousUntil,
        noticeMessage: 'Could not update server mute: $err',
      );
    }
  }

  void _scheduleServerMuteExpiry(String serverId, DateTime? until) {
    _serverMuteTimers.remove(serverId)?.cancel();
    if (until == null) return;
    final delay = until.difference(DateTime.now());
    if (delay.isNegative) return;
    _serverMuteTimers[serverId] = Timer(delay, () {
      if (!ref.mounted || state.serverMuteUntil[serverId] != until) return;
      _serverMuteTimers.remove(serverId);
      final nextIds = Set<String>.from(state.mutedServerIds)..remove(serverId);
      final nextUntil = Map<String, DateTime>.from(state.serverMuteUntil)
        ..remove(serverId);
      state = state.copyWith(
        mutedServerIds: nextIds,
        serverMuteUntil: nextUntil,
      );
    });
  }

  Future<void> leaveServer(String serverId) async {
    final repo = _repo;
    if (repo == null) return;
    try {
      await repo.leaveServer(serverId);
      if (!ref.mounted) return;
      final remaining = state.servers.where((s) => s.id != serverId).toList();
      final nextSid = state.activeServerId == serverId
          ? remaining.firstOrNull?.id
          : state.activeServerId;
      _recentServerMemberLists.remove(serverId);
      state = state.copyWith(
        servers: remaining,
        channels: state.channels.where((c) => c.serverId != serverId).toList(),
        activeServerId: nextSid,
      );
      if (nextSid != null) {
        await selectServer(nextSid);
      } else {
        await selectServer(null);
      }
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Could not leave server: $err');
    }
  }

  bool _canManageOnboarding(String serverId) =>
      state.hasPermission(serverId, 'manage_server') &&
      state.hasPermission(serverId, 'manage_roles');

  Future<YapinOnboardingConfig> fetchServerOnboarding(String serverId) async {
    if (!_canManageOnboarding(serverId)) {
      throw StateError('Missing permission to manage onboarding');
    }
    final repo = _repo;
    if (repo == null) throw StateError('Not connected');
    return repo.fetchServerOnboarding(serverId);
  }

  Future<void> saveServerOnboarding(
    String serverId,
    YapinOnboardingConfig config,
  ) async {
    if (!_canManageOnboarding(serverId)) {
      throw StateError('Missing permission to manage onboarding');
    }
    if (config.questions.length > 5) {
      throw const FormatException('Up to five questions are allowed.');
    }
    final channelId = config.defaultChannelId;
    if (channelId != null &&
        !state.channels.any(
          (channel) =>
              channel.id == channelId &&
              channel.serverId == serverId &&
              channel.kind == 'text' &&
              !channel.isTicket,
        )) {
      throw const FormatException('Choose an available text channel.');
    }
    final roles = state.rolesByServer[serverId] ?? const <YapinRole>[];
    for (final question in config.questions) {
      if (question.title.trim().isEmpty ||
          question.title.trim().length > 100 ||
          question.answers.isEmpty ||
          question.answers.length > 10) {
        throw const FormatException(
          'Each question needs a title and one to ten answers.',
        );
      }
      for (final answer in question.answers) {
        if (answer.label.trim().isEmpty ||
            answer.label.trim().length > 60 ||
            answer.roleIds.length > 5 ||
            answer.roleIds.toSet().length != answer.roleIds.length) {
          throw const FormatException(
            'Check answer labels and the five-role limit.',
          );
        }
        for (final roleId in answer.roleIds) {
          final role = roles.where((role) => role.id == roleId).firstOrNull;
          if (role == null || !state.canAssignOnboardingRole(serverId, role)) {
            throw const FormatException(
              'An answer contains a role that cannot be assigned through onboarding.',
            );
          }
        }
      }
    }
    final repo = _repo;
    if (repo == null) throw StateError('Not connected');
    await repo.saveServerOnboarding(serverId, config);
  }

  Future<List<YapinServerEvent>> fetchServerEvents(String serverId) async {
    final repo = _repo;
    if (repo == null) throw StateError('Not connected');
    return repo.fetchServerEvents(serverId);
  }

  bool _canManageEvents(String serverId) =>
      state.hasPermission(serverId, 'manage_events') ||
      state.hasPermission(serverId, 'manage_server');

  Future<YapinServerEvent> saveServerEvent(
    String serverId,
    String? eventId,
    Map<String, dynamic> data,
  ) async {
    if (!_canManageEvents(serverId)) {
      throw StateError('Missing permission to manage events');
    }
    final repo = _repo;
    if (repo == null) throw StateError('Not connected');
    return repo.saveServerEvent(serverId, eventId, data);
  }

  Future<void> setEventInterest(String eventId, bool interested) async {
    final repo = _repo;
    if (repo == null) throw StateError('Not connected');
    await repo.setEventInterest(eventId, interested);
  }

  Future<void> performEventAction(
    String serverId,
    String eventId,
    String action,
  ) async {
    if (!_canManageEvents(serverId)) {
      throw StateError('Missing permission to manage events');
    }
    final repo = _repo;
    if (repo == null) throw StateError('Not connected');
    await repo.performEventAction(eventId, action);
  }

  void _patchServer(String serverId, YapinServer Function(YapinServer) patch) {
    state = state.copyWith(
      servers: <YapinServer>[
        for (final s in state.servers) s.id == serverId ? patch(s) : s,
      ],
    );
  }

  YapinServer? _serverById(String serverId) =>
      state.servers.where((s) => s.id == serverId).firstOrNull;

  /// Runs a server-management mutation, mapping failures to a user-facing
  /// message. Returns `null` on success.
  Future<String?> _runServerMutation(
    String serverId,
    Future<void> Function(WorkspaceRepository repo, YapinServer server) body,
  ) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    final server = _serverById(serverId);
    if (server == null) return 'This server is no longer available.';
    if (!state.hasPermission(serverId, 'manage_server')) {
      return 'You need the Manage Server permission.';
    }
    try {
      await body(repo, server);
      return null;
    } on StateError catch (err) {
      return err.message;
    } on YapinApiException catch (err) {
      return err.message;
    } on Object catch (err) {
      return err.toString();
    }
  }

  /// Saves name, verification level and join-application mode. Each value is
  /// only sent when it actually changed.
  Future<String?> updateServerProfile(
    String serverId, {
    required String name,
    required int verificationLevel,
    required bool joinApply,
  }) {
    return _runServerMutation(serverId, (repo, server) async {
      final trimmed = name.trim();
      if (trimmed.isEmpty) throw StateError('Server name cannot be empty.');
      if (trimmed != server.name) {
        await repo.updateServerIdentity(
          serverId,
          name: trimmed,
          iconPath: server.iconPath,
        );
        if (!ref.mounted) return;
        _patchServer(serverId, (s) => s.copyWith(name: trimmed));
      }
      if (verificationLevel != server.verificationLevel) {
        await repo.setServerVerificationLevel(serverId, verificationLevel);
        if (!ref.mounted) return;
        _patchServer(
          serverId,
          (s) => s.copyWith(verificationLevel: verificationLevel),
        );
      }
      if (joinApply != server.joinApply) {
        await repo.setServerJoinApply(
          serverId,
          enabled: joinApply,
          questions: server.joinQuestions,
        );
        if (!ref.mounted) return;
        _patchServer(serverId, (s) => s.copyWith(joinApply: joinApply));
      }
    });
  }

  /// Uploads [file] as the server icon, or clears it when [file] is null.
  Future<String?> setServerIcon(String serverId, PickedLocalFile? file) {
    return _runServerMutation(serverId, (repo, server) async {
      String? path;
      if (file != null) {
        path = await repo.uploadMediaAsset(
          bucket: 'icons',
          localPath: file.path,
          name: file.name,
          mime: file.mime,
        );
        if (!ref.mounted) return;
      }
      await repo.updateServerIdentity(
        serverId,
        name: server.name,
        iconPath: path,
      );
      if (!ref.mounted) return;
      _patchServer(serverId, (s) => s.copyWith(iconPath: path));
    });
  }

  /// Uploads [file] as the banner (keeping the current crop framing), or
  /// clears the banner when [file] is null.
  Future<String?> setServerBanner(String serverId, PickedLocalFile? file) {
    return _runServerMutation(serverId, (repo, server) async {
      String? path;
      if (file != null) {
        path = await repo.uploadMediaAsset(
          bucket: 'banners',
          localPath: file.path,
          name: file.name,
          mime: file.mime,
        );
        if (!ref.mounted) return;
      }
      await repo.setServerBanner(
        serverId,
        bannerPath: path,
        x: server.bannerX,
        y: server.bannerY,
        zoom: server.bannerZoom,
      );
      if (!ref.mounted) return;
      _patchServer(serverId, (s) => s.copyWith(bannerPath: path));
    });
  }

  Future<YapinServerMemberProfile?> fetchMyServerProfile(
    String serverId,
  ) async {
    final repo = _repo;
    if (repo == null) throw const YapinApiException('Not connected.');
    final profile = await repo.fetchMyServerProfile(serverId);
    if (!ref.mounted) return null;
    return profile;
  }

  Future<String> uploadMyServerProfileImage(
    PickedLocalFile file, {
    required bool avatar,
  }) async {
    final repo = _repo;
    if (repo == null) throw const YapinApiException('Not connected.');
    final path = await repo.uploadMediaAsset(
      bucket: avatar ? 'avatars' : 'banners',
      localPath: file.path,
      name: file.name,
      mime: file.mime,
    );
    if (!ref.mounted) throw const YapinApiException('Upload was interrupted.');
    return path;
  }

  Future<String?> saveMyServerProfile(
    String serverId,
    YapinServerMemberProfile profile,
  ) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    if (_serverById(serverId) == null) {
      return 'This server is no longer available.';
    }
    try {
      await repo.updateMyServerProfile(serverId, profile);
      if (!ref.mounted) return null;
      return null;
    } on StateError catch (err) {
      return err.message;
    } on YapinApiException catch (err) {
      return err.message;
    } on Object catch (err) {
      return err.toString();
    }
  }

  Future<String?> saveServerDiscovery(
    String serverId, {
    required bool discoverable,
    required String description,
    required List<String> tags,
  }) {
    return _runServerMutation(serverId, (repo, server) async {
      final cleanTags = <String>[
        for (final t in tags)
          if (t.trim().isNotEmpty) t.trim(),
      ].take(YapinServer.maxDiscoveryTags).toList();
      final cleanDescription = description.trim();
      if (cleanDescription.length > YapinServer.maxDescriptionLength) {
        throw StateError(
          'Description must be ${YapinServer.maxDescriptionLength} '
          'characters or fewer.',
        );
      }
      await repo.setServerDiscovery(
        serverId,
        discoverable: discoverable,
        description: cleanDescription,
        tags: cleanTags,
      );
      if (!ref.mounted) return;
      _patchServer(
        serverId,
        (s) => s.copyWith(
          discoverable: discoverable,
          description: cleanDescription,
          tags: cleanTags,
        ),
      );
    });
  }

  Future<String?> saveServerLinks(String serverId, List<ServerLink> links) {
    return _runServerMutation(serverId, (repo, server) async {
      if (links.length > YapinServer.maxLinks) {
        throw StateError('You can add up to ${YapinServer.maxLinks} links.');
      }
      final clean = <ServerLink>[];
      for (final link in links) {
        if (link.url.trim().isEmpty) continue;
        final url = ServerLink.normalizeUrl(link.url);
        if (url == null) {
          throw StateError('"${link.url.trim()}" is not a valid web address.');
        }
        clean.add(ServerLink(label: link.label.trim(), url: url));
      }
      await repo.setServerLinks(serverId, clean);
      if (!ref.mounted) return;
      _patchServer(serverId, (s) => s.copyWith(links: clean));
    });
  }

  Future<String?> kickMember(String serverId, String userId) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.kickMember(serverId, userId);
      if (!ref.mounted) return null;
      final nextMembers = Map<String, List<String>>.from(state.membersByServer);
      nextMembers[serverId] = (nextMembers[serverId] ?? const <String>[])
          .where((id) => id != userId)
          .toList();
      state = state.copyWith(
        membersByServer: nextMembers,
        noticeMessage: 'Member kicked.',
      );
      return null;
    } on Object catch (err) {
      if (!ref.mounted) return err.toString();
      state = state.copyWith(noticeMessage: 'Kick failed: $err');
      return err.toString();
    }
  }

  Future<String?> banMember(
    String serverId,
    String userId, {
    String? reason,
  }) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.banMember(serverId, userId, reason: reason);
      if (!ref.mounted) return null;
      final nextMembers = Map<String, List<String>>.from(state.membersByServer);
      nextMembers[serverId] = (nextMembers[serverId] ?? const <String>[])
          .where((id) => id != userId)
          .toList();
      state = state.copyWith(
        membersByServer: nextMembers,
        noticeMessage: 'Member banned.',
      );
      return null;
    } on Object catch (err) {
      if (!ref.mounted) return err.toString();
      state = state.copyWith(noticeMessage: 'Ban failed: $err');
      return err.toString();
    }
  }

  Future<String?> unbanMember(String serverId, String userId) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.unbanMember(serverId, userId);
      if (!ref.mounted) return null;
      state = state.copyWith(noticeMessage: 'Member unbanned.');
      return null;
    } on Object catch (err) {
      if (!ref.mounted) return err.toString();
      state = state.copyWith(noticeMessage: 'Unban failed: $err');
      return err.toString();
    }
  }

  Future<String?> timeoutMember(
    String serverId,
    String userId, {
    required int minutes,
    String? reason,
  }) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.timeoutMember(
        serverId,
        userId,
        minutes: minutes,
        reason: reason,
      );
      if (!ref.mounted) return null;
      state = state.copyWith(
        noticeMessage: minutes <= 0
            ? 'Timeout cleared.'
            : 'Member timed out for ${minutes}m.',
      );
      return null;
    } on Object catch (err) {
      if (!ref.mounted) return err.toString();
      state = state.copyWith(noticeMessage: 'Timeout failed: $err');
      return err.toString();
    }
  }

  Future<String?> toggleMemberRole(
    String serverId,
    String userId,
    String roleId,
  ) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    final byServer = Map<String, Map<String, List<String>>>.from(
      state.memberRolesByServer,
    );
    final byUser = Map<String, List<String>>.from(
      byServer[serverId] ?? const {},
    );
    final current = List<String>.from(byUser[userId] ?? const <String>[]);
    final removing = current.contains(roleId);
    try {
      if (removing) {
        await repo.removeMemberRole(serverId, userId, roleId);
        current.remove(roleId);
      } else {
        await repo.assignMemberRole(serverId, userId, roleId);
        current.add(roleId);
      }
      if (!ref.mounted) return null;
      byUser[userId] = current;
      byServer[serverId] = byUser;
      state = state.copyWith(memberRolesByServer: byServer);
      return null;
    } on Object catch (err) {
      if (!ref.mounted) return err.toString();
      state = state.copyWith(noticeMessage: 'Role update failed: $err');
      return err.toString();
    }
  }

  Future<String?> setMemberNickname(
    String serverId,
    String userId,
    String nickname,
  ) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.setMemberNickname(serverId, userId, nickname);
      if (!ref.mounted) return null;
      final byServer = Map<String, Map<String, String>>.from(
        state.memberNicknames,
      );
      final byUser = Map<String, String>.from(byServer[serverId] ?? const {});
      if (nickname.trim().isEmpty) {
        byUser.remove(userId);
      } else {
        byUser[userId] = nickname.trim();
      }
      byServer[serverId] = byUser;
      state = state.copyWith(
        memberNicknames: byServer,
        noticeMessage: 'Nickname updated.',
      );
      return null;
    } on YapinApiException catch (err) {
      final message = err.statusCode == 403 || err.code == '42501'
          ? 'You do not have permission to change this nickname.'
          : err.message;
      if (!ref.mounted) return message;
      state = state.copyWith(noticeMessage: 'Nickname update failed: $message');
      return message;
    } on Object catch (err) {
      if (!ref.mounted) return err.toString();
      state = state.copyWith(noticeMessage: 'Nickname update failed: $err');
      return err.toString();
    }
  }

  Future<YapinRole?> createRole(
    String serverId, {
    required String name,
    String? color,
    int position = 1,
    Map<String, dynamic> perms = const <String, dynamic>{},
  }) async {
    final repo = _repo;
    if (repo == null) return null;
    try {
      final created = await repo.createRole(
        serverId,
        name: name,
        color: color,
        position: position,
        perms: perms,
      );
      if (!ref.mounted) return created;
      final byServer = Map<String, List<YapinRole>>.from(state.rolesByServer);
      final list =
          List<YapinRole>.from(byServer[serverId] ?? const <YapinRole>[])
            ..add(created)
            ..sort((a, b) => b.position.compareTo(a.position));
      byServer[serverId] = list;
      state = state.copyWith(rolesByServer: byServer);
      return created;
    } on Object catch (err) {
      if (!ref.mounted) return null;
      state = state.copyWith(noticeMessage: 'Could not create role: $err');
      return null;
    }
  }

  Future<String?> updateRole(YapinRole role) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.updateRole(role);
      if (!ref.mounted) return null;
      final byServer = Map<String, List<YapinRole>>.from(state.rolesByServer);
      final list =
          (byServer[role.serverId] ?? const <YapinRole>[])
              .map((r) => r.id == role.id ? role : r)
              .toList()
            ..sort((a, b) => b.position.compareTo(a.position));
      byServer[role.serverId] = list;
      state = state.copyWith(rolesByServer: byServer);
      return null;
    } on Object catch (err) {
      if (!ref.mounted) return err.toString();
      state = state.copyWith(noticeMessage: 'Could not update role: $err');
      return err.toString();
    }
  }

  Future<String?> deleteRole(String serverId, String roleId) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.deleteRole(roleId);
      if (!ref.mounted) return null;
      final byServer = Map<String, List<YapinRole>>.from(state.rolesByServer);
      byServer[serverId] = (byServer[serverId] ?? const <YapinRole>[])
          .where((r) => r.id != roleId)
          .toList();
      final mr = Map<String, Map<String, List<String>>>.from(
        state.memberRolesByServer,
      );
      if (mr[serverId] != null) {
        final inner = Map<String, List<String>>.from(mr[serverId]!);
        inner.updateAll(
          (_, roles) => roles.where((id) => id != roleId).toList(),
        );
        mr[serverId] = inner;
      }
      state = state.copyWith(rolesByServer: byServer, memberRolesByServer: mr);
      return null;
    } on Object catch (err) {
      if (!ref.mounted) return err.toString();
      state = state.copyWith(noticeMessage: 'Could not delete role: $err');
      return err.toString();
    }
  }

  Future<String?> reorderRoles(String serverId, List<String> roleIds) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.reorderRoles(serverId, roleIds);
      if (!ref.mounted) return null;
      final byServer = Map<String, List<YapinRole>>.from(state.rolesByServer);
      final map = <String, YapinRole>{
        for (final r in byServer[serverId] ?? const <YapinRole>[]) r.id: r,
      };
      final next = <YapinRole>[];
      for (var i = 0; i < roleIds.length; i++) {
        final r = map[roleIds[i]];
        if (r != null) {
          next.add(r.copyWith(position: roleIds.length - i));
        }
      }
      byServer[serverId] = next;
      state = state.copyWith(rolesByServer: byServer);
      return null;
    } on Object catch (err) {
      if (!ref.mounted) return err.toString();
      state = state.copyWith(noticeMessage: 'Could not reorder roles: $err');
      return err.toString();
    }
  }

  Future<String?> setEveryonePerms(
    String serverId,
    Map<String, dynamic> perms,
  ) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.setEveryonePerms(serverId, perms);
      if (!ref.mounted) return null;
      final updated = state.servers.map((s) {
        return s.id == serverId ? s.copyWith(everyonePerms: perms) : s;
      }).toList();
      state = state.copyWith(servers: updated);
      return null;
    } on Object catch (err) {
      return err.toString();
    }
  }

  Future<List<YapinServerBan>> fetchServerBans(String serverId) async {
    final repo = _repo;
    if (repo == null) return const <YapinServerBan>[];
    try {
      final list = await repo.fetchServerBans(serverId);
      if (!ref.mounted) return list;
      final missing = list
          .map((b) => b.userId)
          .where((id) => id.isNotEmpty && !state.profiles.containsKey(id))
          .toSet()
          .toList();
      if (missing.isNotEmpty) {
        final fetched = await repo.fetchProfiles(missing);
        if (!ref.mounted) return list;
        if (fetched.isNotEmpty) {
          final profiles = Map<String, YapinProfile>.from(state.profiles);
          for (final p in fetched) {
            final existing = profiles[p.id];
            profiles[p.id] = existing != null ? existing.mergeWith(p) : p;
          }
          state = state.copyWith(profiles: profiles);
          _pruneProfilesIfNeeded();
        }
      }
      return list;
    } on Object {
      return const <YapinServerBan>[];
    }
  }

  Future<List<YapinServerTimeout>> fetchServerTimeouts(String serverId) async {
    final repo = _repo;
    if (repo == null) return const <YapinServerTimeout>[];
    try {
      return await repo.fetchServerTimeouts(serverId);
    } on Object {
      return const <YapinServerTimeout>[];
    }
  }

  Future<List<YapinAuditEntry>> fetchAuditLog(String serverId) async {
    final repo = _repo;
    if (repo == null) return const <YapinAuditEntry>[];
    try {
      return await repo.fetchAuditLog(serverId);
    } on Object {
      return const <YapinAuditEntry>[];
    }
  }

  Future<Map<String, dynamic>> fetchServerAutoMod(String serverId) async {
    final repo = _repo;
    if (repo == null) return const <String, dynamic>{};
    return repo.fetchServerAutoMod(serverId);
  }

  Future<Map<String, dynamic>> saveServerAutoMod(
    String serverId,
    Map<String, dynamic> config,
  ) async {
    final repo = _repo;
    if (repo == null) return config;
    return repo.saveServerAutoMod(serverId, config);
  }

  Future<dynamic> testServerAutoMod(String serverId, String text) async {
    final repo = _repo;
    if (repo == null) return null;
    return repo.testServerAutoMod(serverId, text);
  }

  Future<List<Map<String, dynamic>>> fetchServerTrash(String serverId) async {
    final repo = _repo;
    if (repo == null) return const <Map<String, dynamic>>[];
    return repo.fetchServerTrash(serverId);
  }

  Future<void> restoreServerTrashItem(String id) async {
    final repo = _repo;
    if (repo == null) return;
    await repo.restoreServerTrashItem(id);
  }

  Future<String> createServerChannel(
    String serverId, {
    required String name,
    required String kind,
    String? categoryId,
  }) async {
    final repo = _repo;
    if (repo == null) return '';
    return repo.createServerChannel(
      serverId,
      name: name,
      kind: kind,
      categoryId: categoryId,
    );
  }

  Future<List<YapinForumPost>> fetchForumPosts(
    String forumId, {
    required YapinForumSort sort,
    required String query,
    required List<String> tagIds,
    YapinForumPost? before,
  }) async {
    final repo = _repo;
    if (repo == null) throw StateError('Not connected.');
    final posts = await repo.fetchForumPosts(
      forumId,
      sort: sort,
      query: query,
      tagIds: tagIds,
      before: before,
    );
    if (!ref.mounted) return posts;
    final authors = posts
        .map((post) => post.authorId ?? post.firstMessage?.authorId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
    if (authors.isNotEmpty) {
      unawaited(
        _fetchProfilesDeduplicated(
          repo,
          authors.toList(),
        ).then<void>((_) {}, onError: (Object _) {}),
      );
    }
    return posts;
  }

  Future<void> openForumPost(YapinChannel forum, YapinForumPost post) async {
    if (!state.canViewChannel(forum)) return;
    await _openThread(
      forum,
      post.id,
      post.title,
      locked: post.locked,
      closedAt: post.closedAt,
      starterMessageId: post.starterMessageId,
      creatorId: post.authorId,
      createdAt: post.createdAt,
      replyCount: post.replyCount,
    );
  }

  Future<void> _hydrateChannelThreads(YapinChannel parent) async {
    final repo = _repo;
    if (repo == null) return;
    try {
      final rows = await repo.fetchChannelThreads(parent.id);
      if (!ref.mounted ||
          _repo != repo ||
          rows.isEmpty ||
          !state.channels.any((channel) => channel.id == parent.id)) {
        return;
      }
      final existing = {
        for (final channel in state.channels) channel.id: channel,
      };
      for (final row in rows) {
        final previous = existing[row.id];
        existing[row.id] = YapinChannel(
          id: row.id,
          kind: 'thread',
          parentId: parent.id,
          serverId: parent.serverId,
          categoryId: parent.categoryId,
          name: row.title,
          locked: row.locked,
          closedAt: row.closedAt,
          lastMessageAt: row.lastMessageAt,
          starterMessageId: row.starterMessageId ?? previous?.starterMessageId,
          threadCreatorId: row.authorId ?? previous?.threadCreatorId,
          threadCreatedAt: row.createdAt,
          threadReplyCount: row.replyCount,
        );
      }
      state = state.copyWith(channels: existing.values.toList());
      final candidates = rows
          .map((row) => existing[row.id]!)
          .where(
            (thread) =>
                state.canViewChannel(thread) && !state.shouldShowThread(thread),
          )
          .map((thread) => thread.id)
          .toList();
      if (candidates.isEmpty) return;
      final participated = await repo.fetchParticipatedThreadIds(candidates);
      if (!ref.mounted || _repo != repo || participated.isEmpty) return;
      state = state.copyWith(
        participatedThreadIds: {
          ...state.participatedThreadIds,
          ...participated,
        },
      );
    } on YapinApiException {
      // Text chat remains usable when the server does not expose thread lists.
    }
  }

  Future<void> _openThread(
    YapinChannel parent,
    String id,
    String title, {
    bool locked = false,
    DateTime? closedAt,
    String? starterMessageId,
    String? creatorId,
    DateTime? createdAt,
    int? replyCount,
  }) async {
    final thread = YapinChannel(
      id: id,
      kind: 'thread',
      name: title,
      serverId: parent.serverId,
      categoryId: parent.categoryId,
      parentId: parent.id,
      locked: locked,
      closedAt: closedAt,
      starterMessageId: starterMessageId,
      threadCreatorId: creatorId,
      threadCreatedAt: createdAt,
      threadReplyCount: replyCount,
    );
    state = state.copyWith(
      channels: [...state.channels.where((item) => item.id != id), thread],
    );
    await selectChannel(id);
  }

  Future<String?> createThread({
    required String channelId,
    required String title,
    required String content,
    List<String> tagIds = const [],
    String? starterMessageId,
  }) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    final parent = state.channels
        .where((item) => item.id == channelId)
        .firstOrNull;
    if (parent == null ||
        parent.serverId == null ||
        !state.canViewChannel(parent) ||
        !(parent.isForum
            ? state.canCreateForumPost(parent)
            : parent.kind == 'text' &&
                  state.canSendInChannel(parent) &&
                  state.hasChannelPermission(parent, 'create_threads'))) {
      return 'You do not have permission to start a discussion here.';
    }
    if (title.trim().isEmpty || (parent.isForum && content.trim().isEmpty)) {
      return 'Enter a title and an opening message.';
    }
    if (starterMessageId != null &&
        (parent.isForum ||
            !(state.messagesByChannel[channelId] ?? const <YapinMessage>[]).any(
              (message) =>
                  message.id == starterMessageId &&
                  message.sendStatus == MessageSendStatus.sent,
            ))) {
      return 'That message is no longer available.';
    }
    if (parent.isForum && parent.requireForumTag && tagIds.isEmpty) {
      return 'Pick at least one tag.';
    }

    try {
      final threadId = await repo.createThread(
        parentChannelId: channelId,
        title: title.trim(),
        content: content.trim(),
        tagIds: tagIds,
        starterMessageId: starterMessageId,
      );
      if (!ref.mounted || _repo != repo) return null;
      if (threadId.isEmpty) return 'Yapin did not return a thread ID.';
      await _openThread(
        parent,
        threadId,
        title.trim(),
        starterMessageId: starterMessageId,
        creatorId: state.currentUserId,
        createdAt: DateTime.now().toUtc(),
        replyCount: 0,
      );
      return null;
    } on Object catch (error) {
      return error.toString();
    }
  }

  Future<String> createServerCategory(String serverId, String name) async {
    final repo = _repo;
    if (repo == null) return '';
    return repo.createServerCategory(serverId, name);
  }

  Future<void> renameServerCategory(String categoryId, String name) async {
    final repo = _repo;
    if (repo == null) return;
    await repo.renameServerCategory(categoryId, name);
  }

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
    final repo = _repo;
    if (repo == null) return;
    await repo.updateServerChannel(
      channelId,
      name: name,
      topic: topic,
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
    );
  }

  Future<void> saveChannelPermissionOverrides({
    required String serverId,
    required String channelId,
    required List<YapinChannelOverride> overrides,
  }) async {
    final repo = _repo;
    if (repo == null) return;
    final normalized = overrides
        .where(
          (override) =>
              override.channelId == channelId &&
              (override.allow.isNotEmpty || override.deny.isNotEmpty),
        )
        .toList();
    await repo.saveChannelOverrides(
      serverId: serverId,
      channelId: channelId,
      overrides: normalized,
    );
    if (!ref.mounted) return;
    final next = Map<String, List<YapinChannelOverride>>.from(
      state.channelOverridesByServer,
    );
    final channelOverrides = List<YapinChannelOverride>.from(
      next[serverId] ?? const <YapinChannelOverride>[],
    )..removeWhere((override) => override.channelId == channelId);
    channelOverrides.addAll(normalized);
    next[serverId] = channelOverrides;
    state = state.copyWith(channelOverridesByServer: next);
  }

  Future<void> deleteServerChannel(String channelId) async {
    final repo = _repo;
    if (repo == null) return;
    await repo.deleteServerChannel(channelId);
  }

  Future<void> deleteServerCategory(String categoryId) async {
    final repo = _repo;
    if (repo == null) return;
    await repo.deleteServerCategory(categoryId);
  }

  Future<void> setServerChannelLayout(
    String serverId, {
    required List<String> channelIds,
    required List<String?> channelCategoryIds,
    required List<String> categoryIds,
  }) async {
    final repo = _repo;
    if (repo == null) return;
    await repo.setServerChannelLayout(
      serverId,
      channelIds: channelIds,
      channelCategoryIds: channelCategoryIds,
      categoryIds: categoryIds,
    );
  }

  Future<Map<String, dynamic>> fetchServerLobby(String serverId) async {
    final repo = _repo;
    if (repo == null) return const <String, dynamic>{};
    return repo.fetchServerLobby(serverId);
  }

  Future<Map<String, dynamic>> fetchServerLobbyContent(
    String serverId,
    Map<String, dynamic> config,
  ) async {
    final repo = _repo;
    if (repo == null) return const {};
    final raw = config['sections'];
    final sections = <String, Map>{
      if (raw is List)
        for (final section in raw.whereType<Map>())
          if (section['id'] case final String id) id: section,
    };
    final board = sections['leaderboard'];
    final kinds = board?['kinds'];
    final content = await repo.fetchServerLobbyContent(
      serverId,
      includeFeed: sections['feed']?['on'] == true,
      includeGiveaways: sections['giveaways']?['on'] == true,
      boardKinds: board?['on'] != true
          ? const []
          : kinds is List && kinds.isNotEmpty
          ? kinds.whereType<String>().toList()
          : const ['levels'],
    );
    if (!ref.mounted || _repo != repo) return content;
    final extras = content['extras'];
    final ids = <String>{
      for (final rows in [
        content['messages'],
        content['invites'],
        if (extras is Map) extras['leaderboard'],
      ])
        if (rows is List)
          for (final row in rows.whereType<Map>())
            if (row['user_id'] case final String id) id,
    };
    if (ids.isNotEmpty) {
      unawaited(
        _fetchProfilesDeduplicated(
          repo,
          ids.toList(),
        ).then<void>((_) {}, onError: (Object _) {}),
      );
    }
    return content;
  }

  Future<void> setServerLobbyEnabled(String serverId, bool enabled) async {
    final repo = _repo;
    if (repo == null) return;
    await repo.setServerLobbyEnabled(serverId, enabled);
    if (!ref.mounted) return;
    ref.invalidate(serverLobbyProvider(serverId));
  }

  Future<Map<String, dynamic>> saveServerLobby(
    String serverId,
    Map<String, dynamic> config,
  ) async {
    final repo = _repo;
    if (repo == null) return config;
    final saved = await repo.saveServerLobby(serverId, config);
    if (ref.mounted) ref.invalidate(serverLobbyProvider(serverId));
    return saved;
  }

  Future<void> refreshServerChannels(String serverId) async {
    final repo = _repo;
    if (repo == null) return;
    final payload = await repo.bootstrap(openServerId: serverId);
    if (!ref.mounted) return;
    final current = state;
    state = current.copyWith(
      servers: <YapinServer>[
        for (final server in current.servers)
          if (!payload.servers.any((fresh) => fresh.id == server.id)) server,
        ...payload.servers,
      ],
      categories: <ChannelCategory>[
        ...current.categories.where(
          (category) => category.serverId != serverId,
        ),
        ...payload.categories.where(
          (category) => category.serverId == serverId,
        ),
      ],
      channels: <YapinChannel>[
        ...current.channels.where((channel) => channel.serverId != serverId),
        ...payload.channels.where((channel) => channel.serverId == serverId),
      ],
    );
  }

  Future<List<YapinServerInvite>> fetchServerInvites(String serverId) async {
    final repo = _repo;
    if (repo == null) return const <YapinServerInvite>[];
    try {
      return await repo.fetchServerInvites(serverId);
    } on Object {
      return const <YapinServerInvite>[];
    }
  }

  Future<YapinServerInvite?> createServerInviteLink(String serverId) async {
    final repo = _repo;
    if (repo == null) return null;
    try {
      return await repo.createServerInviteLink(serverId);
    } on Object catch (err) {
      if (!ref.mounted) return null;
      state = state.copyWith(noticeMessage: 'Could not create invite: $err');
      return null;
    }
  }

  Future<YapinServerInvite?> createSkipApplyInvite(String serverId) async {
    final repo = _repo;
    if (repo == null) return null;
    try {
      return await repo.createSkipApplyInvite(serverId);
    } on Object catch (err) {
      if (!ref.mounted) return null;
      state = state.copyWith(noticeMessage: 'Could not create invite: $err');
      return null;
    }
  }

  Future<String?> setVanityInvite(String serverId, String code) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.setVanityInvite(serverId, code);
      return null;
    } on Object catch (err) {
      return err.toString();
    }
  }

  Future<String?> deleteServerInvite(String code) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.deleteServerInvite(code);
      return null;
    } on Object catch (err) {
      return err.toString();
    }
  }

  Future<void> addServerToFolder(
    String serverId, {
    String? folderId,
    String? newFolderName,
  }) async {
    final repo = _repo;
    if (repo == null) return;
    final previous = state.serverFolders;
    // Remove server from any existing folder first.
    final next = previous
        .map(
          (f) => f.copyWith(
            serverIds: f.serverIds.where((id) => id != serverId).toList(),
          ),
        )
        .where((f) => f.serverIds.isNotEmpty)
        .toList();

    if (folderId != null) {
      final idx = next.indexWhere((f) => f.id == folderId);
      if (idx != -1) {
        next[idx] = next[idx].copyWith(
          serverIds: <String>[...next[idx].serverIds, serverId],
        );
      }
    } else {
      final id = 'fld_${_uuid.v4().replaceAll('-', '').substring(0, 8)}';
      next.add(
        YapinServerFolder(
          id: id,
          name: newFolderName ?? 'Folder',
          color: '#4e5cf6',
          serverIds: <String>[serverId],
        ),
      );
    }
    state = state.copyWith(serverFolders: next);
    try {
      await repo.saveServerFolders(next);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        serverFolders: previous,
        noticeMessage: 'Could not save folders: $err',
      );
    }
  }

  Future<void> removeServerFromFolder(String serverId) async {
    final repo = _repo;
    if (repo == null) return;
    final previous = state.serverFolders;
    final next = previous
        .map(
          (f) => f.copyWith(
            serverIds: f.serverIds.where((id) => id != serverId).toList(),
          ),
        )
        .where((f) => f.serverIds.isNotEmpty)
        .toList();
    state = state.copyWith(serverFolders: next);
    try {
      await repo.saveServerFolders(next);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        serverFolders: previous,
        noticeMessage: 'Could not update folders: $err',
      );
    }
  }

  Future<String?> updateServerFolder(YapinServerFolder folder) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    final previous = state.serverFolders;
    final next = previous
        .map((current) => current.id == folder.id ? folder : current)
        .toList();
    if (next.length == previous.length &&
        !previous.any((current) => current.id == folder.id)) {
      return 'This group no longer exists.';
    }
    state = state.copyWith(serverFolders: next);
    try {
      await repo.saveServerFolders(next);
      return null;
    } on Object catch (err) {
      if (!ref.mounted) return null;
      state = state.copyWith(serverFolders: previous);
      return err.toString();
    }
  }

  Future<void> moveServer(
    String serverId, {
    String? targetServerId,
    String? targetFolderId,
    required bool insertAfter,
    required bool createGroup,
  }) async {
    final repo = _repo;
    final previousServers = state.servers;
    final previousFolders = state.serverFolders;
    if (repo == null ||
        !previousServers.any((server) => server.id == serverId)) {
      return;
    }
    if (targetServerId == serverId) return;
    if (targetFolderId != null &&
        !previousFolders.any((folder) => folder.id == targetFolderId)) {
      return;
    }
    final movedServer = previousServers.firstWhere(
      (server) => server.id == serverId,
    );

    final nextServers = List<YapinServer>.from(previousServers)
      ..removeWhere((server) => server.id == serverId);
    if (targetServerId != null) {
      final targetIndex = nextServers.indexWhere(
        (server) => server.id == targetServerId,
      );
      if (targetIndex == -1) return;
      nextServers.insert(targetIndex + (insertAfter ? 1 : 0), movedServer);
    } else if (targetFolderId != null) {
      final targetFolder = previousFolders.firstWhere(
        (folder) => folder.id == targetFolderId,
      );
      final visibleMembers = targetFolder.serverIds
          .where((id) => id != serverId && nextServers.any((s) => s.id == id))
          .toList();
      if (visibleMembers.isEmpty) {
        nextServers.add(movedServer);
      } else {
        final lastMemberIndex = nextServers.indexWhere(
          (server) => server.id == visibleMembers.last,
        );
        nextServers.insert(lastMemberIndex + 1, movedServer);
      }
    } else {
      nextServers.add(movedServer);
    }

    final nextFolders = previousFolders
        .map(
          (folder) => folder.copyWith(
            serverIds: folder.serverIds.where((id) => id != serverId).toList(),
          ),
        )
        .toList();
    final targetIsGrouped =
        targetServerId != null &&
        previousFolders.any(
          (folder) => folder.serverIds.contains(targetServerId),
        );
    if (createGroup &&
        targetServerId != null &&
        targetFolderId == null &&
        !targetIsGrouped) {
      final targetServer = previousServers.firstWhere(
        (server) => server.id == targetServerId,
      );
      nextFolders.add(
        YapinServerFolder(
          id: 'fld_${_uuid.v4().replaceAll('-', '').substring(0, 8)}',
          name: '${movedServer.name} + ${targetServer.name}',
          color: '#4e5cf6',
          serverIds: <String>[serverId, targetServerId],
        ),
      );
    } else if (targetFolderId != null) {
      final folderIndex = nextFolders.indexWhere(
        (folder) => folder.id == targetFolderId,
      );
      if (folderIndex == -1) return;
      final members = List<String>.from(nextFolders[folderIndex].serverIds);
      final targetMemberIndex = targetServerId == null
          ? -1
          : members.indexOf(targetServerId);
      if (targetMemberIndex == -1) {
        members.add(serverId);
      } else {
        members.insert(targetMemberIndex + (insertAfter ? 1 : 0), serverId);
      }
      nextFolders[folderIndex] = nextFolders[folderIndex].copyWith(
        serverIds: members,
      );
    }
    nextFolders.removeWhere((folder) => folder.serverIds.isEmpty);

    final orderUnchanged =
        nextServers.map((server) => server.id).join('\u0000') ==
        previousServers.map((server) => server.id).join('\u0000');
    final foldersUnchanged =
        nextFolders.length == previousFolders.length &&
        List<bool>.generate(
          nextFolders.length,
          (index) =>
              nextFolders[index].id == previousFolders[index].id &&
              nextFolders[index].serverIds.join('\u0000') ==
                  previousFolders[index].serverIds.join('\u0000'),
        ).every((same) => same);
    if (orderUnchanged && foldersUnchanged) return;

    state = state.copyWith(servers: nextServers, serverFolders: nextFolders);
    try {
      await Future.wait<void>(<Future<void>>[
        repo.saveServerOrder(nextServers.map((server) => server.id).toList()),
        repo.saveServerFolders(nextFolders),
      ]);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        servers: previousServers,
        serverFolders: previousFolders,
        noticeMessage: 'Could not move server: $err',
      );
    }
  }

  Future<void> moveServerFolder(
    String folderId, {
    String? targetServerId,
    String? targetFolderId,
    required bool insertAfter,
  }) async {
    final repo = _repo;
    final previousServers = state.servers;
    final folders = state.serverFolders;
    final folder = folders.where((item) => item.id == folderId).firstOrNull;
    if (repo == null || folder == null || targetFolderId == folderId) return;

    final memberIds = folder.serverIds.toSet();
    final movingServers = previousServers
        .where((server) => memberIds.contains(server.id))
        .toList();
    if (movingServers.isEmpty) return;
    if (targetFolderId != null) {
      final targetFolder = folders
          .where((item) => item.id == targetFolderId)
          .firstOrNull;
      if (targetFolder == null) return;
      final targetMembers = previousServers
          .where((server) => targetFolder.serverIds.contains(server.id))
          .toList();
      if (targetMembers.isEmpty) return;
      targetServerId = insertAfter
          ? targetMembers.last.id
          : targetMembers.first.id;
    }

    final nextServers = previousServers
        .where((server) => !memberIds.contains(server.id))
        .toList();
    final targetIndex = targetServerId == null
        ? nextServers.length
        : nextServers.indexWhere((server) => server.id == targetServerId);
    if (targetServerId != null && targetIndex == -1) return;
    final insertIndex = targetServerId == null
        ? nextServers.length
        : targetIndex + (insertAfter ? 1 : 0);
    nextServers.insertAll(insertIndex, movingServers);
    if (nextServers.map((server) => server.id).join('\u0000') ==
        previousServers.map((server) => server.id).join('\u0000')) {
      return;
    }

    state = state.copyWith(servers: nextServers);
    try {
      await repo.saveServerOrder(
        nextServers.map((server) => server.id).toList(),
      );
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        servers: previousServers,
        noticeMessage: 'Could not move server group: $err',
      );
    }
  }

  Future<void> resetServerOrder() async {
    final repo = _repo;
    if (repo == null) return;
    try {
      await repo.saveServerOrder(const <String>[]);
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Server order reset.');
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Could not reset order: $err');
    }
  }

  Future<void> openDmWithUser(String otherUserId) async {
    final repo = _repo;
    if (repo == null || otherUserId == state.currentUserId) return;
    try {
      final cid = await repo.openOrCreateDm(otherUserId);
      if (!ref.mounted) return;
      final exists = state.dmChannels.any((c) => c.id == cid);
      final updatedDms = exists
          ? state.dmChannels
          : <YapinChannel>[
              ...state.dmChannels,
              YapinChannel(
                id: cid,
                kind: 'dm',
                memberIds: <String>[state.currentUserId, otherUserId],
                lastMessageAt: DateTime.now().toUtc(),
              ),
            ];
      state = state.copyWith(
        navSection: WorkspaceNavSection.dms,
        activeServerId: null,
        activeChannelId: cid,
        showingFriendsView: false,
        dmChannels: updatedDms,
        messageSearchQuery: '',
        clearNotice: true,
      );
      _syncTopics();
      await _openAndMarkRead(cid);
    } on Object catch (err) {
      if (!ref.mounted) return;
      final text = err.toString().toLowerCase();
      state = state.copyWith(
        noticeMessage: text.contains('captcha')
            ? 'Human verification is required on yapin.gg before starting a new DM with this user.'
            : 'Could not open DM: $err',
      );
    }
  }

  Future<void> refreshFriends() async {
    final repo = _repo;
    if (repo == null) return;
    final gen = _generation;
    try {
      final fetched = await repo.fetchFriendships();
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(friends: fetched);
      final missing = fetched.keys
          .where((id) => !state.profiles.containsKey(id))
          .toList();
      if (missing.isNotEmpty) {
        unawaited(_fetchProfilesDeduplicated(repo, missing));
      }
    } on Object {
      // Non-fatal background refresh.
    }
  }

  Future<String?> sendFriendRequest(String username, {String? note}) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    final trimmed = username.trim().replaceFirst(RegExp(r'^@'), '');
    if (trimmed.isEmpty) return 'Enter a username.';
    try {
      await repo.sendFriendRequest(targetUsername: trimmed, note: note);
      if (!ref.mounted) return null;
      await refreshFriends();
      return null;
    } on Object catch (err) {
      return err.toString();
    }
  }

  Future<void> respondFriendRequest(
    String userId, {
    required bool accept,
  }) async {
    final repo = _repo;
    if (repo == null) return;
    final previous = Map<String, String>.from(state.friends);
    final next = Map<String, String>.from(state.friends);
    if (accept) {
      next[userId] = 'accepted';
    } else {
      next.remove(userId);
    }
    state = state.copyWith(friends: next);
    try {
      await repo.respondFriendRequest(otherUserId: userId, accept: accept);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        friends: previous,
        noticeMessage: 'Could not update friend request: $err',
      );
    }
  }

  Future<void> removeFriend(String userId) async {
    final repo = _repo;
    if (repo == null) return;
    final previous = Map<String, String>.from(state.friends);
    final next = Map<String, String>.from(state.friends)..remove(userId);
    state = state.copyWith(friends: next);
    try {
      await repo.removeFriend(userId);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        friends: previous,
        noticeMessage: 'Could not remove friend: $err',
      );
    }
  }

  Future<void> openSavedNotes() async {
    final repo = _repo;
    if (repo == null) return;
    try {
      final cid = await repo.openSelfChat();
      if (!ref.mounted) return;
      final exists = state.dmChannels.any((c) => c.id == cid);
      final updatedDms = exists
          ? state.dmChannels
          : <YapinChannel>[
              YapinChannel(
                id: cid,
                kind: 'dm',
                name: 'Saved Notes',
                memberIds: <String>[state.currentUserId],
                lastMessageAt: DateTime.now().toUtc(),
              ),
              ...state.dmChannels,
            ];
      state = state.copyWith(
        navSection: WorkspaceNavSection.dms,
        activeServerId: null,
        activeChannelId: cid,
        showingFriendsView: false,
        dmChannels: updatedDms,
        messageSearchQuery: '',
        clearNotice: true,
      );
      _syncTopics();
      await _openAndMarkRead(cid);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Could not open Saved Notes: $err');
    }
  }

  Future<String?> createGroupDm({
    required List<String> memberIds,
    String? name,
    PickedLocalFile? iconFile,
  }) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    final unique = memberIds
        .where((id) => id.isNotEmpty && id != state.currentUserId)
        .toSet()
        .toList();
    if (unique.isEmpty) return 'Select at least one friend.';
    final maxMembers = state.maxGroupMembers;
    if (unique.length > maxMembers) {
      return 'You can add up to $maxMembers friends to a group.';
    }
    try {
      String? iconPath;
      if (iconFile != null) {
        iconPath = await repo.uploadMediaAsset(
          bucket: 'icons',
          localPath: iconFile.path,
          name: iconFile.name,
          mime: iconFile.mime,
        );
        if (!ref.mounted) return null;
      }
      final created = await repo.createGroupDm(
        memberIds: unique,
        name: name,
        iconPath: iconPath,
      );
      if (!ref.mounted) return null;
      final updatedDms = <YapinChannel>[
        created,
        ...state.dmChannels.where((c) => c.id != created.id),
      ];
      state = state.copyWith(
        navSection: WorkspaceNavSection.dms,
        activeServerId: null,
        activeChannelId: created.id,
        showingFriendsView: false,
        dmChannels: updatedDms,
        messageSearchQuery: '',
        clearNotice: true,
      );
      _syncTopics();
      await _openAndMarkRead(created.id);
      return null;
    } on Object catch (err) {
      return err.toString();
    }
  }

  Future<String?> updateGroupDm({
    required String channelId,
    String? name,
    PickedLocalFile? iconFile,
  }) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      String? iconPath;
      if (iconFile != null) {
        iconPath = await repo.uploadMediaAsset(
          bucket: 'icons',
          localPath: iconFile.path,
          name: iconFile.name,
          mime: iconFile.mime,
        );
        if (!ref.mounted) return null;
      }
      final existing = state.dmChannels
          .where((c) => c.id == channelId)
          .firstOrNull;
      final resolvedIcon = iconPath ?? existing?.iconPath;
      await repo.updateGroupDm(
        channelId: channelId,
        name: name,
        iconPath: resolvedIcon,
      );
      if (!ref.mounted) return null;
      final updatedDms = state.dmChannels
          .map(
            (c) => c.id == channelId
                ? c.copyWith(name: name, iconPath: resolvedIcon)
                : c,
          )
          .toList();
      state = state.copyWith(dmChannels: updatedDms);
      return null;
    } on Object catch (err) {
      return err.toString();
    }
  }

  Future<String?> addGroupMembers(
    String channelId,
    List<String> memberIds,
  ) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    final unique = memberIds.where((id) => id.isNotEmpty).toSet().toList();
    if (unique.isEmpty) return 'Select at least one friend.';
    try {
      await repo.addGroupMembers(channelId: channelId, memberIds: unique);
      if (!ref.mounted) return null;
      final updatedDms = state.dmChannels.map((c) {
        if (c.id != channelId) return c;
        final merged = <String>{...c.memberIds, ...unique}.toList();
        return c.copyWith(memberIds: merged);
      }).toList();
      state = state.copyWith(dmChannels: updatedDms);
      return null;
    } on Object catch (err) {
      return err.toString();
    }
  }

  Future<String?> removeGroupMember(String channelId, String userId) async {
    final repo = _repo;
    if (repo == null) return 'Not connected.';
    try {
      await repo.removeGroupMember(channelId: channelId, userId: userId);
      if (!ref.mounted) return null;
      final updatedDms = state.dmChannels.map((c) {
        if (c.id != channelId) return c;
        return c.copyWith(
          memberIds: c.memberIds.where((id) => id != userId).toList(),
        );
      }).toList();
      state = state.copyWith(dmChannels: updatedDms);
      return null;
    } on Object catch (err) {
      return err.toString();
    }
  }

  Future<void> leaveGroupDm(String channelId, {bool block = false}) async {
    final repo = _repo;
    if (repo == null) return;
    try {
      await repo.leaveGroupDm(channelId: channelId, block: block);
      if (!ref.mounted) return;
      final remaining = state.dmChannels
          .where((c) => c.id != channelId)
          .toList();
      final wasActive = state.activeChannelId == channelId;
      state = state.copyWith(
        dmChannels: remaining,
        activeChannelId: wasActive
            ? (remaining.isNotEmpty ? remaining.first.id : null)
            : state.activeChannelId,
        showingFriendsView: wasActive && remaining.isEmpty
            ? true
            : state.showingFriendsView,
      );
      _syncTopics();
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Could not leave group: $err');
    }
  }

  Future<void> sendDirectMessage(String otherUserId, String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || otherUserId == state.currentUserId) return;
    await openDmWithUser(otherUserId);
    final cid = state.activeChannelId;
    if (cid != null) {
      await sendMessage(trimmed, channelIdOverride: cid);
    }
  }

  Future<String?> updateMyProfile({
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
    PickedLocalFile? avatarFile,
    PickedLocalFile? bannerFile,
  }) async {
    final repo = _repo;
    if (repo == null) return 'Not connected to workspace.';
    try {
      if (avatarFile != null) {
        avatarPath = await repo.uploadMediaAsset(
          bucket: 'avatars',
          localPath: avatarFile.path,
          name: avatarFile.name,
          mime: avatarFile.mime,
        );
        if (!ref.mounted) return null;
      }
      if (bannerFile != null) {
        bannerPath = await repo.uploadMediaAsset(
          bucket: 'banners',
          localPath: bannerFile.path,
          name: bannerFile.name,
          mime: bannerFile.mime,
        );
        if (!ref.mounted) return null;
      }
      final updated = await repo.updateProfile(
        displayName: displayName,
        pronouns: pronouns,
        bio: bio,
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
      if (!ref.mounted) return null;
      final profiles = Map<String, YapinProfile>.from(state.profiles)
        ..[state.currentUserId] = updated;
      state = state.copyWith(profiles: profiles);
      return null;
    } on YapinApiException catch (err) {
      return err.message;
    } on Object catch (err) {
      return err.toString();
    }
  }

  void updateMyPresence(String status) {
    final next = Map<String, String>.from(state.presenceByUser)
      ..[state.currentUserId] = status;
    state = state.copyWith(presenceByUser: next);
    _repo?.sendPresence(status);
  }

  Future<void> selectChannel(
    String channelId, {
    bool keepFavorites = false,
  }) async {
    YapinChannel? channel;
    for (final c in state.channels) {
      if (c.id == channelId) {
        channel = c;
        break;
      }
    }
    channel ??= state.dmChannels.where((c) => c.id == channelId).firstOrNull;
    if (channel == null) return;

    final nextSection = keepFavorites
        ? WorkspaceNavSection.favorites
        : (channel.serverId != null
              ? WorkspaceNavSection.server
              : WorkspaceNavSection.dms);

    state = state.copyWith(
      navSection: nextSection,
      activeServerId: keepFavorites ? null : channel.serverId,
      activeChannelId: channel.id,
      showingServerLobby: false,
      showingFriendsView: false,
      messageSearchQuery: '',
      clearNotice: true,
    );
    final channelServerId = channel.serverId;
    if (channelServerId != null) {
      _rememberServerMemberList(channelServerId);
      if (!_hydratedMembersServers.contains(channelServerId)) {
        unawaited(_hydrateServerMembers(channelServerId, _generation));
      }
    }
    _syncTopics();
    if (channel.isVoice) return;
    await _openAndMarkRead(channel.id);
  }

  Future<void> _openAndMarkRead(String channelId) async {
    final unread = Map<String, int>.from(state.unreadByChannel);
    final mentions = Map<String, int>.from(state.mentionsByChannel);
    final prevCount = unread.remove(channelId);
    mentions.remove(channelId);
    if (prevCount != null && prevCount > 0) {
      final banners = <String, int>{channelId: prevCount};
      state = state.copyWith(
        unreadByChannel: unread,
        unreadBannerByChannel: banners,
        mentionsByChannel: mentions,
      );
      final repo = _repo;
      if (repo != null) {
        unawaited(repo.markRead(channelId).catchError((_) {}));
      }
    } else if (state.unreadBannerByChannel.keys.any((id) => id != channelId)) {
      final keep = state.unreadBannerByChannel[channelId];
      state = state.copyWith(
        unreadBannerByChannel: keep != null
            ? <String, int>{channelId: keep}
            : const <String, int>{},
      );
    }

    if (state.channels.any(
      (channel) => channel.id == channelId && channel.isForum,
    )) {
      return;
    }
    final channel = state.channels
        .where((item) => item.id == channelId)
        .firstOrNull;
    if (channel != null &&
        channel.kind == 'text' &&
        channel.serverId != null &&
        (state.isDemo ||
            state.isFeatureFlagEnabled('forums', serverId: channel.serverId))) {
      unawaited(_hydrateChannelThreads(channel));
    }
    if (!_loadedHistoryChannels.contains(channelId)) {
      await loadMessages(channelId);
    } else {
      _touchAndPruneChannelCache(channelId);
    }
  }

  void _primeServerMemberListRecency(String? activeServerId) {
    _recentServerMemberLists.clear();
    if (activeServerId != null && activeServerId.isNotEmpty) {
      _recentServerMemberLists.add(activeServerId);
    }
    for (final server in state.servers) {
      if (_recentServerMemberLists.length >=
          _budget.maxRetainedServerMemberLists) {
        break;
      }
      if (!_recentServerMemberLists.contains(server.id)) {
        _recentServerMemberLists.add(server.id);
      }
    }
    _enforceServerMemberListBudget();
  }

  void _rememberServerMemberList(String serverId) {
    if (serverId.isEmpty) return;
    _recentServerMemberLists.remove(serverId);
    _recentServerMemberLists.insert(0, serverId);
    if (_recentServerMemberLists.length >
        _budget.maxRetainedServerMemberLists) {
      _recentServerMemberLists.removeRange(
        _budget.maxRetainedServerMemberLists,
        _recentServerMemberLists.length,
      );
    }
    _enforceServerMemberListBudget();
  }

  /// Drops member lists, nicknames, member role maps, and command lists for
  /// servers outside the recent LRU window. Their data is re-fetched when the
  /// server is selected again.
  void _enforceServerMemberListBudget() {
    final keep = _recentServerMemberLists.toSet();
    _hydratedMembersServers.removeWhere((sid) => !keep.contains(sid));
    final members = state.membersByServer;
    final nicknames = state.memberNicknames;
    final memberRoles = state.memberRolesByServer;
    final commands = state.commandsByServer;
    final hasStaleMembers = members.keys.any((sid) => !keep.contains(sid));
    final hasStaleNicknames = nicknames.keys.any((sid) => !keep.contains(sid));
    final hasStaleMemberRoles = memberRoles.keys.any(
      (sid) => !keep.contains(sid),
    );
    final hasStaleCommands = commands.keys.any((sid) => !keep.contains(sid));
    if (!hasStaleMembers &&
        !hasStaleNicknames &&
        !hasStaleMemberRoles &&
        !hasStaleCommands) {
      return;
    }
    state = state.copyWith(
      membersByServer: hasStaleMembers
          ? (Map<String, List<String>>.from(members)
              ..removeWhere((sid, _) => !keep.contains(sid)))
          : members,
      memberNicknames: hasStaleNicknames
          ? (Map<String, Map<String, String>>.from(nicknames)
              ..removeWhere((sid, _) => !keep.contains(sid)))
          : nicknames,
      memberRolesByServer: hasStaleMemberRoles
          ? (Map<String, Map<String, List<String>>>.from(memberRoles)
              ..removeWhere((sid, _) => !keep.contains(sid)))
          : memberRoles,
      commandsByServer: hasStaleCommands
          ? (Map<String, List<YapinCommand>>.from(commands)
              ..removeWhere((sid, _) => !keep.contains(sid)))
          : commands,
    );
    _pruneProfilesIfNeeded();
  }

  /// Keeps the profile and presence caches bounded on long sessions. Profiles
  /// referenced by the current user, DMs, friends/blocks, and cached messages
  /// are always retained; profiles from the active server are preferred;
  /// oldest others go first and are lazily re-fetched when needed again.
  void _pruneProfilesIfNeeded({
    int? maxEntriesOverride,
    int? slackOverride,
  }) {
    final maxEntries = maxEntriesOverride ?? _budget.maxRetainedProfiles;
    final slack = slackOverride ?? _budget.profilePruneSlack;
    final profiles = state.profiles;
    if (profiles.length <= maxEntries + slack) return;

    final essential = <String>{};
    if (state.currentUserId.isNotEmpty) {
      essential.add(state.currentUserId);
    }
    for (final server in state.servers) {
      if (server.ownerId.isNotEmpty) essential.add(server.ownerId);
    }
    essential.addAll(state.friends.keys);
    essential.addAll(state.blockedUserIds);
    for (final dm in state.dmChannels) {
      essential.addAll(dm.memberIds);
    }
    final activeChannel = state.activeChannel;
    if (activeChannel != null) {
      essential.addAll(activeChannel.memberIds);
    }
    for (final messages in state.messagesByChannel.values) {
      for (final message in messages) {
        if (message.authorId.isNotEmpty) essential.add(message.authorId);
        if (message.content.contains('<@')) {
          essential.addAll(extractMentionedUserIds(message.content));
        }
      }
    }

    final preferred = <String>{};
    final activeServerId = state.activeServerId ?? activeChannel?.serverId;
    if (activeServerId != null) {
      final memberIds = state.membersByServer[activeServerId];
      if (memberIds != null && memberIds.length <= maxEntries) {
        preferred.addAll(memberIds);
      }
      final roleMap = state.memberRolesByServer[activeServerId];
      if (roleMap != null && roleMap.length <= maxEntries) {
        preferred.addAll(roleMap.keys);
      }
    }

    final excess = profiles.length - maxEntries;
    final removable = <String>[
      for (final id in profiles.keys)
        if (!essential.contains(id) && !preferred.contains(id)) id,
      for (final id in profiles.keys)
        if (!essential.contains(id) && preferred.contains(id)) id,
    ];
    if (removable.isEmpty) return;
    final drop = removable.take(excess).toSet();
    final nextProfiles = Map<String, YapinProfile>.from(profiles)
      ..removeWhere((id, _) => drop.contains(id));
    final keepPresence = <String>{...essential, ...preferred};
    final hasStalePresence = state.presenceByUser.keys.any(
      (id) => !keepPresence.contains(id),
    );
    state = state.copyWith(
      profiles: nextProfiles,
      presenceByUser: hasStalePresence
          ? (Map<String, String>.from(state.presenceByUser)
              ..removeWhere((id, _) => !keepPresence.contains(id)))
          : state.presenceByUser,
    );
  }

  void _pruneInviteCardsIfNeeded() {
    final cards = state.inviteCardsByCode;
    final limit = _budget.maxInviteCards;
    if (cards.length <= limit) return;
    final next = Map<String, YapinInviteCard>.from(cards);
    while (next.length > limit) {
      next.remove(next.keys.first);
    }
    state = state.copyWith(inviteCardsByCode: next);
  }

  void _touchAndPruneChannelCache(String channelId, {int? requestedRows}) {
    _recentChannelIds
      ..remove(channelId)
      ..add(channelId);
    final next = _boundedHistory(state, requestedRows: requestedRows);
    if (!identical(next, state)) state = next;
  }

  /// Apply the same budget to live traffic and completed page requests.
  /// Only explicit navigation promotes a channel over recently viewed ones.
  WorkspaceState _boundedHistory(
    WorkspaceState snapshot, {
    int? requestedRows,
  }) {
    final active = snapshot.activeChannelId;
    _recentChannelIds.removeWhere(
      (id) => !snapshot.messagesByChannel.containsKey(id),
    );
    // Explicit scrollback can extend the active window. Live updates keep
    // its size stable, and switching away restores the inactive budget.
    final activeRows = requestedRows ?? state.activeMessages.length;
    final activeLimit = activeRows > maxMessagesPerActiveChannel
        ? activeRows
        : maxMessagesPerActiveChannel;
    final histories = snapshot.messagesByChannel;
    Map<String, List<YapinMessage>>? changed;
    Map<String, bool>? more;
    final removed = <String>{};
    for (final entry in histories.entries) {
      final limit = entry.key == active
          ? activeLimit
          : _budget.maxMessagesPerInactiveChannel;
      if (entry.value.length <= limit) continue;
      final rows = entry.value;
      var drop = rows.length - limit;
      // Preserve recoverable local sends, even if they temporarily exceed
      // the budget. The cursor must still refer to a server message.
      final kept = <YapinMessage>[];
      for (final row in rows) {
        if (drop > 0 && row.sendStatus == MessageSendStatus.sent) {
          removed.add(row.id);
          drop--;
        } else {
          kept.add(row);
        }
      }
      if (kept.length == rows.length) continue;
      (changed ??= Map.of(histories))[entry.key] = kept;
      (more ??= Map.of(snapshot.hasMoreByChannel))[entry.key] = true;
    }
    if (histories.length > _budget.maxCachedChannels) {
      // Background-only channels have lower priority than visited histories.
      final candidates = [
        ...histories.keys.where((id) => !_recentChannelIds.contains(id)),
        ..._recentChannelIds,
      ];
      for (final id in candidates) {
        if ((changed ?? histories).length <= _budget.maxCachedChannels) break;
        final rows = (changed ?? histories)[id];
        if (id == active ||
            rows == null ||
            rows.any((m) => m.sendStatus != MessageSendStatus.sent)) {
          continue;
        }
        removed.addAll(rows.map((m) => m.id));
        (changed ??= Map.of(histories)).remove(id);
        (more ??= Map.of(snapshot.hasMoreByChannel)).remove(id);
        _recentChannelIds.remove(id);
        _loadedHistoryChannels.remove(id);
      }
    }
    if (changed == null) return snapshot;
    Map<String, T> prune<T>(Map<String, T> source) {
      if (!removed.any(source.containsKey)) return source;
      final next = Map.of(source);
      for (final id in removed) {
        next.remove(id);
      }
      return next;
    }

    return snapshot.copyWith(
      messagesByChannel: changed,
      hasMoreByChannel: more,
      reactionsByMessage: prune(snapshot.reactionsByMessage),
      pollsByMessageId: prune(snapshot.pollsByMessageId),
      ephemeralRepliesByMessage: prune(snapshot.ephemeralRepliesByMessage),
    );
  }

  Future<void> loadMessages(
    String channelId, {
    bool older = false,
    int limit = 50,
  }) async {
    final repo = _repo;
    if (repo == null) return;
    if (state.loadingChannels.contains(channelId)) return;

    final gen = _generation;
    final existing =
        state.messagesByChannel[channelId] ?? const <YapinMessage>[];
    final before = older
        ? existing
              .where((row) => row.sendStatus == MessageSendStatus.sent)
              .firstOrNull
              ?.createdAt
        : null;

    final loading = Set<String>.from(state.loadingChannels)..add(channelId);
    state = state.copyWith(loadingChannels: loading);

    try {
      final page = await repo.fetchChannelMessages(
        channelId,
        before: before,
        limit: limit,
      );
      if (!ref.mounted || gen != _generation) return;

      _loadedHistoryChannels.add(channelId);

      final profiles = page.profiles.isEmpty
          ? state.profiles
          : Map.of(state.profiles);
      for (final p in page.profiles) {
        final prevProfile = profiles[p.id];
        profiles[p.id] = prevProfile != null ? prevProfile.mergeWith(p) : p;
      }

      final currentList =
          state.messagesByChannel[channelId] ?? const <YapinMessage>[];
      final merged = mergeMessages(currentList, page.messages);

      final reactions = Map<String, List<YapinReaction>>.from(
        state.reactionsByMessage,
      );
      final pageIds = page.messages.map((m) => m.id).toSet();
      for (final id in pageIds) {
        reactions.remove(id);
      }
      for (final r in page.reactions) {
        reactions.putIfAbsent(r.messageId, () => <YapinReaction>[]).add(r);
      }

      final oldest = page.messages.isEmpty
          ? null
          : page.messages
                .map((message) => message.createdAt)
                .reduce((a, b) => a.isBefore(b) ? a : b);
      final cursorMoved =
          before == null || (oldest != null && oldest.isBefore(before));
      final hasMore = page.messages.length >= limit && cursorMoved;
      final nextMessages = Map<String, List<YapinMessage>>.from(
        state.messagesByChannel,
      )..[channelId] = merged;
      final nextHasMore = Map<String, bool>.from(state.hasMoreByChannel)
        ..[channelId] = hasMore;
      final nextLoading = Set<String>.from(state.loadingChannels)
        ..remove(channelId);

      final participated = page.messages.any(_isOwnThreadMessage);
      state = state.copyWith(
        profiles: profiles,
        messagesByChannel: nextMessages,
        participatedThreadIds: participated
            ? {...state.participatedThreadIds, channelId}
            : null,
        reactionsByMessage: reactions,
        hasMoreByChannel: nextHasMore,
        loadingChannels: nextLoading,
      );
      _pruneProfilesIfNeeded();
      if (state.activeChannelId == channelId) {
        _touchAndPruneChannelCache(
          channelId,
          requestedRows: older ? merged.length : currentList.length,
        );
      } else {
        state = _boundedHistory(state);
      }

      final texts = <String>[
        for (final m in page.messages) ...<String>[
          m.content,
          for (final e in m.embeds) ...<String>[
            if (e.description != null) e.description!,
            for (final f in e.fields) f.value,
          ],
        ],
        for (final rx in page.reactions) rx.emoji,
        for (final p in page.profiles) ...<String>[
          if (p.customStatus != null) p.customStatus!,
          p.bio,
        ],
      ];
      unawaited(
        _hydrateReferencedEntities(
          texts,
          gen,
          referencedUserIds: page.messages.map((message) => message.authorId),
        ),
      );
      if (!older) {
        unawaited(_hydrateChannelPolls(channelId, gen));
      }
    } on Object catch (err) {
      if (!ref.mounted || gen != _generation) return;
      final nextLoading = Set<String>.from(state.loadingChannels)
        ..remove(channelId);
      state = state.copyWith(
        loadingChannels: nextLoading,
        noticeMessage: 'Failed to load messages: $err',
      );
    }
  }

  Future<void> _hydrateReferencedEntities(
    Iterable<String> texts,
    int gen, {
    Iterable<String> referencedUserIds = const <String>[],
  }) async {
    final repo = _repo;
    if (repo == null || gen != _generation) return;

    final userIds = <String>{...referencedUserIds};
    final emojiIds = <String>{};
    final stickerIds = <String>{};
    final inviteCodes = <String>{};
    for (final text in texts) {
      if (text.isEmpty) continue;
      userIds.addAll(extractMentionedUserIds(text));
      emojiIds.addAll(extractCustomEmojiIds(text));
      stickerIds.addAll(extractStickerIds(text));
      inviteCodes.addAll(extractInviteCodes(text));
    }

    final missingStickers = stickerIds
        .where((id) => !state.stickersById.containsKey(id))
        .toList();
    if (missingStickers.isNotEmpty) {
      try {
        final fetched = await repo.fetchStickers(stickerIds: missingStickers);
        if (!ref.mounted || gen != _generation) return;
        if (fetched.isNotEmpty) {
          final stickers = Map<String, YapinSticker>.from(state.stickersById);
          for (final sticker in fetched) {
            stickers[sticker.id] = sticker;
          }
          state = state.copyWith(stickersById: stickers);
        }
      } on Object {
        // Sticker rows are optional on accounts without sticker access.
      }
    }

    if (!ref.mounted || gen != _generation) return;
    final missingUsers = userIds
        .where((id) => !state.profiles.containsKey(id))
        .toList();
    if (missingUsers.isNotEmpty) {
      try {
        final fetched = await repo.fetchProfiles(missingUsers);
        if (!ref.mounted || gen != _generation) return;
        if (fetched.isNotEmpty) {
          unawaited(ref.read(pikoCacheStoreProvider).putProfiles(fetched));
          final profiles = Map<String, YapinProfile>.from(state.profiles);
          for (final p in fetched) {
            final existing = profiles[p.id];
            profiles[p.id] = existing != null ? existing.mergeWith(p) : p;
          }
          state = state.copyWith(profiles: profiles);
          _pruneProfilesIfNeeded();
        }
      } on Object {
        // Non-fatal hydration.
      }
    }

    if (!ref.mounted || gen != _generation) return;
    final missingEmojis = emojiIds
        .where(
          (id) =>
              !state.emojisById.containsKey(id) &&
              !_inFlightEmojiIds.contains(id),
        )
        .toList();
    if (missingEmojis.isNotEmpty) {
      _inFlightEmojiIds.addAll(missingEmojis);
      try {
        List<YapinEmoji> fetched = const <YapinEmoji>[];
        try {
          fetched = await repo.fetchEmojisByIds(missingEmojis);
        } on Object {
          // Retry once below.
        }
        final fetchedIds = fetched.map((e) => e.id).toSet();
        final stillMissing = missingEmojis
            .where((id) => !fetchedIds.contains(id))
            .toList();
        if (stillMissing.isNotEmpty && ref.mounted && gen == _generation) {
          await Future<void>.delayed(const Duration(milliseconds: 350));
          if (ref.mounted && gen == _generation) {
            try {
              final retry = await repo.fetchEmojisByIds(stillMissing);
              if (retry.isNotEmpty) {
                fetched = <YapinEmoji>[...fetched, ...retry];
              }
            } on Object {
              // Non-fatal hydration.
            }
          }
        }
        if (ref.mounted && gen == _generation && fetched.isNotEmpty) {
          unawaited(
            ref
                .read(pikoCacheStoreProvider)
                .putEmojiMaps(fetched.map((e) => e.toCacheJson())),
          );
          final emojis = Map<String, YapinEmoji>.from(state.emojisById);
          for (final e in fetched) {
            emojis[e.id] = e;
          }
          state = state.copyWith(emojisById: emojis);
        }
      } finally {
        _inFlightEmojiIds.removeAll(missingEmojis);
      }
    }

    if (!ref.mounted || gen != _generation) return;
    final missingInvites = inviteCodes
        .where((code) => !state.inviteCardsByCode.containsKey(code))
        .take(5)
        .toList();
    for (final code in missingInvites) {
      try {
        final card = await repo.fetchInviteCard(code);
        if (!ref.mounted || gen != _generation) return;
        if (card != null) {
          final cards = Map<String, YapinInviteCard>.from(
            state.inviteCardsByCode,
          )..remove(code)..[code] = card;
          while (cards.length > _budget.maxInviteCards) {
            cards.remove(cards.keys.first);
          }
          state = state.copyWith(inviteCardsByCode: cards);
        }
      } on Object {
        // Non-fatal hydration.
      }
    }
  }

  Future<List<YapinSticker>> loadComposerStickers() async {
    final repo = _repo;
    if (repo == null) return const <YapinSticker>[];
    if (_stickersHydrated) return state.stickersById.values.toList();
    try {
      final fetched = await repo.fetchStickers();
      if (!ref.mounted) return const <YapinSticker>[];
      final stickers = Map<String, YapinSticker>.from(state.stickersById);
      for (final sticker in fetched) {
        stickers[sticker.id] = sticker;
      }
      state = state.copyWith(stickersById: stickers);
      _stickersHydrated = true;
      return state.stickersById.values.toList();
    } on Object {
      return ref.mounted ? state.stickersById.values.toList() : const [];
    }
  }

  Future<List<YapinEmoji>> fetchServerEmojis(String serverId) async =>
      _repo?.fetchServerEmojis(serverId) ?? const <YapinEmoji>[];

  Future<List<YapinSticker>> fetchServerStickers(String serverId) async =>
      (await _repo?.fetchStickers() ?? const <YapinSticker>[])
          .where((item) => item.serverId == serverId)
          .toList();

  Future<YapinEmoji> uploadServerEmoji(
    String serverId,
    String name,
    PickedLocalFile file,
  ) async {
    final repo = _repo;
    if (repo == null) throw StateError('You are not connected to a workspace.');
    final path = await repo.uploadMediaAsset(
      bucket: 'emojis',
      localPath: file.path,
      name: file.name,
      mime: file.mime,
    );
    if (!ref.mounted) throw StateError('Workspace closed during upload.');
    final emoji = await repo.createServerEmoji(
      serverId,
      name: name,
      path: path,
      animated:
          file.mime == 'image/gif' || file.name.toLowerCase().endsWith('.gif'),
    );
    if (!ref.mounted) throw StateError('Workspace closed during upload.');
    final emojis = Map<String, YapinEmoji>.from(state.emojisById)
      ..[emoji.id] = emoji;
    state = state.copyWith(emojisById: emojis);
    return emoji;
  }

  Future<YapinSticker> uploadServerSticker(
    String serverId,
    String name,
    PickedLocalFile file,
  ) async {
    final repo = _repo;
    if (repo == null) throw StateError('You are not connected to a workspace.');
    final path = await repo.uploadMediaAsset(
      bucket: 'stickers',
      localPath: file.path,
      name: file.name,
      mime: file.mime,
    );
    if (!ref.mounted) throw StateError('Workspace closed during upload.');
    final sticker = await repo.createServerSticker(
      serverId,
      name: name,
      path: path,
      animated:
          file.mime == 'image/gif' || file.name.toLowerCase().endsWith('.gif'),
    );
    if (!ref.mounted) throw StateError('Workspace closed during upload.');
    final stickers = Map<String, YapinSticker>.from(state.stickersById)
      ..[sticker.id] = sticker;
    state = state.copyWith(stickersById: stickers);
    return sticker;
  }

  Future<void> renameServerEmoji(String id, String name) async {
    await _repo?.renameServerEmoji(id, name);
    if (!ref.mounted) return;
    final old = state.emojisById[id];
    if (old == null) return;
    final emojis = Map<String, YapinEmoji>.from(state.emojisById)
      ..[id] = YapinEmoji(
        id: old.id,
        name: name,
        path: old.path,
        animated: old.animated,
        serverId: old.serverId,
      );
    state = state.copyWith(emojisById: emojis);
  }

  Future<void> deleteServerEmoji(String id) async {
    await _repo?.deleteServerEmoji(id);
    if (!ref.mounted) return;
    final emojis = Map<String, YapinEmoji>.from(state.emojisById)..remove(id);
    state = state.copyWith(emojisById: emojis);
  }

  Future<void> renameServerSticker(String id, String name) async {
    await _repo?.renameServerSticker(id, name);
    if (!ref.mounted) return;
    final old = state.stickersById[id];
    if (old == null) return;
    final stickers = Map<String, YapinSticker>.from(state.stickersById)
      ..[id] = YapinSticker(
        id: old.id,
        name: name,
        path: old.path,
        animated: old.animated,
        serverId: old.serverId,
      );
    state = state.copyWith(stickersById: stickers);
  }

  Future<void> deleteServerSticker(String id) async {
    await _repo?.deleteServerSticker(id);
    if (!ref.mounted) return;
    final stickers = Map<String, YapinSticker>.from(state.stickersById)
      ..remove(id);
    state = state.copyWith(stickersById: stickers);
  }

  Future<List<YapinGif>> searchComposerGifs(String query) async {
    final repo = _repo;
    if (repo == null) return const <YapinGif>[];
    return repo.searchGifs(query);
  }

  Future<bool> joinServerByInvite(String code) async {
    final repo = _repo;
    if (repo == null) return false;
    final trimmed = code.trim();
    final inviteCode =
        Uri.tryParse(trimmed)?.pathSegments.lastOrNull ?? trimmed;
    try {
      final serverId = await repo.joinServerByInvite(inviteCode);
      if (!ref.mounted) return false;
      final existingCard = state.inviteCardsByCode[inviteCode];
      if (existingCard != null) {
        final cards = Map<String, YapinInviteCard>.from(state.inviteCardsByCode)
          ..[inviteCode] = existingCard.copyWith(alreadyMember: true);
        state = state.copyWith(inviteCardsByCode: cards);
      }
      await reload();
      if (!ref.mounted) return false;
      await selectServer(serverId);
      return ref.mounted;
    } on Object catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(noticeMessage: 'Could not join server: $err');
      return false;
    }
  }

  Future<YapinServer?> resolveServerTag(String serverId) async {
    final joined = state.servers
        .where((server) => server.id == serverId)
        .firstOrNull;
    if (joined != null) return joined;
    final repo = _repo;
    if (repo == null) return null;
    try {
      final server = await repo.fetchServerTagInfo(serverId);
      if (!ref.mounted) return null;
      return server;
    } on Object catch (err) {
      if (!ref.mounted) return null;
      state = state.copyWith(noticeMessage: 'Could not load server: $err');
      return null;
    }
  }

  Future<void> joinPublicServerFromTag(String serverId) async {
    final repo = _repo;
    if (repo == null) return;
    final joinedServer = state.servers
        .where((server) => server.id == serverId)
        .firstOrNull;
    if (joinedServer != null) {
      await selectServer(serverId);
      return;
    }
    try {
      final publicServer = await repo.fetchPublicServerById(serverId);
      if (!ref.mounted) return;
      if (publicServer == null || !publicServer.discoverable) {
        state = state.copyWith(
          noticeMessage: 'This server is invite only or no longer available.',
        );
        return;
      }
      await repo.joinPublicServer(serverId);
      if (!ref.mounted) return;
      await reload();
      if (!ref.mounted) return;
      await selectServer(serverId);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Could not join server: $err');
    }
  }

  Future<void> _hydrateChannelPolls(String channelId, int gen) async {
    final repo = _repo;
    if (repo == null || gen != _generation) return;
    try {
      final polls = await repo.fetchChannelPolls(channelId);
      if (!ref.mounted || gen != _generation || polls.isEmpty) return;
      final next = Map<String, YapinPoll>.from(state.pollsByMessageId);
      for (final p in polls) {
        if (p.messageId.isNotEmpty) {
          next[p.messageId] = p;
        }
      }
      state = state.copyWith(pollsByMessageId: next);
    } on Object {
      // Non-fatal hydration.
    }
  }

  Future<void> votePoll(
    String messageId,
    String pollId,
    List<String> optionIds,
  ) async {
    final repo = _repo;
    if (repo == null) return;
    final previous = state.pollsByMessageId[messageId];
    if (previous != null) {
      final optimistic = previous.copyWith(
        options: previous.options.map((opt) {
          final selected = optionIds.contains(opt.id);
          final delta = (selected ? 1 : 0) - (opt.mine ? 1 : 0);
          return opt.copyWith(
            mine: selected,
            votes: (opt.votes + delta).clamp(0, 1 << 30),
          );
        }).toList(),
      );
      state = state.copyWith(
        pollsByMessageId: Map<String, YapinPoll>.from(state.pollsByMessageId)
          ..[messageId] = optimistic,
      );
    }
    try {
      final serverPoll = await repo.votePoll(pollId, optionIds);
      if (!ref.mounted) return;
      if (serverPoll != null && serverPoll.options.isNotEmpty) {
        state = state.copyWith(
          pollsByMessageId: Map<String, YapinPoll>.from(state.pollsByMessageId)
            ..[messageId] = serverPoll,
        );
      }
    } on Object catch (err) {
      if (!ref.mounted) return;
      if (previous != null) {
        state = state.copyWith(
          pollsByMessageId: Map<String, YapinPoll>.from(state.pollsByMessageId)
            ..[messageId] = previous,
          noticeMessage: 'Could not vote on poll: $err',
        );
      } else {
        state = state.copyWith(noticeMessage: 'Could not vote on poll: $err');
      }
    }
  }

  Future<void> createPoll({
    required String channelId,
    required String question,
    required List<String> options,
    bool multi = false,
    int? hours,
  }) async {
    final repo = _repo;
    final channel = state.activeChannel;
    final trimmedQuestion = question.trim();
    final normalizedOptions = options
        .map((option) => option.trim())
        .where((option) => option.isNotEmpty)
        .toList();
    if (trimmedQuestion.isEmpty ||
        normalizedOptions.length < 2 ||
        normalizedOptions.length > 10 ||
        normalizedOptions.toSet().length != normalizedOptions.length) {
      throw ArgumentError('Add a question and 2–10 unique answer options.');
    }
    if (repo == null || channel == null || channel.id != channelId) {
      throw StateError(
        'The active channel changed. Try creating the poll again.',
      );
    }
    if (!channel.isTextLike) {
      state = state.copyWith(noticeMessage: 'Polls are unavailable here.');
      throw StateError('Polls are unavailable in this channel.');
    }
    if (!state.canCreatePollInChannel(channel)) {
      final reason = !state.canSendInChannel(channel)
          ? (state.channelSendRestrictionReason(channel) ??
                'Polls are unavailable in this channel.')
          : 'You do not have permission to create polls here.';
      state = state.copyWith(noticeMessage: reason);
      throw StateError(reason);
    }

    try {
      await repo.createPoll(
        channelId,
        question: trimmedQuestion,
        options: normalizedOptions,
        multi: multi,
        hours: hours,
      );
      await _hydrateChannelPolls(channelId, _generation);
    } on Object catch (err) {
      state = state.copyWith(noticeMessage: 'Could not create poll: $err');
      rethrow;
    }
  }

  void dismissEphemeralReplies(String messageId) {
    if (!state.ephemeralRepliesByMessage.containsKey(messageId)) return;
    final next = Map<String, List<YapinInteractionReply>>.from(
      state.ephemeralRepliesByMessage,
    )..remove(messageId);
    state = state.copyWith(ephemeralRepliesByMessage: next);
  }

  Future<void> pressMessageButton(String messageId, String customId) async {
    final repo = _repo;
    if (repo == null) return;
    final gen = _generation;
    try {
      final interactionId = await repo.pressMessageButton(messageId, customId);
      if (interactionId == null || interactionId.isEmpty) return;
      for (final delayMs in const <int>[300, 900, 1800]) {
        await Future<void>.delayed(Duration(milliseconds: delayMs));
        if (gen != _generation) return;
        try {
          final replies = await repo.fetchInteractionReplies(interactionId);
          if (replies.isNotEmpty && gen == _generation) {
            final next = Map<String, List<YapinInteractionReply>>.from(
              state.ephemeralRepliesByMessage,
            )..[messageId] = replies;
            state = state.copyWith(ephemeralRepliesByMessage: next);
            return;
          }
        } on Object {
          // Keep polling remaining intervals.
        }
      }
    } on Object catch (err) {
      state = state.copyWith(noticeMessage: 'Button action failed: $err');
    }
  }

  Future<void> sendMessage(
    String rawContent, {
    String? replyToId,
    String? channelIdOverride,
  }) async {
    final repo = _repo;
    final channelId = channelIdOverride ?? state.activeChannelId;
    final content = rawContent.trim();
    if (repo == null || channelId == null || content.isEmpty) return;
    final channel = state.allChannels
        .where((c) => c.id == channelId)
        .firstOrNull;
    if (channel == null || !state.canSendInChannel(channel)) {
      final reason = channel != null
          ? (state.channelSendRestrictionReason(channel) ??
                'You cannot send messages in this channel.')
          : 'You cannot send messages in this channel.';
      state = state.copyWith(noticeMessage: reason);
      return;
    }

    final tempId = _uuid.v4();
    if (state.unreadBannerByChannel.containsKey(channelId)) {
      final banners = Map<String, int>.from(state.unreadBannerByChannel)
        ..remove(channelId);
      state = state.copyWith(unreadBannerByChannel: banners);
    }
    final optimistic = YapinMessage(
      id: tempId,
      channelId: channelId,
      authorId: state.currentUserId,
      content: content,
      createdAt: DateTime.now().toUtc(),
      replyToId: replyToId,
      sendStatus: MessageSendStatus.sending,
    );
    _upsertMessage(optimistic);

    try {
      final confirmed = await repo.sendMessage(
        id: tempId,
        channelId: channelId,
        authorId: state.currentUserId,
        content: content,
        replyToId: replyToId,
      );
      if (!ref.mounted) return;
      _upsertMessage(confirmed);
    } on Object catch (err) {
      if (!ref.mounted) return;
      _upsertMessage(
        optimistic.copyWith(
          sendStatus: MessageSendStatus.failed,
          errorMessage: err.toString(),
        ),
      );
    }
  }

  Future<void> retryMessage(String messageId, String channelId) async {
    final repo = _repo;
    if (repo == null) return;
    final list = state.messagesByChannel[channelId];
    if (list == null) return;
    final target = list.where((m) => m.id == messageId).firstOrNull;
    if (target == null) return;

    _upsertMessage(
      target.copyWith(sendStatus: MessageSendStatus.sending, clearError: true),
    );
    try {
      final confirmed = await repo.sendMessage(
        id: target.id,
        channelId: target.channelId,
        authorId: target.authorId,
        content: target.content,
        replyToId: target.replyToId,
      );
      if (!ref.mounted) return;
      _upsertMessage(confirmed);
    } on Object catch (err) {
      if (!ref.mounted) return;
      _upsertMessage(
        target.copyWith(
          sendStatus: MessageSendStatus.failed,
          errorMessage: err.toString(),
        ),
      );
    }
  }

  void discardFailedMessage(String messageId, String channelId) {
    final current = state.messagesByChannel[channelId];
    if (current == null) return;
    final updated = current.where((m) => m.id != messageId).toList();
    final nextMap = Map<String, List<YapinMessage>>.from(
      state.messagesByChannel,
    )..[channelId] = updated;
    state = state.copyWith(messagesByChannel: nextMap);
  }

  Future<void> editMessage({
    required String messageId,
    required String channelId,
    required String newContent,
  }) async {
    final repo = _repo;
    final trimmed = newContent.trim();
    if (repo == null || trimmed.isEmpty) return;
    try {
      final updated = await repo.editMessage(
        messageId: messageId,
        channelId: channelId,
        content: trimmed,
      );
      if (!ref.mounted) return;
      _upsertMessage(updated);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Could not edit message: $err');
    }
  }

  Future<void> deleteMessage({
    required String messageId,
    required String channelId,
  }) async {
    final repo = _repo;
    if (repo == null) return;
    try {
      await repo.deleteMessage(messageId: messageId);
      if (!ref.mounted) return;
      _removeMessage(messageId, channelId);
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Could not delete message: $err');
    }
  }

  Future<void> togglePinMessage({
    required String messageId,
    required String channelId,
  }) async {
    final repo = _repo;
    if (repo == null) return;
    final list = state.messagesByChannel[channelId];
    final target = list?.where((m) => m.id == messageId).firstOrNull;
    if (target == null) return;
    final pin = target.pinnedAt == null;
    _upsertMessage(
      target.copyWith(
        pinnedAt: pin ? DateTime.now().toUtc() : null,
        clearPinned: !pin,
      ),
    );
    try {
      await repo.setMessagePinned(messageId, pinned: pin);
      if (!ref.mounted) return;
      state = state.copyWith(
        noticeMessage: pin ? 'Message pinned.' : 'Message unpinned.',
      );
    } on Object catch (err) {
      if (!ref.mounted) return;
      _upsertMessage(target);
      state = state.copyWith(noticeMessage: 'Could not update pin: $err');
    }
  }

  Future<void> saveRemoteImage(String url, {String? suggestedName}) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
    Directory? tempDir;
    try {
      final uri = Uri.parse(url);
      final rawName = (suggestedName != null && suggestedName.trim().isNotEmpty)
          ? suggestedName.trim()
          : (uri.pathSegments.isNotEmpty ? uri.pathSegments.last : 'image.png');
      final safeName = rawName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      // Stream to disk instead of buffering the whole file (plus copies) in RAM.
      tempDir = await Directory.systemTemp.createTemp('piko_save_');
      final tempPath = '${tempDir.path}${Platform.pathSeparator}$safeName';
      await dio.download(url, tempPath);
      if (!ref.mounted) return;
      final tempFile = File(tempPath);
      if (!await tempFile.exists() || await tempFile.length() == 0) {
        throw Exception('Empty response');
      }
      final savedPath = await ref
          .read(nativeMediaBridgeProvider)
          .saveFileFromPath(suggestedName: safeName, path: tempPath);
      if (!ref.mounted) return;
      if (savedPath != null && savedPath.isNotEmpty) {
        state = state.copyWith(noticeMessage: 'Saved $safeName.');
        return;
      }
      final home = Platform.isWindows
          ? (Platform.environment['USERPROFILE'] ?? '')
          : (Platform.environment['HOME'] ?? '');
      final dir = Directory(
        home.isNotEmpty
            ? '$home${Platform.pathSeparator}Downloads'
            : Directory.systemTemp.path,
      );
      if (!await dir.exists()) await dir.create(recursive: true);
      final file = File('${dir.path}${Platform.pathSeparator}$safeName');
      try {
        await tempFile.rename(file.path);
      } on FileSystemException {
        await tempFile.copy(file.path);
      }
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Saved $safeName to Downloads.');
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Could not save image: $err');
    } finally {
      dio.close(force: false);
      if (tempDir != null) {
        try {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        } on Object {
          // Ignore temp cleanup failures.
        }
      }
    }
  }

  Future<void> sendMessageWithAttachment(
    PickedLocalFile file, {
    String caption = '',
    String? replyToId,
    void Function(double progress)? onProgress,
  }) async {
    final repo = _repo;
    final channelId = state.activeChannelId;
    if (repo == null || channelId == null) return;
    final channel = state.activeChannel;
    if (channel == null ||
        channel.id != channelId ||
        !state.canAttachFilesInChannel(channel)) {
      state = state.copyWith(
        noticeMessage: 'You cannot upload files in this channel.',
      );
      return;
    }
    final serverId = state.activeChannel?.serverId;
    final tempId = _uuid.v4();
    final optimistic = YapinMessage(
      id: tempId,
      channelId: channelId,
      authorId: state.currentUserId,
      content: caption.trim(),
      createdAt: DateTime.now().toUtc(),
      replyToId: replyToId,
      attachmentName: file.name,
      attachmentSize: file.size,
      localAttachmentPath: file.path,
      localAttachmentMime: file.mime,
      uploadProgress: 0,
      sendStatus: MessageSendStatus.sending,
    );
    _upsertMessage(optimistic);
    try {
      final uploaded = await repo.uploadAndScanAttachment(
        localPath: file.path,
        name: file.name,
        mime: file.mime,
        serverId: serverId,
        onProgress: (progress) {
          if (!ref.mounted) return;
          _upsertMessage(optimistic.copyWith(uploadProgress: progress));
          onProgress?.call(progress);
        },
      );
      if (!ref.mounted) return;
      final confirmed = await repo.sendMessage(
        id: tempId,
        channelId: channelId,
        authorId: state.currentUserId,
        content: caption.trim(),
        replyToId: replyToId,
        attachment: uploaded,
      );
      if (!ref.mounted) return;
      _upsertMessage(confirmed);
    } on Object catch (err) {
      if (!ref.mounted) return;
      _removeMessage(tempId, channelId);
      state = state.copyWith(noticeMessage: 'Upload failed: $err');
    }
  }

  Future<void> sendVoiceMessage(
    RecordedVoiceClip clip, {
    String? replyToId,
    void Function(double progress)? onProgress,
  }) async {
    final repo = _repo;
    final channelId = state.activeChannelId;
    if (repo == null || channelId == null) return;
    final channel = state.activeChannel;
    if (channel == null ||
        channel.id != channelId ||
        !state.canSendVoiceInChannel(channel)) {
      state = state.copyWith(
        noticeMessage: 'You cannot send voice messages in this channel.',
      );
      return;
    }
    final serverId = state.activeChannel?.serverId;
    final tempId = _uuid.v4();
    final optimistic = YapinMessage(
      id: tempId,
      channelId: channelId,
      authorId: state.currentUserId,
      content: '',
      createdAt: DateTime.now().toUtc(),
      replyToId: replyToId,
      attachmentName: clip.name,
      attachmentSize: clip.size,
      localAttachmentPath: clip.path,
      localAttachmentMime: clip.mime,
      voiceSecs: clip.durationSecs,
      voiceWave: clip.waveform,
      uploadProgress: 0,
      sendStatus: MessageSendStatus.sending,
    );
    _upsertMessage(optimistic);
    try {
      final uploaded = await repo.uploadAndScanAttachment(
        localPath: clip.path,
        name: clip.name,
        mime: clip.mime,
        serverId: serverId,
        voiceMessage: true,
        onProgress: (progress) {
          if (!ref.mounted) return;
          _upsertMessage(optimistic.copyWith(uploadProgress: progress));
          onProgress?.call(progress);
        },
      );
      if (!ref.mounted) return;
      final confirmed = await repo.sendMessage(
        id: tempId,
        channelId: channelId,
        authorId: state.currentUserId,
        content: '',
        replyToId: replyToId,
        attachment: uploaded,
        voiceSecs: clip.durationSecs.clamp(0.2, 305.0),
        voiceWave: clip.waveform,
      );
      if (!ref.mounted) return;
      _upsertMessage(confirmed);
    } on Object catch (err) {
      if (!ref.mounted) return;
      _removeMessage(tempId, channelId);
      state = state.copyWith(noticeMessage: 'Voice message failed: $err');
    }
  }

  Future<void> toggleReaction({
    required String messageId,
    required String emoji,
    bool superReaction = false,
  }) async {
    final repo = _repo;
    if (repo == null) return;
    final message = state.messagesByChannel.values
        .expand((messages) => messages)
        .where((item) => item.id == messageId)
        .firstOrNull;
    final channel = message == null
        ? null
        : state.allChannels.where((c) => c.id == message.channelId).firstOrNull;
    if (message == null ||
        channel == null ||
        !state.canReactInChannel(channel)) {
      state = state.copyWith(
        noticeMessage: 'You cannot add reactions in this channel.',
      );
      return;
    }
    final userId = state.currentUserId;
    final existing =
        state.reactionsByMessage[messageId] ?? const <YapinReaction>[];
    if (superReaction && existing.any((r) => r.userId == userId && r.isSuper)) {
      state = state.copyWith(
        noticeMessage: 'You can only add one super reaction per message.',
      );
      return;
    }
    final hasReacted = existing.any(
      (r) => r.userId == userId && r.emoji == emoji,
    );

    final nextReactions = Map<String, List<YapinReaction>>.from(
      state.reactionsByMessage,
    );
    final updatedList = List<YapinReaction>.from(existing);
    if (hasReacted && !superReaction) {
      updatedList.removeWhere((r) => r.userId == userId && r.emoji == emoji);
    } else {
      if (superReaction) {
        updatedList.removeWhere((r) => r.userId == userId && r.emoji == emoji);
      }
      updatedList.add(
        YapinReaction(
          id: 'local-$messageId-$emoji-$userId',
          messageId: messageId,
          userId: userId,
          emoji: emoji,
          isSuper: superReaction,
        ),
      );
    }
    nextReactions[messageId] = updatedList;
    state = state.copyWith(reactionsByMessage: nextReactions);

    try {
      await repo.toggleReaction(
        messageId: messageId,
        emoji: emoji,
        add: !hasReacted,
        userId: userId,
        superReaction: superReaction,
      );
    } on Object catch (err) {
      if (!ref.mounted) return;
      // Revert optimistic reaction on error.
      final reverted = Map<String, List<YapinReaction>>.from(
        state.reactionsByMessage,
      )..[messageId] = existing;
      state = state.copyWith(
        reactionsByMessage: reverted,
        noticeMessage: 'Could not update reaction: $err',
      );
    }
  }

  void notifyTyping() {
    final cid = state.activeChannelId;
    if (cid != null) {
      _repo?.sendTyping(cid);
    }
  }

  void setChannelFilter(String query) {
    state = state.copyWith(channelFilter: query);
  }

  void setMessageSearchQuery(String query) {
    state = state.copyWith(messageSearchQuery: query);
  }

  void dismissUnreadBanner([String? channelIdOverride]) {
    final cid = channelIdOverride ?? state.activeChannelId;
    if (cid == null || !state.unreadBannerByChannel.containsKey(cid)) return;
    final banners = Map<String, int>.from(state.unreadBannerByChannel)
      ..remove(cid);
    state = state.copyWith(unreadBannerByChannel: banners);
  }

  void toggleMembersPane() {
    state = state.copyWith(showMembers: !state.showMembers);
  }

  void dismissNotice() {
    state = state.copyWith(clearNotice: true);
  }

  void _syncTopics() {
    final repo = _repo;
    if (repo == null || state.currentUserId.isEmpty) return;
    final topics = <String>{
      'all',
      'user:${state.currentUserId}',
      for (final s in state.servers) 'server:${s.id}',
    };
    final active = state.activeChannel;
    if (active != null && active.serverId != null && active.isTextLike) {
      topics.add('chan:${active.id}');
    }
    repo.updateSubscriptions(topics);
  }

  void _handleRealtimeEvent(RealtimeEvent event) {
    switch (event) {
      case RtMessageEvent():
        _handleMessageEvent(event);
      case RtReactionEvent():
        _handleReactionEvent(event);
      case RtTypingEvent():
        _handleTypingEvent(event);
      case RtPresenceEvent():
        _handlePresenceEvent(event);
      case RtReadEvent():
        Map<String, int>? clear(Map<String, int> counts) {
          if (!event.channelIds.any(counts.containsKey)) return null;
          final next = Map.of(counts);
          for (final id in event.channelIds) {
            next.remove(id);
          }
          return next;
        }
        final unread = clear(state.unreadByChannel);
        final mentions = clear(state.mentionsByChannel);
        if (unread != null || mentions != null) {
          state = state.copyWith(
            unreadByChannel: unread,
            mentionsByChannel: mentions,
          );
        }
      case RtServerOrChannelEvent():
        if (event.eventType == 'server' &&
            (event.operation == 'DELETE' ||
                event.record?['deleted_at'] != null)) {
          final deleted = event.oldRecord ?? event.record;
          final serverId =
              deleted?['id']?.toString() ??
              deleted?['server_id']?.toString() ??
              '';
          if (serverId.isNotEmpty) {
            final removedChannelIds = state.channels
                .where((channel) => channel.serverId == serverId)
                .map((channel) => channel.id)
                .toSet();
            final removedMessageIds = state.messagesByChannel.entries
                .where((entry) => removedChannelIds.contains(entry.key))
                .expand((entry) => entry.value)
                .map((message) => message.id)
                .toSet();
            final channels = state.channels
                .where((channel) => channel.serverId != serverId)
                .toList();
            final activeWasRemoved = state.activeServerId == serverId;
            state = state.copyWith(
              servers: state.servers
                  .where((server) => server.id != serverId)
                  .toList(),
              channels: channels,
              categories: state.categories
                  .where((category) => category.serverId != serverId)
                  .toList(),
              activeServerId: activeWasRemoved ? null : state.activeServerId,
              activeChannelId: activeWasRemoved ? null : state.activeChannelId,
              membersByServer: Map<String, List<String>>.from(
                state.membersByServer,
              )..remove(serverId),
              rolesByServer: Map<String, List<YapinRole>>.from(
                state.rolesByServer,
              )..remove(serverId),
              memberRolesByServer: Map<String, Map<String, List<String>>>.from(
                state.memberRolesByServer,
              )..remove(serverId),
              channelOverridesByServer:
                  Map<String, List<YapinChannelOverride>>.from(
                    state.channelOverridesByServer,
                  )..remove(serverId),
              messagesByChannel: Map<String, List<YapinMessage>>.from(
                state.messagesByChannel,
              )..removeWhere((id, _) => removedChannelIds.contains(id)),
              reactionsByMessage: Map<String, List<YapinReaction>>.from(
                state.reactionsByMessage,
              )..removeWhere((id, _) => removedMessageIds.contains(id)),
            );
            _syncTopics();
          }
        } else if (event.eventType == 'unread' &&
            (event.operation == 'INSERT' || event.operation == 'UPDATE') &&
            event.record != null) {
          final cid = event.record!['channel_id']?.toString() ?? '';
          if (cid.isNotEmpty && cid != state.activeChannelId) {
            Map<String, int>? update(Map<String, int> counts, Object? value) {
              if (value is! num) return null;
              final count = value.toInt();
              if (count <= 0) {
                return counts.containsKey(cid)
                    ? (Map.of(counts)..remove(cid))
                    : null;
              }
              return counts[cid] == count
                  ? null
                  : (Map.of(counts)..[cid] = count);
            }

            final unread = update(
              state.unreadByChannel,
              event.record!['unread'],
            );
            final mentions = update(
              state.mentionsByChannel,
              event.record!['mentions'],
            );
            if (unread != null || mentions != null) {
              state = state.copyWith(
                unreadByChannel: unread,
                mentionsByChannel: mentions,
              );
            }
          }
        } else if (event.eventType == 'profiles_changed' &&
            event.record != null) {
          final incoming = YapinProfile.fromJson(event.record!);
          if (incoming.id.isNotEmpty) {
            final profiles = Map<String, YapinProfile>.from(state.profiles);
            final existing = profiles[incoming.id];
            profiles[incoming.id] = existing != null
                ? existing.mergeWith(incoming)
                : incoming;
            state = state.copyWith(profiles: profiles);
            _pruneProfilesIfNeeded();
          }
        } else if (event.eventType == 'friendship' ||
            event.eventType == 'friends') {
          final data = event.operation == 'DELETE'
              ? (event.oldRecord ?? event.record)
              : event.record;
          if (data != null) {
            final requester = data['requester']?.toString() ?? '';
            final addressee = data['addressee']?.toString() ?? '';
            final other = requester == state.currentUserId
                ? addressee
                : requester;
            if (other.isNotEmpty && other != state.currentUserId) {
              final next = Map<String, String>.from(state.friends);
              if (event.operation == 'DELETE') {
                next.remove(other);
              } else {
                final status = data['status']?.toString() ?? '';
                next[other] = status == 'accepted'
                    ? 'accepted'
                    : (requester == state.currentUserId
                          ? 'outgoing'
                          : 'incoming');
              }
              state = state.copyWith(friends: next);
              if (_repo != null && !state.profiles.containsKey(other)) {
                unawaited(_fetchProfilesDeduplicated(_repo!, <String>[other]));
              }
            }
          }
        } else if (event.eventType == 'server' &&
            event.operation == 'UPDATE' &&
            event.record != null) {
          final record = event.record!;
          final sid = record['id']?.toString() ?? '';
          if (sid.isNotEmpty && state.servers.any((s) => s.id == sid)) {
            state = state.copyWith(
              servers: state.servers.map((s) {
                if (s.id != sid) return s;
                return s.copyWith(
                  name: record['name'] is String
                      ? record['name'] as String
                      : null,
                  ownerId: record['owner_id'] is String
                      ? record['owner_id'] as String
                      : null,
                  description: record['description'] is String
                      ? record['description'] as String
                      : null,
                  rulesChannelId: record.containsKey('rules_channel_id')
                      ? (record['rules_channel_id'] is String
                            ? record['rules_channel_id'] as String
                            : null)
                      : s.rulesChannelId,
                  everyonePerms: record['everyone_perms'] is Map
                      ? Map<String, dynamic>.from(
                          record['everyone_perms'] as Map,
                        )
                      : null,
                  verificationLevel: record['verification_level'] is num
                      ? (record['verification_level'] as num).toInt()
                      : null,
                  joinApply: record['join_apply'] is bool
                      ? record['join_apply'] as bool
                      : null,
                );
              }).toList(),
            );
            _ensureActiveChannelVisible();
          }
        } else if (event.eventType == 'channel' || event.table == 'channels') {
          final data = event.operation == 'DELETE'
              ? (event.oldRecord ?? event.record)
              : event.record;
          final cid = data?['id']?.toString() ?? '';
          if (cid.isNotEmpty && state.dmChannels.any((c) => c.id == cid)) {
            if (event.operation == 'DELETE') {
              final remaining = state.dmChannels
                  .where((c) => c.id != cid)
                  .toList();
              state = state.copyWith(
                dmChannels: remaining,
                activeChannelId: state.activeChannelId == cid
                    ? (remaining.isNotEmpty ? remaining.first.id : null)
                    : state.activeChannelId,
              );
            } else if (event.operation == 'UPDATE' && event.record != null) {
              final updatedName = event.record!['name'] is String
                  ? event.record!['name'] as String
                  : null;
              final updatedIcon = event.record!['icon_path'] is String
                  ? event.record!['icon_path'] as String
                  : null;
              state = state.copyWith(
                dmChannels: state.dmChannels.map((c) {
                  if (c.id != cid) return c;
                  return c.copyWith(
                    name: updatedName ?? c.name,
                    iconPath: updatedIcon ?? c.iconPath,
                  );
                }).toList(),
              );
            }
          } else if (cid.isNotEmpty &&
              (data?['server_id'] != null ||
                  state.channels.any((c) => c.id == cid))) {
            if (event.operation == 'DELETE') {
              state = state.copyWith(
                channels: state.channels.where((c) => c.id != cid).toList(),
              );
              _ensureActiveChannelVisible();
            } else if (data != null) {
              final existing = state.channels
                  .where((c) => c.id == cid)
                  .firstOrNull;
              final parsed = YapinChannel.fromJson(
                data,
                allowedRoles:
                    existing != null &&
                        !data.containsKey('allowed_roles') &&
                        !data.containsKey('allowedRoles')
                    ? existing.allowedRoles
                    : null,
                postRoles:
                    existing != null &&
                        !data.containsKey('post_roles') &&
                        !data.containsKey('postRoles')
                    ? existing.postRoles
                    : null,
              );
              final nextChannels = existing == null
                  ? <YapinChannel>[...state.channels, parsed]
                  : state.channels
                        .map((c) => c.id == cid ? parsed : c)
                        .toList();
              nextChannels.sort((a, b) => a.position.compareTo(b.position));
              state = state.copyWith(channels: nextChannels);
              _ensureActiveChannelVisible();
            }
          }
        } else if (event.eventType == 'server_members' ||
            event.table == 'server_members' ||
            (event.eventType == 'member' && event.table == 'server_members')) {
          final data = event.operation == 'DELETE'
              ? (event.oldRecord ?? event.record)
              : event.record;
          final sid =
              data?['server_id']?.toString() ?? data?['sid']?.toString() ?? '';
          final uid =
              data?['user_id']?.toString() ?? data?['uid']?.toString() ?? '';
          if (sid.isNotEmpty && uid.isNotEmpty) {
            final members = Map<String, List<String>>.from(
              state.membersByServer,
            );
            final memberIds = List<String>.from(
              members[sid] ?? const <String>[],
            );
            if (event.operation == 'DELETE') {
              memberIds.remove(uid);
            } else if (!memberIds.contains(uid)) {
              memberIds.add(uid);
            }
            members[sid] = memberIds;

            final nicknames = Map<String, Map<String, String>>.from(
              state.memberNicknames,
            );
            final serverNicknames = Map<String, String>.from(
              nicknames[sid] ?? const <String, String>{},
            );
            if (event.operation == 'DELETE') {
              serverNicknames.remove(uid);
            } else if (data?['nickname'] is String) {
              final nickname = (data!['nickname'] as String).trim();
              if (nickname.isEmpty) {
                serverNicknames.remove(uid);
              } else {
                serverNicknames[uid] = nickname;
              }
            }
            nicknames[sid] = serverNicknames;

            final memberRoles = Map<String, Map<String, List<String>>>.from(
              state.memberRolesByServer,
            );
            if (event.operation == 'DELETE') {
              final byUser = Map<String, List<String>>.from(
                memberRoles[sid] ?? const <String, List<String>>{},
              )..remove(uid);
              memberRoles[sid] = byUser;
            }
            state = state.copyWith(
              membersByServer: members,
              memberNicknames: nicknames,
              memberRolesByServer: memberRoles,
            );
            _ensureActiveChannelVisible();
          }
        } else if (event.table == 'member_roles' ||
            event.eventType == 'member_roles') {
          final data = event.operation == 'DELETE'
              ? (event.oldRecord ?? event.record)
              : event.record;
          final sid = data?['server_id']?.toString() ?? '';
          final uid = data?['user_id']?.toString() ?? '';
          final rid = data?['role_id']?.toString() ?? '';
          if (sid.isNotEmpty && uid.isNotEmpty && rid.isNotEmpty) {
            final byServer = Map<String, Map<String, List<String>>>.from(
              state.memberRolesByServer,
            );
            final byUser = Map<String, List<String>>.from(
              byServer[sid] ?? const <String, List<String>>{},
            );
            final list = List<String>.from(byUser[uid] ?? const <String>[]);
            if (event.operation == 'DELETE') {
              list.remove(rid);
            } else if (!list.contains(rid)) {
              list.add(rid);
            }
            if (list.isEmpty) {
              byUser.remove(uid);
            } else {
              byUser[uid] = list;
            }
            byServer[sid] = byUser;
            state = state.copyWith(memberRolesByServer: byServer);
            _ensureActiveChannelVisible();
          }
        } else if (event.table == 'channel_roles' ||
            event.eventType == 'channel_roles' ||
            event.table == 'channel_post_roles' ||
            event.eventType == 'channel_post_roles') {
          final isPostRole =
              event.table == 'channel_post_roles' ||
              event.eventType == 'channel_post_roles';
          final data = event.operation == 'DELETE'
              ? (event.oldRecord ?? event.record)
              : event.record;
          final cid = data?['channel_id']?.toString() ?? '';
          final rid = data?['role_id']?.toString() ?? '';
          if (cid.isNotEmpty &&
              rid.isNotEmpty &&
              state.channels.any((c) => c.id == cid)) {
            state = state.copyWith(
              channels: state.channels.map((c) {
                if (c.id != cid) return c;
                final list = List<String>.from(
                  isPostRole ? c.postRoles : c.allowedRoles,
                );
                if (event.operation == 'DELETE') {
                  list.remove(rid);
                } else if (!list.contains(rid)) {
                  list.add(rid);
                }
                return isPostRole
                    ? c.copyWith(postRoles: list)
                    : c.copyWith(allowedRoles: list);
              }).toList(),
            );
            _ensureActiveChannelVisible();
          }
        } else if (event.table == 'channel_overrides' ||
            event.eventType == 'channel_overrides') {
          final data = event.operation == 'DELETE'
              ? (event.oldRecord ?? event.record)
              : event.record;
          if (data != null) {
            final ovId = data['id']?.toString() ?? '';
            final sid = data['server_id']?.toString() ?? '';
            if (sid.isNotEmpty && ovId.isNotEmpty) {
              final next = Map<String, List<YapinChannelOverride>>.from(
                state.channelOverridesByServer,
              );
              final list = List<YapinChannelOverride>.from(
                next[sid] ?? const <YapinChannelOverride>[],
              )..removeWhere((ov) => ov.id == ovId);
              if (event.operation != 'DELETE') {
                list.add(YapinChannelOverride.fromJson(data));
              }
              next[sid] = list;
              state = state.copyWith(channelOverridesByServer: next);
              _ensureActiveChannelVisible();
            }
          }
        } else if (event.eventType == 'roles' || event.table == 'roles') {
          final data = event.operation == 'DELETE'
              ? (event.oldRecord ?? event.record)
              : event.record;
          if (data != null) {
            final rid = data['id']?.toString() ?? '';
            final sid = data['server_id']?.toString() ?? '';
            if (rid.isNotEmpty && sid.isNotEmpty) {
              final next = Map<String, List<YapinRole>>.from(
                state.rolesByServer,
              );
              final list = List<YapinRole>.from(
                next[sid] ?? const <YapinRole>[],
              )..removeWhere((r) => r.id == rid);
              if (event.operation != 'DELETE') {
                list.add(YapinRole.fromJson(data));
                list.sort((a, b) => b.position.compareTo(a.position));
              }
              next[sid] = list;
              state = state.copyWith(rolesByServer: next);
              _ensureActiveChannelVisible();
            }
          }
        } else if (event.eventType == 'member' &&
            event.table == 'channel_members') {
          final data = event.operation == 'DELETE'
              ? (event.oldRecord ?? event.record)
              : event.record;
          final cid = data?['channel_id']?.toString() ?? '';
          final uid = data?['user_id']?.toString() ?? '';
          if (cid.isNotEmpty &&
              uid.isNotEmpty &&
              state.dmChannels.any((c) => c.id == cid)) {
            state = state.copyWith(
              dmChannels: state.dmChannels.map((c) {
                if (c.id != cid) return c;
                final members = Set<String>.from(c.memberIds);
                if (event.operation == 'DELETE') {
                  members.remove(uid);
                } else {
                  members.add(uid);
                }
                return c.copyWith(memberIds: members.toList());
              }).toList(),
            );
          }
        }
      case RtAuthAck():
      case RtSubscribed():
      case RtRevoked():
      case RtVoiceRoster():
      case RtVoiceElsewhere():
      case RtUnknownEvent():
        return;
    }
  }

  void _handleMessageEvent(RtMessageEvent event) {
    if (event.operation == 'DELETE') {
      final data = event.oldRecord ?? event.record;
      final id = data['id']?.toString() ?? '';
      final cid = data['channel_id']?.toString() ?? '';
      if (id.isNotEmpty && cid.isNotEmpty) {
        _removeMessage(id, cid);
      }
      return;
    }

    final msg = YapinMessage.fromJson(event.record);
    if (msg.id.isEmpty || msg.channelId.isEmpty) return;
    _upsertMessage(msg);
    unawaited(
      _hydrateReferencedEntities(
        <String>[
          msg.content,
          for (final e in msg.embeds) ...<String>[
            if (e.description != null) e.description!,
            for (final f in e.fields) f.value,
          ],
        ],
        _generation,
        referencedUserIds: <String>[msg.authorId],
      ),
    );

    if (event.operation == 'INSERT' && msg.authorId != state.currentUserId) {
      final settings = ref.read(settingsControllerProvider);
      if (settings.desktopNotifications &&
          msg.channelId != state.activeChannelId) {
        unawaited(_notifyForMessage(msg));
      }
      _clearTyping(msg.channelId, msg.authorId);
      if (msg.channelId == state.activeChannelId) {
        unawaited(_markLiveRead(msg.channelId));
      } else {
        final unread = Map<String, int>.from(state.unreadByChannel);
        unread[msg.channelId] = (unread[msg.channelId] ?? 0) + 1;
        state = state.copyWith(unreadByChannel: unread);
      }
    }
  }

  // The RPC marks everything through server time. Never issue a queued
  // follow-up after the user has left the conversation.
  Future<void> _markLiveRead(String channelId) async {
    final repo = _repo;
    if (repo == null) return;
    if (!_reading.add(channelId)) {
      _readAgain.add(channelId);
      return;
    }
    final gen = _generation;
    do {
      await repo.markRead(channelId).catchError((_) {});
      if (!ref.mounted || gen != _generation) return;
    } while (_readAgain.remove(channelId) &&
        state.activeChannelId == channelId);
    _reading.remove(channelId);
  }

  Future<void> _notifyForMessage(YapinMessage message) async {
    try {
      if (Platform.isMacOS) {
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.resumed) {
          return;
        }
      } else if (await windowManager.isFocused()) {
        return;
      }
    } on Object {
      // Missing desktop window support is expected in widget tests.
    }
    if (!ref.mounted ||
        !ref.read(settingsControllerProvider).desktopNotifications) {
      return;
    }
    final channel = state.channels
        .where((item) => item.id == message.channelId)
        .firstOrNull;
    final profile = state.profiles[message.authorId];
    final author = profile?.displayName ?? profile?.username ?? 'New message';
    final location = channel?.name ?? 'Direct message';
    final body = message.content.trim().isEmpty
        ? 'Sent an attachment'
        : message.content.trim();
    await DesktopNotifications.instance.showMessage(
      id: message.id.hashCode & 0x7fffffff,
      title: '$author · $location',
      body: body.length > 180 ? '${body.substring(0, 177)}…' : body,
    );
  }

  void _handleReactionEvent(RtReactionEvent event) {
    if (event.operation == 'DELETE') {
      final data = event.oldRecord ?? event.record;
      final id = data['id']?.toString() ?? '';
      final msgId = data['message_id']?.toString() ?? '';
      final userId = data['user_id']?.toString() ?? '';
      final emoji = data['emoji']?.toString() ?? '';
      final isSuper =
          data['is_super'] == true ||
          data['super'] == true ||
          data['super_reaction'] == true ||
          data['type'] == 'super';
      if (id.isNotEmpty) {
        final reactions = state.reactionsByMessage;
        final key = msgId.isNotEmpty
            ? msgId
            : reactions.keys
                  .where(
                    (key) =>
                        reactions[key]!.any((reaction) => reaction.id == id),
                  )
                  .firstOrNull;
        final rows = reactions[key];
        if (key == null || rows == null) return;
        final index = rows.indexWhere((reaction) => reaction.id == id);
        if (index < 0) return;
        final next = Map.of(reactions);
        if (rows.length == 1) {
          next[key] = const <YapinReaction>[];
        } else {
          next[key] = List.of(rows)..removeAt(index);
        }
        state = state.copyWith(reactionsByMessage: next);
        return;
      }
      if (msgId.isEmpty) return;
      final current = state.reactionsByMessage[msgId];
      if (current == null) return;
      final updated = current
          .where(
            (r) =>
                !(r.userId == userId &&
                    r.emoji == emoji &&
                    r.isSuper == isSuper),
          )
          .toList();
      final next = Map<String, List<YapinReaction>>.from(
        state.reactionsByMessage,
      )..[msgId] = updated;
      state = state.copyWith(reactionsByMessage: next);
      return;
    }

    final reaction = YapinReaction.fromJson(event.record);
    if (reaction.messageId.isEmpty || reaction.emoji.isEmpty) return;
    // Pages supply authoritative reactions for unloaded histories.
    if (!state.reactionsByMessage.containsKey(reaction.messageId) &&
        !_hasLoadedMessage(reaction.messageId)) {
      return;
    }
    final current = List<YapinReaction>.from(
      state.reactionsByMessage[reaction.messageId] ?? const <YapinReaction>[],
    );
    final index = current.indexWhere(
      (r) => r.userId == reaction.userId && r.emoji == reaction.emoji,
    );
    if (index >= 0) {
      current[index] = reaction;
    } else {
      current.add(reaction);
    }
    {
      final next = Map<String, List<YapinReaction>>.from(
        state.reactionsByMessage,
      )..[reaction.messageId] = current;
      state = state.copyWith(reactionsByMessage: next);
      final customIds = extractCustomEmojiIds(reaction.emoji);
      if (customIds.any((id) => !state.emojisById.containsKey(id))) {
        unawaited(
          _hydrateReferencedEntities(<String>[reaction.emoji], _generation),
        );
      }
    }
  }

  void _handleTypingEvent(RtTypingEvent event) {
    if (event.userId == state.currentUserId) return;
    final display =
        event.username ??
        state.profiles[event.userId]?.effectiveName ??
        'Someone';
    final timerKey = '${event.channelId}:${event.userId}';
    _typingTimers[timerKey]?.cancel();
    _typingTimers[timerKey] = Timer(const Duration(seconds: 6), () {
      _clearTyping(event.channelId, event.userId);
    });
    if (state.typingByChannel[event.channelId]?[event.userId] == display) {
      return;
    }
    final byChannel = Map<String, Map<String, String>>.from(
      state.typingByChannel,
    );
    final users = Map<String, String>.from(
      byChannel[event.channelId] ?? const <String, String>{},
    )..[event.userId] = display;
    byChannel[event.channelId] = users;
    state = state.copyWith(typingByChannel: byChannel);
  }

  void _clearTyping(String channelId, String userId) {
    final timerKey = '$channelId:$userId';
    _typingTimers.remove(timerKey)?.cancel();
    final existing = state.typingByChannel[channelId];
    if (existing == null || !existing.containsKey(userId)) return;
    final byChannel = Map<String, Map<String, String>>.from(
      state.typingByChannel,
    );
    final users = Map<String, String>.from(existing)..remove(userId);
    if (users.isEmpty) {
      byChannel.remove(channelId);
    } else {
      byChannel[channelId] = users;
    }
    state = state.copyWith(typingByChannel: byChannel);
  }

  bool _hasLoadedMessage(String messageId) {
    final activeId = state.activeChannelId;
    if (activeId != null) {
      final activeRows = state.messagesByChannel[activeId];
      if (activeRows != null &&
          activeRows.any((row) => row.id == messageId)) {
        return true;
      }
    }
    for (final entry in state.messagesByChannel.entries) {
      if (entry.key == activeId) continue;
      if (entry.value.any((row) => row.id == messageId)) return true;
    }
    return false;
  }

  void _handlePresenceEvent(RtPresenceEvent event) {
    if (event.full) {
      _presenceFlushTimer?.cancel();
      _presenceFlushTimer = null;
      _pendingPresenceUpdates = null;
      final next = <String, String>{};
      for (final row in event.rows) {
        final uid = (row['uid'] ?? row['user_id'] ?? '').toString();
        final status = (row['st'] ?? row['status'] ?? 'off').toString();
        if (uid.isNotEmpty) {
          next[uid] = status;
        }
      }
      if (!next.containsKey(state.currentUserId)) {
        final prevSelf = state.presenceByUser[state.currentUserId];
        if (prevSelf != null) {
          next[state.currentUserId] = prevSelf;
        }
      }
      if (mapEquals(next, state.presenceByUser)) return;
      state = state.copyWith(presenceByUser: next);
      return;
    }

    // Apply the first incremental update immediately, then coalesce bursts
    // arriving within 100 ms into a single state publication.
    if (_presenceFlushTimer != null) {
      final pending = _pendingPresenceUpdates ??= <String, String>{};
      for (final row in event.rows) {
        final uid = (row['uid'] ?? row['user_id'] ?? '').toString();
        final status = (row['st'] ?? row['status'] ?? 'off').toString();
        if (uid.isNotEmpty) {
          pending[uid] = status;
        }
      }
      return;
    }

    Map<String, String>? next;
    for (final row in event.rows) {
      final uid = (row['uid'] ?? row['user_id'] ?? '').toString();
      final status = (row['st'] ?? row['status'] ?? 'off').toString();
      if (uid.isNotEmpty && (next ?? state.presenceByUser)[uid] != status) {
        (next ??= Map.of(state.presenceByUser))[uid] = status;
      }
    }
    if (next == null) return;
    state = state.copyWith(presenceByUser: next);
    _presenceFlushTimer = Timer(
      const Duration(milliseconds: 100),
      _flushPendingPresence,
    );
  }

  void _flushPendingPresence() {
    _presenceFlushTimer = null;
    final pending = _pendingPresenceUpdates;
    _pendingPresenceUpdates = null;
    if (!ref.mounted || pending == null || pending.isEmpty) return;
    Map<String, String>? next;
    for (final entry in pending.entries) {
      if ((next ?? state.presenceByUser)[entry.key] != entry.value) {
        (next ??= Map.of(state.presenceByUser))[entry.key] = entry.value;
      }
    }
    if (next != null) {
      state = state.copyWith(presenceByUser: next);
    }
  }

  bool _isOwnThreadMessage(YapinMessage message) =>
      message.authorId == state.currentUserId &&
      !message.system &&
      message.sendStatus == MessageSendStatus.sent &&
      !state.participatedThreadIds.contains(message.channelId) &&
      state.channels.any(
        (channel) => channel.id == message.channelId && channel.isThread,
      );

  void _upsertMessage(YapinMessage message) {
    final current =
        state.messagesByChannel[message.channelId] ?? const <YapinMessage>[];
    final updated = mergeMessages(current, <YapinMessage>[message]);
    final nextMap = Map<String, List<YapinMessage>>.from(
      state.messagesByChannel,
    )..[message.channelId] = updated;
    state = _boundedHistory(
      state.copyWith(
        messagesByChannel: nextMap,
        participatedThreadIds: _isOwnThreadMessage(message)
            ? {...state.participatedThreadIds, message.channelId}
            : null,
      ),
    );
  }

  void _removeMessage(String messageId, String channelId) {
    final current = state.messagesByChannel[channelId];
    if (current == null) return;
    final updated = current.where((m) => m.id != messageId).toList();
    final nextMap = Map<String, List<YapinMessage>>.from(
      state.messagesByChannel,
    )..[channelId] = updated;
    final nextReactions = Map<String, List<YapinReaction>>.from(
      state.reactionsByMessage,
    )..remove(messageId);
    state = state.copyWith(
      messagesByChannel: nextMap,
      reactionsByMessage: nextReactions,
    );
  }
}
