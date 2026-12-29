import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/command.dart';
import 'package:piko/features/workspace/widgets/slash_command_menu.dart';

void main() {
  test('YapinCommand.fromJson parses metadata and options', () {
    final cmd = YapinCommand.fromJson(<String, dynamic>{
      'bot_name': 'Battles Game',
      'bot_id': 'bot-1',
      'name': 'fight',
      'description': 'Start a duel',
      'prefix': '/',
      'options': <Map<String, dynamic>>[
        <String, dynamic>{'name': 'target', 'required': true, 'type': 'user'},
        <String, dynamic>{
          'name': 'stakes',
          'required': false,
          'type': 'integer',
        },
      ],
    });
    expect(cmd.botName, 'Battles Game');
    expect(cmd.botInitials, 'BG');
    expect(cmd.hasRequiredOptions, isTrue);
    expect(cmd.options, hasLength(2));
  });

  test('resolveBuiltInSlashCommand transforms built-in commands', () {
    expect(resolveBuiltInSlashCommand('shrug', ''), r'¯\_(ツ)_/¯');
    expect(
      resolveBuiltInSlashCommand('shrug', 'oh well'),
      r'oh well ¯\_(ツ)_/¯',
    );
    expect(resolveBuiltInSlashCommand('tableflip', ''), '(╯°□°)╯︵ ┻━┻');
    expect(resolveBuiltInSlashCommand('unflip', 'calm'), 'calm ┬─┬ノ( º _ ºノ)');
    expect(
      resolveBuiltInSlashCommand('timestamp', ''),
      matches(RegExp(r'^<t:\d+:F>$')),
    );
    expect(resolveBuiltInSlashCommand('unknown', ''), isNull);
  });

  testWidgets('SlashCommandMenu filters by left rail and picks command', (
    tester,
  ) async {
    const serverCmds = <YapinCommand>[
      YapinCommand(
        name: 'fight',
        description: 'Duel a member',
        botName: 'Battles Game',
        botId: 'bot-battles',
        options: <YapinCommandOption>[
          YapinCommandOption(name: 'target', required: true),
        ],
      ),
      YapinCommand(
        name: 'daily',
        description: 'Claim daily',
        botName: 'Battles Game',
        botId: 'bot-battles',
      ),
    ];
    final all = <YapinCommand>[...builtInSlashCommands, ...serverCmds];
    String? pickedFilter;
    YapinCommand? pickedCmd;

    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 640,
              child: SlashCommandMenu(
                allCommands: all,
                filteredCommands: all,
                selectedFilterKey: kSlashFilterAll,
                selectedIndex: 0,
                onSelectFilter: (key) => pickedFilter = key,
                onHoverIndex: (_) {},
                onPickCommand: (cmd) => pickedCmd = cmd,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('BUILT-IN'), findsOneWidget);
    expect(find.text('BATTLES GAME'), findsOneWidget);
    expect(find.text('/fight'), findsOneWidget);
    expect(find.text('target'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('slash-filter-built-in')),
    );
    expect(pickedFilter, kSlashFilterBuiltIn);

    await tester.ensureVisible(find.text('/daily'));
    await tester.pump();
    await tester.tap(find.text('/daily'));
    expect(pickedCmd?.name, 'daily');
    expect(pickedCmd?.botId, 'bot-battles');
  });
}
