import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/bot.dart';

void main() {
  test('YapinCommunityBot parses directory fields and safe defaults', () {
    final bot = YapinCommunityBot.fromJson(<String, dynamic>{
      'id': 'bot-1',
      'name': 'Welcomerr',
      'owner_name': 'A creator',
      'description': 'Greets new members.',
      'avatar_path': 'avatars/bot.png',
      'category': 'Utility',
      'servers': '42',
      'support_invite': 'support',
    });

    expect(bot.id, 'bot-1');
    expect(bot.name, 'Welcomerr');
    expect(bot.ownerName, 'A creator');
    expect(bot.avatarPath, 'avatars/bot.png');
    expect(bot.serverCount, 42);
    expect(bot.supportInvite, 'support');

    final defaults = YapinCommunityBot.fromJson(<String, dynamic>{});
    expect(defaults.category, 'Other');
    expect(defaults.serverCount, 0);
    expect(defaults.avatarPath, isNull);
  });

  test('YapinServerBot safely reads JSON configuration', () {
    final bot = YapinServerBot.fromJson(<String, dynamic>{
      'bot': 'welcome',
      'enabled': true,
      'config': <String, dynamic>{'channel_id': 'channel-1'},
    });

    expect(bot.bot, 'welcome');
    expect(bot.enabled, isTrue);
    expect(bot.config['channel_id'], 'channel-1');
  });
}
