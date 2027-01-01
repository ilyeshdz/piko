import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/forum_post.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server_template.dart';
import 'package:piko/core/models/yapin_privacy_settings.dart';
import 'package:piko/core/models/yapin_notification_preferences.dart';
import 'package:piko/core/network/yapin_http_client.dart';
import 'package:piko/core/realtime/yapin_realtime_client.dart';
import 'package:piko/core/repositories/workspace_repository.dart';

class _RecordedRequest {
  _RecordedRequest({
    required this.method,
    required this.uri,
    required this.headers,
    required this.body,
  });

  final String method;
  final Uri uri;
  final Map<String, dynamic> headers;
  final dynamic body;
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  final List<_RecordedRequest> requests = <_RecordedRequest>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(
      _RecordedRequest(
        method: options.method,
        uri: options.uri,
        headers: Map<String, dynamic>.from(options.headers),
        body: options.data,
      ),
    );
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(Object data, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json'],
    },
  );
}

void main() {
  test(
    'notification preferences and authorized apps use Yapin endpoints',
    () async {
      final adapter = _FakeAdapter((options) async {
        if (options.path.endsWith('/notif_prefs')) {
          return _jsonBody(<dynamic>[
            <String, dynamic>{
              'quiet_on': true,
              'quiet_start': 1320,
              'quiet_end': 480,
              'quiet_tz': 'Europe/Paris',
              'friends_through': true,
            },
          ]);
        }
        if (options.path.endsWith('/rpc/oauth_my_grants')) {
          return _jsonBody(<dynamic>[
            <String, dynamic>{
              'app_id': 'app-1',
              'name': 'Sample',
              'owner_username': 'owner',
              'scope': <String>['profile', 'avatar'],
              'first_at': '2026-01-02T03:04:05Z',
              'last_at': '2026-02-03T04:05:06Z',
              'icon_path': 'icons/sample.png',
            },
          ]);
        }
        return _jsonBody(<String, dynamic>{});
      });
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: dio,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u-1',
      );
      addTearDown(repo.dispose);

      final prefs = await repo.fetchNotificationPreferences();
      final apps = await repo.fetchAuthorizedApps();
      await repo.revokeAuthorizedApp('app-1');

      expect(prefs.quietHoursEnabled, isTrue);
      expect(prefs.quietStartMinute, 1320);
      expect(prefs.quietEndMinute, 480);
      expect(prefs.timeZone, 'Europe/Paris');
      expect(prefs.friendsCanReach, isTrue);
      expect(apps, hasLength(1));
      expect(apps.single.name, 'Sample');
      expect(apps.single.scopes, <String>['profile', 'avatar']);
      expect(
        adapter.requests
            .singleWhere(
              (request) => request.uri.path.endsWith('/rpc/oauth_revoke'),
            )
            .body,
        <String, dynamic>{'p_app_id': 'app-1'},
      );
    },
  );

  test('quiet hours call the confirmed Yapin RPC parameter contract', () async {
    final adapter = _FakeAdapter(
      (options) async => _jsonBody(<String, dynamic>{}),
    );
    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    await repo.updateNotificationPreferences(
      preferences: const YapinNotificationPreferences(
        quietHoursEnabled: true,
        quietStartMinute: 1320,
        quietEndMinute: 480,
        timeZone: 'Europe/Paris',
        friendsCanReach: true,
      ),
    );

    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, endsWith('/rpc/set_quiet_hours'));
    expect(request.body, <String, dynamic>{
      'on_': true,
      'start_min': 1320,
      'end_min': 480,
      'tz': 'Europe/Paris',
      'friends': true,
    });
  });

  test(
    'server notification choices use Yapin notification RPC contracts',
    () async {
      final muteUntil = DateTime.now().add(const Duration(hours: 1)).toUtc();
      final adapter = _FakeAdapter((options) async {
        if (options.path.endsWith('/rpc/my_notify_settings')) {
          return _jsonBody(<dynamic>[
            <String, dynamic>{
              'server_id': 's-1',
              'channel_id': null,
              'level': 'none',
            },
          ]);
        }
        if (options.path.endsWith('/notify_quiet')) {
          return _jsonBody(<dynamic>[
            <String, dynamic>{
              'server_id': 's-1',
              'quiet_everyone': true,
              'quiet_roles': false,
            },
          ]);
        }
        if (options.path.endsWith('/server_mutes')) {
          return _jsonBody(<dynamic>[
            <String, dynamic>{
              'server_id': 's-1',
              'muted_until': muteUntil.toIso8601String(),
            },
          ]);
        }
        if (options.path.endsWith('/rpc/set_server_mute')) {
          return _jsonBody(muteUntil.toIso8601String());
        }
        return _jsonBody(<String, dynamic>{});
      });
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: dio,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u-1',
      );
      addTearDown(repo.dispose);

      final settings = await repo.fetchServerNotificationSettings();
      await repo.setServerNotificationLevel('s-1', 'all');
      await repo.setServerNotificationSuppression(
        's-1',
        everyone: false,
        roles: true,
      );
      final until = await repo.setServerMuteDuration('s-1', 60);

      expect(settings.levels['s-1'], 'none');
      expect(settings.quietEveryone, contains('s-1'));
      expect(settings.quietRoles, isEmpty);
      expect(settings.mutedUntil['s-1'], isNotNull);
      expect(until, isNotNull);
      expect(
        adapter.requests
            .singleWhere(
              (request) => request.uri.path.endsWith('/rpc/set_notify_level'),
            )
            .body,
        <String, dynamic>{'sid': 's-1', 'cid': null, 'lvl': 'all'},
      );
      expect(
        adapter.requests
            .where(
              (request) => request.uri.path.endsWith('/rpc/set_notify_quiet'),
            )
            .map((request) => request.body),
        <Object?>[
          <String, dynamic>{'sid': 's-1', 'every': false},
          <String, dynamic>{'sid': 's-1', 'roles': true},
        ],
      );
      expect(
        adapter.requests
            .singleWhere(
              (request) => request.uri.path.endsWith('/rpc/set_server_mute'),
            )
            .body,
        <String, dynamic>{'sid': 's-1', 'mins': 60},
      );
    },
  );

  test(
    'privacy settings reuse Yapin profile and read receipt contracts',
    () async {
      final adapter = _FakeAdapter((options) async => _jsonBody(<dynamic>[]));
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: dio,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u-1',
      );
      addTearDown(repo.dispose);

      const previous = YapinPrivacySettings();
      await repo.updatePrivacySettings(
        previous: previous,
        settings: previous.copyWith(readReceiptsEnabled: false),
      );
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.path, endsWith('/read_receipts_off'));
      expect(request.uri.queryParameters['on_conflict'], 'user_id');
      expect(request.body, <String, dynamic>{'user_id': 'u-1'});
    },
  );

  test(
    'bot directory and server bot settings use Yapin bot endpoints',
    () async {
      final adapter = _FakeAdapter((options) async {
        if (options.path.endsWith('/rpc/public_bots')) {
          return _jsonBody(<dynamic>[
            <String, dynamic>{
              'id': 'bot-1',
              'name': 'Welcomerr',
              'category': 'Utility',
              'servers': 42,
            },
          ]);
        }
        if (options.path.endsWith('/rpc/bot_add_targets')) {
          return _jsonBody(<dynamic>[
            <String, dynamic>{'id': 'server-1', 'name': 'My server'},
          ]);
        }
        if (options.path.endsWith('/server_bots')) {
          return _jsonBody(<dynamic>[
            <String, dynamic>{
              'bot': 'welcome',
              'enabled': true,
              'config': <String, dynamic>{'channel_id': 'channel-1'},
            },
          ]);
        }
        return _jsonBody(<String, dynamic>{});
      });
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: dio,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u-1',
      );
      addTearDown(repo.dispose);

      final bots = await repo.fetchCommunityBots(
        query: 'welcome',
        category: 'Utility',
        sort: 'new',
        offset: 60,
      );
      final targets = await repo.fetchBotAddTargets('bot-1');
      final serverBots = await repo.fetchServerBots('server-1');
      await repo.addCommunityBot(botId: 'bot-1', serverId: 'server-1');
      await repo.setServerBot(
        'server-1',
        'welcome',
        true,
        const <String, dynamic>{'channel_id': 'channel-2'},
      );

      expect(bots.single.name, 'Welcomerr');
      expect(targets.single.name, 'My server');
      expect(serverBots.single.config['channel_id'], 'channel-1');
      final publicBots = adapter.requests.firstWhere(
        (request) => request.uri.path.endsWith('/rpc/public_bots'),
      );
      expect(publicBots.body, <String, dynamic>{
        'q': 'welcome',
        'cat': 'Utility',
        'sort': 'new',
        'lim': 60,
        'off': 60,
      });
      expect(
        adapter.requests.any(
          (request) => request.uri.path.endsWith('/rpc/bot_add_to_server'),
        ),
        isTrue,
      );
      expect(
        adapter.requests.any(
          (request) => request.uri.path.endsWith('/rpc/set_server_bot'),
        ),
        isTrue,
      );
    },
  );

  test(
    'server tag preview uses the tag_server lookup for private servers',
    () async {
      final adapter = _FakeAdapter((options) async {
        if (options.path.endsWith('/rpc/tag_server')) {
          return _jsonBody(<String, dynamic>{
            'id': 'server-private',
            'name': 'WWII',
            'owner_id': 'owner-1',
            'icon_path': 'wwii/icon.webp',
            'tag': 'WWII',
            'discoverable': false,
            'member_count': 17,
          });
        }
        return _jsonBody(<String, dynamic>{}, statusCode: 404);
      });
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: dio,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u-1',
      );
      addTearDown(repo.dispose);

      final server = await repo.fetchServerTagInfo('server-private');

      expect(server?.name, 'WWII');
      expect(server?.iconPath, 'wwii/icon.webp');
      expect(server?.discoverable, isFalse);
      expect(adapter.requests.single.uri.path, endsWith('/rpc/tag_server'));
      expect(adapter.requests.single.body, <String, dynamic>{
        'sid': 'server-private',
      });
    },
  );

  test('bootstrap unpacks bootstrap_v5 packed response and falls back on 42883/PGRST202', () async {
    final adapter = _FakeAdapter((options) async {
      if (options.path.endsWith('/rpc/bootstrap_v5')) {
        return _jsonBody(<String, dynamic>{
          'code': 'PGRST202',
          'message': 'not found',
        }, statusCode: 404);
      }
      if (options.path.endsWith('/rpc/bootstrap_v4')) {
        return _jsonBody(<String, dynamic>{
          'code': '42883',
          'message': 'function missing',
        }, statusCode: 400);
      }
      if (options.path.endsWith('/rpc/bootstrap_v3')) {
        return _jsonBody(<String, dynamic>{
          'profiles': <String, dynamic>{
            'c': <String>['id', 'username', 'display_name'],
            'r': <List<dynamic>>[
              <dynamic>['u-1', 'kari', 'Kari'],
            ],
          },
          'servers': <String, dynamic>{
            'c': <String>['id', 'name', 'owner_id'],
            'r': <List<dynamic>>[
              <dynamic>['s-1', 'Piko HQ', 'u-1'],
            ],
          },
          'channels': <dynamic>[],
          'dm_channels': <dynamic>[],
        });
      }
      return _jsonBody(<String, dynamic>{}, statusCode: 500);
    });

    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    final payload = await repo.bootstrap();
    expect(payload.profiles['u-1']?.displayName, 'Kari');
    expect(payload.servers.single.name, 'Piko HQ');
    expect(adapter.requests.map((r) => r.uri.path).toList(), <String>[
      '/rest/v1/rpc/bootstrap_v5',
      '/rest/v1/rpc/bootstrap_v4',
      '/rest/v1/rpc/bootstrap_v3',
    ]);
  });

  test(
    'community cosmetics query the signed-in directory through the final page',
    () async {
      final adapter = _FakeAdapter((options) async {
        final query = options.uri.queryParameters;
        expect(options.uri.path, '/rest/v1/community_decos');
        expect(query['status'], 'eq.approved');
        expect(query['kind'], 'eq.profile');
        final offset = int.parse(query['offset']!);
        return _jsonBody([
          for (var i = offset; i < (offset == 0 ? 200 : 201); i++)
            {'id': '$i', 'name': 'Effect $i', 'path': 'artist/r2-$i.gif'},
        ]);
      });
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: Dio()..httpClientAdapter = adapter,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u-1',
      );
      addTearDown(repo.dispose);
      final entries = await repo.fetchCommunityCosmetics(
        YapinCosmeticKind.effect,
      );
      expect(entries, hasLength(201));
      expect(entries.last.name, 'Effect 200');
      expect(entries.last.value, 'p:artist/r2-200.gif');
      expect(adapter.requests, hasLength(2));
    },
  );

  test('updateProfile uses Prefer return=minimal and explicit granted SELECT columns', () async {
    final adapter = _FakeAdapter((options) async {
      if (options.method == 'PATCH' && options.path.endsWith('/profiles')) {
        return ResponseBody.fromString('', 204);
      }
      if (options.method == 'GET' && options.path.endsWith('/profiles')) {
        return _jsonBody(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'u-1',
            'username': 'kari',
            'display_name': 'Kari Live',
            'bio': '',
          },
        ]);
      }
      return _jsonBody(<String, dynamic>{}, statusCode: 403);
    });

    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    final updated = await repo.updateProfile(
      displayName: '  Kari Live  ',
      pronouns: '   ',
      bio: '   ',
      customStatus: '',
      accentColor: 'invalid',
      accentColor2: '#112233',
      avatarPath: 'avatars/current.png',
      bannerPath: 'banners/current.webp',
      profileEffect: 'starry-night',
      avatarDeco: 'fx:neon',
      nameStyle: const YapinNameStyle(font: 'mono', color: '#AABBCC'),
      nameBanner: 'advent',
    );

    expect(updated.displayName, 'Kari Live');
    expect(adapter.requests, hasLength(2));

    final patchReq = adapter.requests[0];
    expect(patchReq.method, 'PATCH');
    expect(patchReq.uri.queryParameters['id'], 'eq.u-1');
    expect(patchReq.headers['Prefer'], 'return=minimal');
    expect(patchReq.body, <String, dynamic>{
      'display_name': 'Kari Live',
      'pronouns': null,
      'bio': '',
      'custom_status': null,
      'accent_color': null,
      'accent_color2': '#112233',
      'avatar_path': 'avatars/current.png',
      'banner_path': 'banners/current.webp',
      'profile_effect': 'starry-night',
      'avatar_deco': 'fx:neon',
      'name_style': <String, dynamic>{'f': 'mono', 'c': '#AABBCC'},
      'name_banner': 'advent',
    });

    final getReq = adapter.requests[1];
    expect(getReq.method, 'GET');
    expect(
      getReq.uri.queryParameters['select'],
      LiveYapinRepository.profileSelectColumns,
    );
    expect(getReq.uri.queryParameters['id'], 'eq.u-1');
    expect(getReq.uri.queryParameters['limit'], '1');
  });

  test('fetchProfiles queries explicit granted columns and sendPresence calls set_status_pref', () async {
    final adapter = _FakeAdapter((options) async {
      if (options.method == 'GET' && options.path.endsWith('/profiles')) {
        return _jsonBody(<Map<String, dynamic>>[
          <String, dynamic>{'id': 'u-2', 'username': 'alex'},
        ]);
      }
      if (options.path.endsWith('/rpc/set_status_pref')) {
        return _jsonBody(<String, dynamic>{});
      }
      return _jsonBody(<String, dynamic>{}, statusCode: 404);
    });

    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    final profiles = await repo.fetchProfiles(<String>['u-2', 'u-2']);
    expect(profiles.single.username, 'alex');
    expect(
      adapter.requests[0].uri.queryParameters['select'],
      LiveYapinRepository.profileSelectColumns,
    );
    expect(adapter.requests[0].uri.queryParameters['id'], 'in.(u-2)');

    repo.sendPresence('off');
    for (var i = 0; i < 10 && adapter.requests.length < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(adapter.requests[1].uri.path, '/rest/v1/rpc/set_status_pref');
    expect(adapter.requests[1].body, <String, dynamic>{'p': 'invisible'});

    repo.sendPresence('dnd');
    for (var i = 0; i < 10 && adapter.requests.length < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(adapter.requests[2].body, <String, dynamic>{'p': 'dnd'});
  });

  test(
    'fetchWhoOnline, sendHeartbeat, and fetchMyStatusPref call expected RPCs',
    () async {
      final adapter = _FakeAdapter((options) async {
        if (options.path.endsWith('/rpc/who_online')) {
          return _jsonBody(<String, dynamic>{
            'rows': <List<dynamic>>[
              <dynamic>['u-2', 'online', null],
              <dynamic>['u-3', 'dnd', null],
            ],
          });
        }
        if (options.path.endsWith('/rpc/heartbeat')) {
          return _jsonBody(<String, dynamic>{});
        }
        if (options.path.endsWith('/rpc/my_status_pref')) {
          return _jsonBody('idle');
        }
        return _jsonBody(<String, dynamic>{}, statusCode: 404);
      });

      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: dio,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u-1',
      );
      addTearDown(repo.dispose);

      final online = await repo.fetchWhoOnline(
        serverId: 's-1',
        extraIds: <String>['u-2'],
      );
      expect(online, <String, String>{'u-2': 'online', 'u-3': 'dnd'});
      await repo.sendHeartbeat('off');
      expect(adapter.requests[1].body, <String, dynamic>{
        'st': 'invisible',
        'act': null,
      });
      expect(await repo.fetchMyStatusPref(), 'idle');
    },
  );

  test('fetchEmojisByIds, fetchInviteCard, joinServerByInvite, and pressMessageButton call expected RPCs', () async {
    final adapter = _FakeAdapter((options) async {
      if (options.path.endsWith('/rpc/emojis_by_ids')) {
        return _jsonBody(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'da829044-61f2-4665-b4b6-1570bd35aee6',
            'name': 'cat',
            'path': 's1/cat.webp',
            'animated': false,
          },
        ]);
      }
      if (options.path.endsWith('/rpc/invite_card')) {
        return _jsonBody(<String, dynamic>{
          'server_id': 's-9',
          'name': 'Yapin Lounge',
          'member_count': 42,
          'online_count': 9,
          'partner': true,
        });
      }
      if (options.path.endsWith('/rpc/join_server')) {
        return _jsonBody('s-9');
      }
      if (options.path.endsWith('/rpc/press_button')) {
        return _jsonBody(<String, dynamic>{});
      }
      return _jsonBody(<String, dynamic>{}, statusCode: 404);
    });

    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    final emojis = await repo.fetchEmojisByIds(<String>[
      'da829044-61f2-4665-b4b6-1570bd35aee6',
      'da829044-61f2-4665-b4b6-1570bd35aee6',
    ]);
    expect(emojis.single.name, 'cat');
    expect(adapter.requests[0].uri.path, '/rest/v1/rpc/emojis_by_ids');
    expect(adapter.requests[0].body, <String, dynamic>{
      'ids': <String>['da829044-61f2-4665-b4b6-1570bd35aee6'],
    });

    final card = await repo.fetchInviteCard('piko123');
    expect(card?.serverId, 's-9');
    expect(card?.partner, isTrue);
    expect(adapter.requests[1].body, <String, dynamic>{
      'invite_code': 'piko123',
    });

    final joinedSid = await repo.joinServerByInvite('piko123');
    expect(joinedSid, 's-9');
    expect(adapter.requests[2].uri.path, '/rest/v1/rpc/join_server');
    expect(adapter.requests[2].body, <String, dynamic>{
      'invite_code': 'piko123',
    });

    await repo.pressMessageButton('m-1', 'btn_ok');
    expect(adapter.requests[3].uri.path, '/rest/v1/rpc/press_button');
    expect(adapter.requests[3].body, <String, dynamic>{
      'mid': 'm-1',
      'button': 'btn_ok',
    });
  });

  test('fetchServerCommands falls back to server_bot_commands and runBotCommand calls run_command', () async {
    final adapter = _FakeAdapter((options) async {
      if (options.path.endsWith('/rpc/server_command_menu')) {
        return _jsonBody(<String, dynamic>{
          'code': 'PGRST202',
          'message': 'missing',
        }, statusCode: 404);
      }
      if (options.path.endsWith('/rpc/server_bot_commands')) {
        return _jsonBody(<Map<String, dynamic>>[
          <String, dynamic>{
            'bot_id': 'b-1',
            'name': 'daily',
            'description': 'Claim daily reward',
          },
        ]);
      }
      if (options.path.endsWith('/bot_commands')) {
        return _jsonBody(<Map<String, dynamic>>[
          <String, dynamic>{
            'bot_id': 'b-1',
            'name': 'daily',
            'options': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'bonus', 'required': false},
            ],
          },
        ]);
      }
      if (options.path.endsWith('/bots')) {
        return _jsonBody(<Map<String, dynamic>>[
          <String, dynamic>{'id': 'b-1', 'avatar_path': 'bots/b1.png'},
        ]);
      }
      if (options.path.endsWith('/rpc/run_command')) {
        return _jsonBody(<String, dynamic>{});
      }
      return _jsonBody(<String, dynamic>{}, statusCode: 404);
    });

    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    final cmds = await repo.fetchServerCommands('s-1');
    expect(cmds.single.name, 'daily');
    expect(cmds.single.botAvatarPath, 'bots/b1.png');
    expect(cmds.single.options.single.name, 'bonus');

    await repo.runBotCommand(
      channelId: 'c-1',
      botId: 'b-1',
      commandName: 'daily',
      args: 'now',
    );
    final runReq = adapter.requests.last;
    expect(runReq.uri.path, '/rest/v1/rpc/run_command');
    expect(runReq.body, <String, dynamic>{
      'cid': 'c-1',
      'bid': 'b-1',
      'cmd': 'daily',
      'cmd_args': 'now',
    });
  });

  test('profileSelectColumns exposes extended granted fields and mutuals/blocks call expected endpoints', () async {
    final cols = LiveYapinRepository.profileSelectColumns.split(',');
    for (final col in <String>[
      'avatar_deco',
      'name_style',
      'plus_until',
      'plus_badge_hidden',
      'links',
      'banner_x',
      'banner_y',
      'accent_color2',
      'account_level',
    ]) {
      expect(cols, contains(col));
    }
    for (final forbidden in <String>[
      'chat_streak',
      'stripe_customer',
      'muted_until',
      'leaderboard_hidden',
    ]) {
      expect(cols, isNot(contains(forbidden)));
    }

    final adapter = _FakeAdapter((options) async {
      if (options.path.endsWith('/rpc/mutuals')) {
        return _jsonBody(<String, dynamic>{
          'friends': <String>['u-2'],
          'servers': <String>['s-1'],
        });
      }
      if (options.path.endsWith('/blocks')) {
        return ResponseBody.fromString('', 204);
      }
      return _jsonBody(<String, dynamic>{}, statusCode: 404);
    });

    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    final mutuals = await repo.fetchMutuals('u-2');
    expect(mutuals.friendIds, <String>['u-2']);
    expect(mutuals.serverIds, <String>['s-1']);

    await repo.setUserBlocked('u-2', blocked: true);
    expect(adapter.requests[1].method, 'POST');
    expect(adapter.requests[1].uri.path, '/rest/v1/blocks');
    expect(adapter.requests[1].body, <String, dynamic>{
      'blocker': 'u-1',
      'blocked': 'u-2',
    });

    await repo.setUserBlocked('u-2', blocked: false);
    expect(adapter.requests[2].method, 'DELETE');
    expect(adapter.requests[2].uri.queryParameters['blocker'], 'eq.u-1');
    expect(adapter.requests[2].uri.queryParameters['blocked'], 'eq.u-2');
  });

  test('fetchServerMembers calls server_members_slice, server_role_assignments, and roles', () async {
    final adapter = _FakeAdapter((options) async {
      if (options.path.endsWith('/rpc/server_members_slice')) {
        return _jsonBody(<Map<String, dynamic>>[
          <String, dynamic>{
            'server_id': 's-1',
            'user_id': 'u-2',
            'nickname': 'Lex',
          },
        ]);
      }
      if (options.path.endsWith('/rpc/server_role_assignments')) {
        return _jsonBody(<List<dynamic>>[
          <dynamic>['s-1', 'u-2', 'r-1'],
        ]);
      }
      if (options.path.endsWith('/roles')) {
        return _jsonBody(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'r-1',
            'server_id': 's-1',
            'name': 'Admin',
            'color': '#10B981',
            'position': 5,
          },
        ]);
      }
      if (options.path.endsWith('/rpc/find_server_members')) {
        return _jsonBody(<Map<String, dynamic>>[
          <String, dynamic>{'user_id': 'u-2'},
        ]);
      }
      return _jsonBody(<String, dynamic>{}, statusCode: 404);
    });

    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    final snap = await repo.fetchServerMembers('s-1');
    expect(snap.memberIds, <String>['u-2']);
    expect(snap.nicknames['u-2'], 'Lex');
    expect(snap.memberRoles['u-2'], <String>['r-1']);
    expect(snap.roles.single.name, 'Admin');

    final found = await repo.searchServerMembers('s-1', 'le');
    expect(found, <String>['u-2']);
  });

  test(
    'fetchServerMembers treats a successful empty roster as loaded',
    () async {
      final adapter = _FakeAdapter((options) async {
        if (options.path.endsWith('/rpc/server_members_slice')) {
          return _jsonBody(<dynamic>[]);
        }
        if (options.path.endsWith('/rpc/server_role_assignments')) {
          return _jsonBody(<dynamic>[]);
        }
        return _jsonBody(<dynamic>[]);
      });
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: dio,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u-1',
      );
      addTearDown(repo.dispose);

      final snap = await repo.fetchServerMembers('s-1');

      expect(snap.loaded, isTrue);
      expect(snap.memberIds, isEmpty);
    },
  );

  test(
    'moderation, role, and invite RPCs call expected endpoints and params',
    () async {
      final adapter = _FakeAdapter((options) async {
        return _jsonBody(<String, dynamic>{});
      });

      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: dio,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u-1',
      );
      addTearDown(repo.dispose);

      await repo.kickMember('s-1', 'u-2');
      await repo.banMember('s-1', 'u-2');
      await repo.timeoutMember('s-1', 'u-2', minutes: 10, reason: 'spam');
      await repo.removeMemberRole('s-1', 'u-2', 'r-1');
      await repo.reorderRoles('s-1', <String>['r-2', 'r-1']);
      await repo.setEveryonePerms('s-1', <String, dynamic>{
        'send_messages': true,
      });
      await repo.setVanityInvite('s-1', 'piko');

      expect(adapter.requests[0].uri.path, '/rest/v1/rpc/kick_member');
      expect(adapter.requests[0].body, <String, dynamic>{
        'sid': 's-1',
        'target': 'u-2',
      });
      expect(adapter.requests[1].uri.path, '/rest/v1/rpc/ban_member');
      expect(adapter.requests[2].uri.path, '/rest/v1/rpc/server_timeout');
      expect(adapter.requests[2].body, <String, dynamic>{
        'sid': 's-1',
        'target': 'u-2',
        'minutes': 10,
        'why': 'spam',
      });
      expect(adapter.requests[3].uri.path, '/rest/v1/rpc/drop_member_role');
      expect(adapter.requests[3].body, <String, dynamic>{
        'sid': 's-1',
        'uid': 'u-2',
        'rid': 'r-1',
      });
      expect(adapter.requests[4].uri.path, '/rest/v1/rpc/reorder_roles');
      expect(adapter.requests[4].body, <String, dynamic>{
        'sid': 's-1',
        'ids': <String>['r-2', 'r-1'],
      });
      expect(adapter.requests[5].uri.path, '/rest/v1/rpc/set_everyone_perms');
      expect(adapter.requests[6].uri.path, '/rest/v1/rpc/set_vanity_invite');
      expect(adapter.requests[6].body, <String, dynamic>{
        'sid': 's-1',
        'p_code': 'piko',
      });
    },
  );

  test(
    'media upload uses Yapin attachment path format and scans after PUT',
    () async {
      final adapter = _FakeAdapter((options) async {
        if (options.path.endsWith('/api/media/upload-url')) {
          return _jsonBody(<String, dynamic>{
            'url': 'https://storage.example/upload',
            'headers': <String, String>{'x-upload-token': 'upload-token'},
          });
        }
        if (options.path.endsWith('/api/media/scan')) {
          return _jsonBody(<String, dynamic>{'verdict': 'ok'});
        }
        if (options.path.endsWith('/upload')) {
          return ResponseBody.fromString('', 200);
        }
        return _jsonBody(<String, dynamic>{
          'error': 'unexpected ${options.method} ${options.uri}',
        }, statusCode: 404);
      });
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: dio,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u-1',
      );
      addTearDown(repo.dispose);
      final directory = await Directory.systemTemp.createTemp(
        'piko-upload-test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/voice.m4a');
      await file.writeAsBytes(<int>[1, 2, 3, 4]);

      final uploaded = await repo.uploadAndScanAttachment(
        localPath: file.path,
        name: 'voice.m4a',
        mime: 'audio/mp4',
        serverId: 's-1',
        voiceMessage: true,
      );

      expect(
        uploaded.path,
        matches(RegExp(r'^u-1/voice-\d+-[a-f0-9]{6}\.m4a$')),
      );
      expect(adapter.requests.map((request) => request.method), <String>[
        'POST',
        'PUT',
        'POST',
      ]);
      expect(adapter.requests[0].body, <String, dynamic>{
        'bucket': 'attachments',
        'path': uploaded.path,
        'type': 'audio/mp4',
        'size': 4,
        'serverId': 's-1',
      });
      expect(adapter.requests[1].headers['x-upload-token'], 'upload-token');
      expect(adapter.requests[2].body, <String, dynamic>{
        'bucket': 'attachments',
        'path': uploaded.path,
        'serverId': 's-1',
      });
    },
  );

  test('createServer uses Yapin RPCs for blank and template layouts', () async {
    final adapter = _FakeAdapter((options) async {
      if (options.path.endsWith('/rpc/create_server')) {
        return _jsonBody('server-blank');
      }
      if (options.path.endsWith('/rpc/create_server_from_layout')) {
        return _jsonBody('server-gaming');
      }
      return _jsonBody(<String, dynamic>{
        'error': 'unexpected request',
      }, statusCode: 404);
    });
    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    final blank = await repo.createServer(name: '  Blank test  ');
    final gaming = await repo.createServer(
      name: 'Gaming test',
      template: YapinServerTemplate.gaming,
    );

    expect(blank.id, 'server-blank');
    expect(blank.name, 'Blank test');
    expect(gaming.id, 'server-gaming');
    expect(adapter.requests.map((request) => request.uri.path), <String>[
      '/rest/v1/rpc/create_server',
      '/rest/v1/rpc/create_server_from_layout',
    ]);
    expect(adapter.requests.first.body, <String, dynamic>{
      'server_name': 'Blank test',
      'server_icon': null,
    });
    final layoutRequest = Map<String, dynamic>.from(
      adapter.requests.last.body as Map,
    );
    expect(layoutRequest.keys.toSet(), <String>{
      'p_layout',
      'server_name',
      'server_icon',
    });
    expect(layoutRequest['server_name'], 'Gaming test');
    final layout = Map<String, dynamic>.from(layoutRequest['p_layout'] as Map);
    expect(
      (layout['categories'] as List).map((value) => (value as Map)['name']),
      <String>['Info', 'Chat', 'Gaming', 'Voice'],
    );
    expect((layout['channels'] as List).length, 11);
    expect((layout['roles'] as List).length, 3);
  });

  test('channel access and posting use Yapin channel RPCs', () async {
    final adapter = _FakeAdapter(
      (options) async => ResponseBody.fromString('', 204),
    );
    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    await repo.updateServerChannel(
      'channel-1',
      isPrivate: true,
      allowedRoles: <String>['role-1'],
      readOnly: true,
      postRoles: <String>['role-2'],
    );

    expect(adapter.requests, hasLength(2));
    expect(adapter.requests[0].uri.path, '/rest/v1/rpc/set_channel_access');
    expect(adapter.requests[0].body, <String, dynamic>{
      'cid': 'channel-1',
      'make_private': true,
      'role_ids': <String>['role-1'],
    });
    expect(adapter.requests[1].uri.path, '/rest/v1/rpc/set_channel_posting');
    expect(adapter.requests[1].body, <String, dynamic>{
      'cid': 'channel-1',
      'make_read_only': true,
      'post_role_ids': <String>['role-2'],
      'slow': null,
    });
  });

  test('channel permission overrides use the Yapin bulk save RPC', () async {
    final adapter = _FakeAdapter(
      (options) async => ResponseBody.fromString('', 204),
    );
    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    await repo.saveChannelOverrides(
      serverId: 'server-1',
      channelId: 'channel-1',
      overrides: <YapinChannelOverride>[
        YapinChannelOverride(
          id: '',
          serverId: 'server-1',
          channelId: 'channel-1',
          roleId: null,
          allow: <String>{'view_channel'},
          deny: <String>{'send_messages'},
        ),
      ],
    );

    expect(adapter.requests, hasLength(1));
    expect(
      adapter.requests.single.uri.path,
      '/rest/v1/rpc/save_channel_overrides',
    );
    expect(adapter.requests.single.body, <String, dynamic>{
      'p_channel': 'channel-1',
      'p_category': null,
      'p_rows': <Map<String, dynamic>>[
        <String, dynamic>{
          'role_id': null,
          'allow': <String>['view_channel'],
          'deny': <String>['send_messages'],
        },
      ],
    });
  });

  test('thread creation sends Yapin create_thread arguments', () async {
    final adapter = _FakeAdapter((options) async => _jsonBody('thread-1'));
    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    final id = await repo.createThread(
      parentChannelId: 'channel-1',
      title: '  Help with Flutter  ',
      content: '  Here is the context.  ',
    );

    expect(id, 'thread-1');
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.uri.path, '/rest/v1/rpc/create_thread');
    expect(adapter.requests.single.body, <String, dynamic>{
      'p_parent': 'channel-1',
      'p_title': 'Help with Flutter',
      'p_tags': <String>[],
      'p_message': null,
      'p_content': 'Here is the context.',
    });

    await repo.createThread(
      parentChannelId: 'channel-1',
      title: 'From a message',
      content: '',
      starterMessageId: 'message-1',
    );
    expect(adapter.requests.last.body['p_message'], 'message-1');
  });
  test('forum posts use Yapin search, tags, and keyset pagination', () async {
    final adapter = _FakeAdapter(
      (options) async => _jsonBody([
        {
          'id': 'post-1',
          'name': 'Shipping a forum',
          'created_at': '2026-01-02T03:04:05Z',
          'last_message_at': '2026-01-03T03:04:05Z',
          'created_by': 'u-1',
          'tags': ['tag-1'],
          'messages': 3,
          'first': {'author_id': 'u-1', 'content': 'Hello forum'},
        },
      ]),
    );
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: Dio(BaseOptions(validateStatus: (_) => true))
          ..httpClientAdapter = adapter,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u-1',
    );
    addTearDown(repo.dispose);

    final posts = await repo.fetchForumPosts(
      'forum-1',
      sort: YapinForumSort.newest,
      query: ' hello ',
      tagIds: ['tag-1'],
    );
    expect(posts.single.title, 'Shipping a forum');
    expect(posts.single.replyCount, 2);
    expect(posts.single.firstMessage?.content, 'Hello forum');
    expect(posts.single.tagIds, ['tag-1']);

    await repo.fetchForumPosts(
      'forum-1',
      sort: YapinForumSort.newest,
      query: ' hello ',
      tagIds: ['tag-1'],
      before: posts.single,
    );
    expect(adapter.requests.last.uri.path, '/rest/v1/rpc/list_forum_posts');
    expect(adapter.requests.last.body, {
      'p_forum': 'forum-1',
      'p_sort': 'new',
      'p_tags': ['tag-1'],
      'p_q': 'hello',
      'p_following': false,
      'p_before': '2026-01-02T03:04:05.000Z',
      'p_before_id': 'post-1',
      'p_limit': 25,
    });
  });
  test(
    'thread participation finds older replies without downloading messages',
    () async {
      final adapter = _FakeAdapter(
        (options) async => _jsonBody(
          options.uri.queryParameters['channel_id']?.contains('busy-thread') ==
                  true
              ? List.generate(50, (_) => {'channel_id': 'busy-thread'})
              : [
                  {'channel_id': 'older-reply'},
                ],
        ),
      );
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: Dio(BaseOptions(validateStatus: (_) => true))
            ..httpClientAdapter = adapter,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'me',
      );
      addTearDown(repo.dispose);

      final threads = await repo.fetchParticipatedThreadIds([
        'busy-thread',
        'older-reply',
        'unjoined',
      ]);
      expect(threads, {'busy-thread', 'older-reply'});
      expect(adapter.requests, hasLength(2));
      expect(adapter.requests.last.uri.path, '/rest/v1/messages');
      expect(adapter.requests.last.uri.queryParameters, {
        'select': 'channel_id',
        'author_id': 'eq.me',
        'system': 'not.is.true',
        'channel_id': 'in.(older-reply,unjoined)',
        'limit': '50',
      });
    },
  );
}
