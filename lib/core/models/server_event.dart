/// An event returned by Yapin's server_events_list and event_save RPCs.
class YapinServerEvent {
  const YapinServerEvent({
    required this.id,
    required this.serverId,
    required this.title,
    required this.startsAt,
    this.endsAt,
    this.description = '',
    this.location,
    this.channelId,
    this.announceChannelId,
    this.coverPath,
    this.repeat = 'none',
    this.status = 'scheduled',
    this.interestedCount = 0,
    this.interested = false,
  });

  final String id;
  final String serverId;
  final String title;
  final DateTime startsAt;
  final DateTime? endsAt;
  final String description;
  final String? location;
  final String? channelId;
  final String? announceChannelId;
  final String? coverPath;
  final String repeat;
  final String status;
  final int interestedCount;
  final bool interested;

  factory YapinServerEvent.fromJson(Map<String, dynamic> json) {
    final starts = DateTime.tryParse((json['starts_at'] ?? '').toString());
    if (starts == null) {
      throw const FormatException('Event has no valid start time');
    }
    return YapinServerEvent(
      id: (json['id'] ?? '').toString(),
      serverId: (json['server_id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      startsAt: starts.toUtc(),
      endsAt: DateTime.tryParse((json['ends_at'] ?? '').toString())?.toUtc(),
      description: (json['description'] ?? '').toString(),
      location: json['location'] as String?,
      channelId: json['channel_id'] as String?,
      announceChannelId: json['announce_channel_id'] as String?,
      coverPath: json['cover_path'] as String?,
      repeat: (json['repeat'] ?? 'none').toString(),
      status: (json['status'] ?? 'scheduled').toString(),
      interestedCount: (json['interested_count'] as num?)?.toInt() ?? 0,
      interested: json['me'] == true,
    );
  }
}
