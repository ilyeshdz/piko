import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/models/server_member_profile.dart';
import 'package:piko/core/network/yapin_http_client.dart';
import 'package:piko/core/realtime/yapin_realtime_client.dart';
import 'package:piko/core/repositories/workspace_repository.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter([this.response]);

  final calls = <RequestOptions>[];
  final Object? response;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    return ResponseBody.fromString(
      jsonEncode(response),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('server profile mutations use the official RPC contracts', () async {
    final adapter = _Adapter();
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: Dio()..httpClientAdapter = adapter,
        getAccessToken: () => 'token',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u1',
    );
    addTearDown(repo.dispose);

    await repo.updateServerIdentity('s1', name: ' Piko ', iconPath: 'i.png');
    await repo.setServerDiscovery(
      's1',
      discoverable: false,
      description: 'Hello',
      tags: <String>['art'],
    );
    await repo.setServerLinks('s1', const <ServerLink>[
      ServerLink(label: 'Site', url: 'https://piko.app'),
    ]);
    await repo.setServerBanner(
      's1',
      bannerPath: 'b.png',
      x: 10,
      y: 20,
      zoom: 2,
    );
    await repo.setServerBanner('s1');
    await repo.setServerVerificationLevel('s1', 2);
    await repo.setServerJoinApply(
      's1',
      enabled: true,
      questions: <String>['Why?'],
    );
    await repo.updateMyServerProfile(
      's1',
      const YapinServerMemberProfile(
        avatarPath: 'a.png',
        avatarX: 34,
        avatarY: 72,
        avatarZoom: 1.4,
        avatarRot: 3,
        bannerPath: 'b2.png',
        bannerX: 43,
        bannerY: 61,
        bannerZoom: 1.8,
        bio: 'Server only',
        avatarDeco: 'halo',
        profileEffect: 'fx:glow',
      ),
    );

    String rpc(int i) => adapter.calls[i].path.split('/').last;
    expect(rpc(0), 'update_server');
    expect(adapter.calls[0].data, {
      'sid': 's1',
      'server_name': 'Piko',
      'server_icon': 'i.png',
    });
    expect(rpc(1), 'set_server_discovery');
    expect(adapter.calls[1].data, {
      'sid': 's1',
      'p_on': false,
      'p_description': 'Hello',
      'p_tags': ['art'],
    });
    expect(rpc(2), 'set_server_links');
    expect(adapter.calls[2].data, {
      'sid': 's1',
      'p_links': [
        {'label': 'Site', 'url': 'https://piko.app'},
      ],
    });
    expect(rpc(3), 'set_server_banner');
    expect(adapter.calls[3].data, {
      'sid': 's1',
      'p': 'b.png',
      'bx': 10.0,
      'by': 20.0,
      'bz': 2.0,
    });
    expect((adapter.calls[4].data as Map)['p'], isNull);
    expect(rpc(5), 'set_verification_level');
    expect(adapter.calls[5].data, {'sid': 's1', 'p_level': 2});
    expect(rpc(6), 'set_join_apply');
    expect(adapter.calls[6].data, {
      'sid': 's1',
      'p_on': true,
      'p_questions': ['Why?'],
    });
    expect(rpc(7), 'set_server_profile2');
    expect(adapter.calls[7].data, {
      'sid': 's1',
      's_deco': 'halo',
      's_effect': 'fx:glow',
      'a_path': 'a.png',
      'a_x': 34.0,
      'a_y': 72.0,
      'a_zoom': 1.4,
      'a_rot': 3.0,
      'b_path': 'b2.png',
      'b_x': 43.0,
      'b_y': 61.0,
      'b_zoom': 1.8,
      'new_bio': 'Server only',
    });
  });

  test('server profile compact rows preserve crop and override fields', () {
    final profile = YapinServerMemberProfile.fromServerRow(<dynamic>[
      's1',
      'u1',
      'avatar.webp',
      20,
      30,
      1.5,
      90,
      'banner.webp',
      40,
      60,
      1.2,
      'Local bio',
      'halo',
      'fx:glow',
    ]);
    expect(profile.avatarPath, 'avatar.webp');
    expect(profile.avatarX, 20);
    expect(profile.avatarZoom, 1.5);
    expect(profile.avatarRot, 90);
    expect(profile.bannerY, 60);
    expect(profile.bio, 'Local bio');
    expect(profile.avatarDeco, 'halo');
    expect(profile.profileEffect, 'fx:glow');
  });

  test('server profile fetch uses the compact official RPC row', () async {
    final adapter = _Adapter([
      [
        's1',
        'u1',
        'avatar.webp',
        21,
        34,
        1.3,
        0,
        'banner.webp',
        45,
        55,
        1.7,
        'Server bio',
        'halo',
        'fx:glow',
      ],
    ]);
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: Dio()..httpClientAdapter = adapter,
        getAccessToken: () => 'token',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u1',
    );
    addTearDown(repo.dispose);

    final profile = await repo.fetchMyServerProfile('s1');

    expect(adapter.calls.single.path.split('/').last, 'server_profiles_of');
    expect(adapter.calls.single.data, {
      'sids': ['s1'],
    });
    expect(profile?.avatarPath, 'avatar.webp');
    expect(profile?.bannerPath, 'banner.webp');
    expect(profile?.bio, 'Server bio');
    expect(profile?.profileEffect, 'fx:glow');
  });
}
