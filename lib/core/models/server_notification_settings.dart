/// Per-user notification choices for Yapin servers.
class ServerNotificationSettings {
  const ServerNotificationSettings({
    this.levels = const <String, String>{},
    this.quietEveryone = const <String>{},
    this.quietRoles = const <String>{},
    this.mutedUntil = const <String, DateTime>{},
  });

  final Map<String, String> levels;
  final Set<String> quietEveryone;
  final Set<String> quietRoles;
  final Map<String, DateTime> mutedUntil;
}
