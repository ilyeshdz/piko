import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/server_onboarding.dart';
import 'package:piko/core/network/yapin_http_client.dart';
import 'package:piko/core/realtime/yapin_realtime_client.dart';
import 'package:piko/core/repositories/workspace_repository.dart';

class Adapter implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    final data = options.path.endsWith('get_onboarding')
        ? {
            'enabled': true,
            'required': false,
            'default_channel_id': 'c1',
            'questions': [
              {
                'title': 'Interests?',
                'multi': true,
                'answers': [
                  {
                    'label': 'Games',
                    'emoji': '🎮',
                    'role_ids': ['r1'],
                  },
                ],
              },
            ],
          }
        : null;
    return ResponseBody.fromString(
      jsonEncode(data),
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
  test(
    'live onboarding uses observed RPCs and preserves question data',
    () async {
      final adapter = Adapter();
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: Dio()..httpClientAdapter = adapter,
          getAccessToken: () => 'token',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u',
      );
      addTearDown(repo.dispose);
      final config = await repo.fetchServerOnboarding('s1');
      expect(config.questions.single.answers.single.roleIds, ['r1']);
      await repo.saveServerOnboarding('s1', config);
      expect(adapter.calls.first.data, {'sid': 's1'});
      expect(adapter.calls.last.path, endsWith('/rpc/save_onboarding'));
      expect(adapter.calls.last.data, {'sid': 's1', 'cfg': config.toJson()});
    },
  );
  test('demo persists a separate configuration per server', () async {
    final repo = DemoWorkspaceRepository(simulateReplies: false);
    addTearDown(repo.dispose);
    const config = YapinOnboardingConfig(
      enabled: true,
      questions: [
        YapinOnboardingQuestion(
          title: 'Choose',
          answers: [
            YapinOnboardingAnswer(label: 'Games', roleIds: ['r1']),
          ],
        ),
      ],
    );
    await repo.saveServerOnboarding('s1', config);
    expect((await repo.fetchServerOnboarding('s1')).toJson(), config.toJson());
    expect((await repo.fetchServerOnboarding('s2')).enabled, isFalse);
  });
}
