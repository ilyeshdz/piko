import 'dart:typed_data';

enum VoiceScreenShareSourceKind { screen, window }

class VoiceScreenShareSource {
  const VoiceScreenShareSource({
    required this.id,
    required this.name,
    required this.kind,
    this.appName,
    this.thumbnailBytes,
    this.appIconBytes,
    this.width,
    this.height,
    this.isMainDisplay = false,
  });

  final String id;
  final String name;
  final VoiceScreenShareSourceKind kind;
  final String? appName;
  final Uint8List? thumbnailBytes;
  final Uint8List? appIconBytes;
  final int? width;
  final int? height;
  final bool isMainDisplay;

  String? get resolutionLabel =>
      (width != null && height != null && width! > 0 && height! > 0)
      ? '$width×$height'
      : null;
}

enum VoiceScreenShareMode { detail, motion }

enum VoiceScreenShareResolution {
  r720p(label: '720p', maxWidth: 1280, maxHeight: 720),
  r1080p(label: '1080p', maxWidth: 1920, maxHeight: 1080),
  r1440p(label: '1440p', maxWidth: 2560, maxHeight: 1440),
  source(label: 'Source', maxWidth: null, maxHeight: null);

  const VoiceScreenShareResolution({
    required this.label,
    required this.maxWidth,
    required this.maxHeight,
  });

  final String label;
  final int? maxWidth;
  final int? maxHeight;

  int maxBitrateForFps(int fps) => switch (this) {
    VoiceScreenShareResolution.r720p => fps >= 60 ? 4500000 : 3000000,
    VoiceScreenShareResolution.r1080p => fps >= 60 ? 7000000 : 5000000,
    VoiceScreenShareResolution.r1440p ||
    VoiceScreenShareResolution.source => fps >= 60 ? 10000000 : 8000000,
  };
}

const List<int> voiceScreenShareFpsChoices = <int>[15, 30, 60];

int normalizeVoiceScreenShareFps(int fps) {
  if (fps <= 15) return 15;
  if (fps <= 30) return 30;
  return 60;
}

class VoiceScreenSharePreferences {
  const VoiceScreenSharePreferences({
    this.mode = VoiceScreenShareMode.detail,
    this.resolution = VoiceScreenShareResolution.r1080p,
    this.fps = 30,
  });

  final VoiceScreenShareMode mode;
  final VoiceScreenShareResolution resolution;
  final int fps;

  VoiceScreenSharePreferences copyWith({
    VoiceScreenShareMode? mode,
    VoiceScreenShareResolution? resolution,
    int? fps,
  }) => VoiceScreenSharePreferences(
    mode: mode ?? this.mode,
    resolution: resolution ?? this.resolution,
    fps: fps == null ? this.fps : normalizeVoiceScreenShareFps(fps),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'mode': mode.name,
    'resolution': resolution.name,
    'fps': normalizeVoiceScreenShareFps(fps),
  };

  factory VoiceScreenSharePreferences.fromJson(Object? raw) {
    if (raw is! Map) return const VoiceScreenSharePreferences();
    final modeName = raw['mode'];
    final resolutionName = raw['resolution'];
    final fpsRaw = raw['fps'];
    final mode = VoiceScreenShareMode.values
        .where((value) => value.name == modeName)
        .firstOrNull;
    final resolution = VoiceScreenShareResolution.values
        .where((value) => value.name == resolutionName)
        .firstOrNull;
    final fps = fpsRaw is num ? normalizeVoiceScreenShareFps(fpsRaw.toInt()) : 30;
    return VoiceScreenSharePreferences(
      mode: mode ?? VoiceScreenShareMode.detail,
      resolution: resolution ?? VoiceScreenShareResolution.r1080p,
      fps: fps,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VoiceScreenSharePreferences &&
      other.mode == mode &&
      other.resolution == resolution &&
      other.fps == fps;

  @override
  int get hashCode => Object.hash(mode, resolution, fps);
}

class VoiceScreenShareOptions {
  const VoiceScreenShareOptions({
    this.sourceId,
    this.sourceKind,
    this.isMainDisplay = false,
    this.sourceWidth,
    this.sourceHeight,
    this.mode = VoiceScreenShareMode.detail,
    this.resolution = VoiceScreenShareResolution.r1080p,
    this.fps = 30,
  });

  final String? sourceId;
  final VoiceScreenShareSourceKind? sourceKind;
  final bool isMainDisplay;
  final int? sourceWidth;
  final int? sourceHeight;
  final VoiceScreenShareMode mode;
  final VoiceScreenShareResolution resolution;
  final int fps;

  VoiceScreenSharePreferences get preferences => VoiceScreenSharePreferences(
    mode: mode,
    resolution: resolution,
    fps: normalizeVoiceScreenShareFps(fps),
  );
}
