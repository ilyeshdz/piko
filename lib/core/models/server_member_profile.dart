/// A member's optional profile overrides for one server.
///
/// Null values inherit the corresponding value from the member's main profile.
class YapinServerMemberProfile {
  const YapinServerMemberProfile({
    this.avatarPath,
    this.avatarX = 50,
    this.avatarY = 50,
    this.avatarZoom = 1,
    this.avatarRot = 0,
    this.bannerPath,
    this.bannerX = 50,
    this.bannerY = 50,
    this.bannerZoom = 1,
    this.bio,
    this.avatarDeco,
    this.profileEffect,
  });

  final String? avatarPath;
  final double avatarX;
  final double avatarY;
  final double avatarZoom;
  final double avatarRot;
  final String? bannerPath;
  final double bannerX;
  final double bannerY;
  final double bannerZoom;
  final String? bio;
  final String? avatarDeco;
  final String? profileEffect;

  factory YapinServerMemberProfile.fromJson(Map<String, dynamic> json) =>
      YapinServerMemberProfile(
        avatarPath: json['avatar_path'] as String?,
        avatarX: _number(json['avatar_x'], 50),
        avatarY: _number(json['avatar_y'], 50),
        avatarZoom: _number(json['avatar_zoom'], 1),
        avatarRot: _number(json['avatar_rot'], 0),
        bannerPath: json['banner_path'] as String?,
        bannerX: _number(json['banner_x'], 50),
        bannerY: _number(json['banner_y'], 50),
        bannerZoom: _number(json['banner_zoom'], 1),
        bio: json['bio'] as String?,
        avatarDeco: json['avatar_deco'] as String?,
        profileEffect: json['profile_effect'] as String?,
      );

  factory YapinServerMemberProfile.fromServerRow(List<dynamic> row) =>
      YapinServerMemberProfile(
        avatarPath: row.length > 2 ? row[2] as String? : null,
        avatarX: _number(row.length > 3 ? row[3] : null, 50),
        avatarY: _number(row.length > 4 ? row[4] : null, 50),
        avatarZoom: _number(row.length > 5 ? row[5] : null, 1),
        avatarRot: _number(row.length > 6 ? row[6] : null, 0),
        bannerPath: row.length > 7 ? row[7] as String? : null,
        bannerX: _number(row.length > 8 ? row[8] : null, 50),
        bannerY: _number(row.length > 9 ? row[9] : null, 50),
        bannerZoom: _number(row.length > 10 ? row[10] : null, 1),
        bio: row.length > 11 ? row[11] as String? : null,
        avatarDeco: row.length > 12 ? row[12] as String? : null,
        profileEffect: row.length > 13 ? row[13] as String? : null,
      );

  static double _number(Object? value, double fallback) =>
      value is num ? value.toDouble() : fallback;
}
