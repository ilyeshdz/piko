/// Starter layouts offered when creating a Yapin server.
///
/// These presets create an initial category and its channels. Discord imports
/// are a separate flow and must not be represented as a starter layout.
enum YapinServerTemplate {
  blank(
    label: 'Blank',
    description: '#general and a voice channel',
    channels: <String>['general', 'voice'],
  ),
  gaming(
    label: 'Gaming',
    description: 'Squad up, share clips, find people to play with',
    channels: <String>['general', 'looking-for-group', 'clips', 'voice'],
  ),
  friends(
    label: 'Friends',
    description: 'A cozy spot for your crew',
    channels: <String>['general', 'photos', 'voice'],
  ),
  study(
    label: 'Study',
    description: 'Study rooms, homework help and resources',
    channels: <String>['general', 'resources', 'homework', 'study-room'],
  ),
  art(
    label: 'Art',
    description: 'Share your work, get feedback, draw together',
    channels: <String>['general', 'showcase', 'feedback', 'studio'],
  ),
  roleplay(
    label: 'Roleplay',
    description: 'Characters, lore and scenes, with out of character chat',
    channels: <String>['general', 'lore', 'scenes', 'out-of-character'],
  ),
  community(
    label: 'Community',
    description: 'For a bigger crowd: intros, events, suggestions',
    channels: <String>['announcements', 'introductions', 'general', 'events'],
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
    friends => 'The group',
    study => 'Study room',
    art => 'Art studio',
    roleplay => 'Roleplay',
    community => 'Community',
  };

  bool isVoice(String channel) =>
      channel == 'voice' || channel == 'study-room' || channel == 'studio';
}
