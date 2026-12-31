class YapinNotificationPreferences {
  const YapinNotificationPreferences({
    this.quietHoursEnabled = false,
    this.quietStartMinute = 1320,
    this.quietEndMinute = 480,
    this.timeZone = 'UTC',
    this.friendsCanReach = false,
  });

  final bool quietHoursEnabled;
  final int quietStartMinute;
  final int quietEndMinute;
  final String timeZone;
  final bool friendsCanReach;

  YapinNotificationPreferences copyWith({
    bool? quietHoursEnabled,
    int? quietStartMinute,
    int? quietEndMinute,
    String? timeZone,
    bool? friendsCanReach,
  }) => YapinNotificationPreferences(
    quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
    quietStartMinute: quietStartMinute ?? this.quietStartMinute,
    quietEndMinute: quietEndMinute ?? this.quietEndMinute,
    timeZone: timeZone ?? this.timeZone,
    friendsCanReach: friendsCanReach ?? this.friendsCanReach,
  );
}
