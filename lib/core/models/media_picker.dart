/// A sticker available in the active Yapin workspace.
class YapinSticker {
  const YapinSticker({
    required this.id,
    required this.name,
    required this.path,
    this.serverId,
    this.animated = false,
  });

  final String id;
  final String name;
  final String path;
  final String? serverId;
  final bool animated;

  factory YapinSticker.fromJson(Map<String, dynamic> json) {
    return YapinSticker(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Sticker').toString(),
      path: (json['path'] ?? '').toString(),
      serverId: json['server_id'] is String
          ? json['server_id'] as String
          : null,
      animated: json['animated'] == true,
    );
  }
}

/// A GIF search result returned by Yapin's authenticated `/api/gifs` endpoint.
class YapinGif {
  const YapinGif({
    required this.id,
    required this.url,
    required this.previewUrl,
    this.title = 'GIF',
    this.slug,
    this.width,
    this.height,
  });

  final String id;
  final String url;
  final String previewUrl;
  final String title;
  final String? slug;
  final int? width;
  final int? height;

  factory YapinGif.fromJson(Map<String, dynamic> json) {
    final url = (json['url'] ?? '').toString();
    final preview = (json['lite'] ?? json['preview_url'] ?? url).toString();
    return YapinGif(
      id: (json['id'] ?? json['slug'] ?? url).toString(),
      url: url,
      previewUrl: preview,
      title: (json['title'] ?? json['name'] ?? 'GIF').toString(),
      slug: json['slug'] is String ? json['slug'] as String : null,
      width: json['width'] is num ? (json['width'] as num).toInt() : null,
      height: json['height'] is num ? (json['height'] as num).toInt() : null,
    );
  }
}
