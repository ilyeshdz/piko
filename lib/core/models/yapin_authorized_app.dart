class YapinAuthorizedApp {
  const YapinAuthorizedApp({
    required this.appId,
    required this.name,
    required this.ownerUsername,
    required this.scopes,
    required this.firstAt,
    required this.lastAt,
    this.iconPath,
  });

  final String appId;
  final String name;
  final String? ownerUsername;
  final List<String> scopes;
  final DateTime? firstAt;
  final DateTime? lastAt;
  final String? iconPath;

  factory YapinAuthorizedApp.fromJson(Map<String, dynamic> json) {
    DateTime? date(dynamic value) => DateTime.tryParse(value?.toString() ?? '');
    return YapinAuthorizedApp(
      appId: json['app_id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unknown app',
      ownerUsername: json['owner_username']?.toString(),
      scopes:
          (json['scope'] as List?)
              ?.map((value) => value.toString())
              .toList(growable: false) ??
          const <String>[],
      firstAt: date(json['first_at']),
      lastAt: date(json['last_at']),
      iconPath: json['icon_path']?.toString(),
    );
  }
}
