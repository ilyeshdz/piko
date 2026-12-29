/// Starter layouts offered when creating a Yapin server.
///
/// The layout payload mirrors Yapin's `create_server_from_layout` RPC. Keep
/// this model free of UI and networking dependencies so both live and demo
/// repositories can consume the same template definitions.
enum YapinServerTemplate {
  blank(
    label: 'Blank',
    description: '#general and a voice channel',
    channels: <String>['general', 'voice'],
  ),
  gaming(
    label: 'Gaming',
    description: 'Squad up, share clips, find people to play with',
    channels: <String>[
      'welcome',
      'rules',
      'announcements',
      'general',
      'clips',
      'discussions',
      'looking-for-group',
      'game-news',
      'Lobby',
      'Squad 1',
      'Squad 2',
    ],
  ),
  friends(
    label: 'Friends',
    description: 'A cozy spot for your crew',
    channels: <String>[
      'general',
      'memes',
      'photos',
      'plans',
      'music',
      'Hangout',
      'Movie night',
    ],
  ),
  study(
    label: 'Study',
    description: 'Study rooms, homework help and resources',
    channels: <String>[
      'rules',
      'announcements',
      'general',
      'homework-help',
      'resources',
      'study-goals',
      'Study room 1',
      'Study room 2',
      'Quiet room',
    ],
  ),
  art(
    label: 'Art',
    description: 'Share your work, get feedback, draw together',
    channels: <String>[
      'rules',
      'announcements',
      'general',
      'showcase',
      'work-in-progress',
      'critique',
      'resources',
      'Draw together',
    ],
  ),
  roleplay(
    label: 'Roleplay',
    description: 'Characters, lore and scenes, with out of character chat',
    channels: <String>[
      'rules',
      'announcements',
      'lore',
      'characters',
      'ooc-chat',
      'discussions',
      'tavern',
      'the-wilds',
      'side-stories',
      'Voice RP',
    ],
  ),
  community(
    label: 'Community',
    description: 'For a bigger crowd: intros, events, suggestions',
    channels: <String>[
      'welcome',
      'rules',
      'announcements',
      'general',
      'introductions',
      'discussions',
      'suggestions',
      'off-topic',
      'Lounge',
      'Events',
    ],
  );

  const YapinServerTemplate({
    required this.label,
    required this.description,
    required this.channels,
  });

  final String label;
  final String description;
  final List<String> channels;

  String get categoryName => switch (this) {
    blank => 'General',
    gaming => 'Gaming',
    friends => 'Hangout',
    study => 'Study',
    art => 'Studio',
    roleplay => 'Roleplay',
    community => 'Community',
  };

  bool isVoice(String channel) => <String>{
    'voice',
    'Lobby',
    'Squad 1',
    'Squad 2',
    'Hangout',
    'Movie night',
    'Study room 1',
    'Study room 2',
    'Quiet room',
    'Draw together',
    'Voice RP',
    'Lounge',
    'Events',
  }.contains(channel);

  /// Exact `p_layout` sent to Yapin for non-blank templates.
  Map<String, dynamic>? get layoutPayload => switch (this) {
    blank => null,
    gaming => _layout(
      categories: const ['Info', 'Chat', 'Gaming', 'Voice'],
      channels: [
        _text('welcome', 0, readOnly: true, special: 'welcome'),
        _text('rules', 0, readOnly: true, special: 'rules'),
        _text('announcements', 0, readOnly: true),
        _text('general', 1),
        _text('clips', 1),
        _forum('discussions', 1),
        _text('looking-for-group', 2, slowmode: 30),
        _text('game-news', 2),
        _voice('Lobby', 3),
        _voice('Squad 1', 3),
        _voice('Squad 2', 3),
      ],
      roles: const [
        _modRole,
        {'name': 'Veteran', 'color': '#9b5cff'},
        {'name': 'Gamer', 'color': '#5c7cff'},
      ],
      pings: const [
        _announcementPing,
        {
          'name': 'Game nights',
          'emoji': '🎮',
          'blurb': 'When we play together',
        },
        {'name': 'Giveaways', 'emoji': '🎁', 'blurb': 'Free stuff, be quick'},
      ],
      welcome:
          'Welcome {user}! Grab a seat, check the rules and come say hi 🎮',
      about: 'A place to squad up, share clips and find people to play with.',
      style: const {
        'preset': 'magazine',
        'bg': 'mesh',
        'cards': 'glass',
        'font': 'display',
        'accent': '#9b5cff',
      },
      sections: const [
        'live',
        'channels',
        'about',
        'roles',
        'rules',
        'staff',
        'faq',
        'links',
      ],
    ),
    friends => _layout(
      categories: const ['Hangout', 'Voice'],
      channels: [
        _text('general', 0),
        _text('memes', 0),
        _text('photos', 0),
        _text('plans', 0),
        _text('music', 0),
        _voice('Hangout', 1),
        _voice('Movie night', 1),
      ],
      roles: const [
        {
          'name': 'Organizer',
          'color': '#ff8a00',
          'perms': {..._modPerms, 'manage_channels': true},
        },
        {'name': 'Bestie', 'color': '#ff5cc8'},
      ],
      pings: const [
        {
          'name': 'Plans',
          'emoji': '📅',
          'blurb': 'When something is happening',
        },
        {'name': 'Movie night', 'emoji': '🍿', 'blurb': 'Popcorn time'},
      ],
      welcome: '{user} is here! 🎉',
      about: 'Just us, hanging out.',
      style: const {
        'preset': 'classic',
        'bg': 'glow',
        'cards': 'filled',
        'font': 'rounded',
        'accent': '#ff8a00',
      },
      sections: const ['channels', 'live', 'about', 'roles', 'staff'],
    ),
    study => _layout(
      categories: const ['Info', 'Study', 'Voice'],
      channels: [
        _text('rules', 0, readOnly: true, special: 'rules'),
        _text('announcements', 0, readOnly: true),
        _text('general', 1),
        _forum('homework-help', 1),
        _text('resources', 1),
        _text('study-goals', 1),
        _voice('Study room 1', 2),
        _voice('Study room 2', 2),
        _voice('Quiet room', 2),
      ],
      roles: const [
        _modRole,
        {'name': 'Tutor', 'color': '#10b9a6', 'perms': _tutorPerms},
        {'name': 'Student', 'color': '#5c7cff'},
      ],
      pings: const [
        _announcementPing,
        {
          'name': 'Study sessions',
          'emoji': '📚',
          'blurb': 'When a group session starts',
        },
      ],
      welcome: 'Welcome {user}! Grab a study room and get stuff done 📚',
      about: 'Study together, ask questions, share notes.',
      style: const {
        'preset': 'spotlight',
        'bg': 'plain',
        'cards': 'outline',
        'font': 'serif',
        'accent': '#10b9a6',
      },
      sections: const [
        'about',
        'channels',
        'live',
        'rules',
        'roles',
        'staff',
        'faq',
        'links',
      ],
    ),
    art => _layout(
      categories: const ['Info', 'Studio', 'Voice'],
      channels: [
        _text('rules', 0, readOnly: true, special: 'rules'),
        _text('announcements', 0, readOnly: true),
        _text('general', 1),
        _text('showcase', 1, slowmode: 30),
        _text('work-in-progress', 1),
        _forum('critique', 1),
        _text('resources', 1),
        _voice('Draw together', 2),
      ],
      roles: const [
        _modRole,
        {'name': 'Artist', 'color': '#ff5cc8'},
      ],
      pings: const [
        _announcementPing,
        {
          'name': 'Art challenges',
          'emoji': '🎨',
          'blurb': 'New prompts and challenges',
        },
      ],
      welcome: 'Welcome {user}! Show us what you make 🎨',
      about: 'A home for artists. Share your work and cheer each other on.',
      style: const {
        'preset': 'classic',
        'bg': 'banner',
        'cards': 'glass',
        'font': 'rounded',
        'accent': '#ff5cc8',
        'hero': 'tall',
      },
      sections: const [
        'about',
        'channels',
        'links',
        'roles',
        'rules',
        'staff',
        'live',
        'faq',
      ],
    ),
    roleplay => _layout(
      categories: const ['Info', 'Out of character', 'Roleplay', 'Voice'],
      channels: [
        _text('rules', 0, readOnly: true, special: 'rules'),
        _text('announcements', 0, readOnly: true),
        _text('lore', 0, readOnly: true),
        _forum('characters', 0),
        _text('ooc-chat', 1),
        _forum('discussions', 1),
        _text('tavern', 2),
        _text('the-wilds', 2),
        _text('side-stories', 2),
        _voice('Voice RP', 3),
      ],
      roles: const [
        {'name': 'Game master', 'color': '#9b5cff', 'perms': _modPerms},
        {'name': 'Player', 'color': '#5c7cff'},
      ],
      pings: const [
        _announcementPing,
        {
          'name': 'New scenes',
          'emoji': '🎲',
          'blurb': 'When a new scene opens',
        },
      ],
      welcome: 'A traveler arrives! Welcome {user}. Read the lore, then make your character 🐉',
      about: 'Make a character and jump into the story.',
      style: const {
        'preset': 'spotlight',
        'bg': 'glow',
        'cards': 'glass',
        'font': 'serif',
        'accent': '#9b5cff',
      },
      sections: const [
        'about',
        'channels',
        'rules',
        'roles',
        'staff',
        'faq',
        'links',
      ],
    ),
    community => _layout(
      categories: const ['Info', 'Community', 'Voice'],
      channels: [
        _text('welcome', 0, readOnly: true, special: 'welcome'),
        _text('rules', 0, readOnly: true, special: 'rules'),
        _text('announcements', 0, readOnly: true),
        _text('general', 1),
        _text('introductions', 1, slowmode: 60),
        _forum('discussions', 1),
        _forum('suggestions', 1),
        _text('off-topic', 1),
        _voice('Lounge', 2),
        _voice('Events', 2),
      ],
      roles: const [
        _modRole,
        {'name': 'Helper', 'color': '#3bb54a', 'perms': _tutorPerms},
        {'name': 'Regular', 'color': '#1fa2ff'},
      ],
      pings: const [
        _announcementPing,
        {
          'name': 'Events',
          'emoji': '🎉',
          'blurb': 'Hangouts, game nights and more',
        },
        {'name': 'Polls', 'emoji': '📊', 'blurb': 'Help us decide'},
      ],
      welcome: 'Welcome to the community, {user}! Say hi in introductions 👋',
      about: 'Meet people, join events and help shape the place.',
      style: const {
        'preset': 'classic',
        'bg': 'glow',
        'cards': 'filled',
        'font': 'default',
        'accent': '#1fa2ff',
      },
      sections: const [
        'about',
        'channels',
        'live',
        'roles',
        'rules',
        'staff',
        'faq',
        'links',
      ],
    ),
  };
}

const Map<String, dynamic> _modPerms = <String, dynamic>{
  'manage_messages': true,
  'kick_members': true,
  'timeout_members': true,
  'manage_threads': true,
  'manage_nicknames': true,
  'mute_members': true,
  'move_members': true,
  'view_audit_log': true,
};
const Map<String, dynamic> _tutorPerms = <String, dynamic>{
  'manage_threads': true,
  'timeout_members': true,
};

Map<String, dynamic> _text(
  String name,
  int category, {
  bool readOnly = false,
  String? special,
  int? slowmode,
}) => <String, dynamic>{
  'kind': 'text',
  'name': name,
  'category': category,
  ..._optionalChannelFields(readOnly, special, slowmode),
};

Map<String, dynamic> _optionalChannelFields(
  bool readOnly,
  String? special,
  int? slowmode,
) {
  final fields = <String, dynamic>{};
  if (readOnly) fields['read_only'] = true;
  if (special != null) fields['special'] = special;
  if (slowmode != null) fields['slowmode'] = slowmode;
  return fields;
}

Map<String, dynamic> _forum(String name, int category) => <String, dynamic>{
  'kind': 'forum',
  'name': name,
  'category': category,
};
Map<String, dynamic> _voice(String name, int category) => <String, dynamic>{
  'kind': 'voice',
  'name': name,
  'category': category,
};
const Map<String, dynamic> _announcementPing = <String, dynamic>{
  'name': 'Announcements',
  'emoji': '📢',
  'blurb': 'Big news from the team',
};
const Map<String, dynamic> _modRole = <String, dynamic>{
  'name': 'Mod',
  'color': '#ff4d6d',
  'perms': _modPerms,
};

Map<String, dynamic> _layout({
  required List<String> categories,
  required List<Map<String, dynamic>> channels,
  required List<Map<String, dynamic>> roles,
  required List<Map<String, dynamic>> pings,
  required String welcome,
  required String about,
  required Map<String, dynamic> style,
  required List<String> sections,
}) => <String, dynamic>{
  'categories': categories
      .map((name) => <String, dynamic>{'name': name})
      .toList(),
  'channels': channels,
  'roles': roles,
  'ping_roles': pings,
  'welcome': welcome,
  'lobby': <String, dynamic>{
    'about': about,
    'style': style,
    'sections': sections
        .map((id) => <String, dynamic>{'id': id, 'on': true})
        .toList(),
  },
};
