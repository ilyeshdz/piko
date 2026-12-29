/// Parameter definition for a Yapin bot slash command.
class YapinCommandOption {
  const YapinCommandOption({
    required this.name,
    this.description = '',
    this.type = 'string',
    this.required = false,
  });

  final String name;
  final String description;
  final String type;
  final bool required;

  factory YapinCommandOption.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] ?? '').toString().trim();
    final desc = (json['description'] ?? '').toString();
    final type = (json['type'] ?? 'string').toString();
    final required = json['required'] == true;
    return YapinCommandOption(
      name: name,
      description: desc,
      type: type,
      required: required,
    );
  }
}

/// Slash command exposed by a server bot or built into Piko.
class YapinCommand {
  const YapinCommand({
    required this.name,
    required this.description,
    required this.botName,
    this.botId = '',
    this.prefix = '/',
    this.botAvatarPath,
    this.options = const <YapinCommandOption>[],
    this.isBuiltIn = false,
  });

  final String name;
  final String description;
  final String botName;
  final String botId;
  final String prefix;
  final String? botAvatarPath;
  final List<YapinCommandOption> options;
  final bool isBuiltIn;

  bool get hasRequiredOptions => options.any((o) => o.required);

  String get groupKey => isBuiltIn ? 'built_in' : (botId.isNotEmpty ? botId : botName);

  String get botInitials {
    final words = botName
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '/';
    if (words.length == 1) {
      final w = words.first;
      return w.length >= 2 ? w.substring(0, 2).toUpperCase() : w.toUpperCase();
    }
    return '${words[0][0]}${words[1][0]}'.toUpperCase();
  }

  YapinCommand copyWith({
    String? botAvatarPath,
    List<YapinCommandOption>? options,
  }) {
    return YapinCommand(
      name: name,
      description: description,
      botName: botName,
      botId: botId,
      prefix: prefix,
      botAvatarPath: botAvatarPath ?? this.botAvatarPath,
      options: options ?? this.options,
      isBuiltIn: isBuiltIn,
    );
  }

  factory YapinCommand.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final options = <YapinCommandOption>[];
    if (rawOptions is List) {
      for (final item in rawOptions) {
        if (item is Map) {
          final parsed =
              YapinCommandOption.fromJson(Map<String, dynamic>.from(item));
          if (parsed.name.isNotEmpty) {
            options.add(parsed);
          }
        }
      }
    }
    final rawBotName = (json['bot_name'] ?? '').toString().trim();
    return YapinCommand(
      name: (json['name'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString(),
      botName: rawBotName.isEmpty ? 'Bot' : rawBotName,
      botId: (json['bot_id'] ?? '').toString(),
      prefix: (json['prefix'] ?? '/').toString().trim().isEmpty
          ? '/'
          : json['prefix'].toString().trim(),
      botAvatarPath: json['bot_avatar_path']?.toString(),
      options: options,
    );
  }
}

/// Client-side slash commands available in every text channel and DM.
const List<YapinCommand> builtInSlashCommands = <YapinCommand>[
  YapinCommand(
    name: 'shrug',
    description: 'Appends ¯\\_(ツ)_/¯ to your message',
    botName: 'Built-In',
    isBuiltIn: true,
    options: <YapinCommandOption>[
      YapinCommandOption(name: 'message', description: 'Optional text'),
    ],
  ),
  YapinCommand(
    name: 'tableflip',
    description: 'Appends (╯°□°)╯︵ ┻━┻ to your message',
    botName: 'Built-In',
    isBuiltIn: true,
    options: <YapinCommandOption>[
      YapinCommandOption(name: 'message', description: 'Optional text'),
    ],
  ),
  YapinCommand(
    name: 'unflip',
    description: 'Appends ┬─┬ノ( º _ ºノ) to your message',
    botName: 'Built-In',
    isBuiltIn: true,
    options: <YapinCommandOption>[
      YapinCommandOption(name: 'message', description: 'Optional text'),
    ],
  ),
  YapinCommand(
    name: 'timestamp',
    description: 'Inserts the current Unix timestamp',
    botName: 'Built-In',
    isBuiltIn: true,
  ),
];

/// Resolves a client-side built-in slash command to its outgoing text payload.
String? resolveBuiltInSlashCommand(String commandName, String args) {
  final trimmed = args.trim();
  switch (commandName.toLowerCase()) {
    case 'shrug':
      return trimmed.isEmpty ? r'¯\_(ツ)_/¯' : '$trimmed ¯\\_(ツ)_/¯';
    case 'tableflip':
      return trimmed.isEmpty ? '(╯°□°)╯︵ ┻━┻' : '$trimmed (╯°□°)╯︵ ┻━┻';
    case 'unflip':
      return trimmed.isEmpty ? '┬─┬ノ( º _ ºノ)' : '$trimmed ┬─┬ノ( º _ ºノ)';
    case 'timestamp':
      final epoch = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      return '<t:$epoch:F>';
    default:
      return null;
  }
}
