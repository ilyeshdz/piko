import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/repositories/workspace_repository.dart';

void main() {
  test('demo community bots and feature tool settings persist', () async {
    final repository = DemoWorkspaceRepository();
    final targets = await repository.fetchBotAddTargets('bot-1');
    expect(targets, hasLength(1));
    expect(targets.single.added, isFalse);

    await repository.addCommunityBot(
      botId: 'bot-1',
      serverId: targets.single.id,
    );
    expect((await repository.fetchBotAddTargets('bot-1')).single.added, isTrue);

    await repository.setServerBot(targets.single.id, 'welcome', true, const {
      'channel_id': 'welcome-channel',
    });
    final tools = await repository.fetchServerBots(targets.single.id);
    expect(tools.single.bot, 'welcome');
    expect(tools.single.enabled, isTrue);
    expect(tools.single.config['channel_id'], 'welcome-channel');
  });

  test('demo community bot addition respects server ownership', () async {
    final repository = DemoWorkspaceRepository();
    await expectLater(
      repository.addCommunityBot(botId: 'bot-1', serverId: 'not-managed'),
      throwsStateError,
    );
  });
}
