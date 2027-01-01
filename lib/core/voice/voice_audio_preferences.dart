enum VoiceProcessing { focused, direct, custom }

/// Device-local preferences. Volumes are percentages of the native audio level.
class VoiceAudioPreferences {
  const VoiceAudioPreferences({
    this.inputVolume = 100,
    this.outputVolume = 100,
    this.normalizeVoices = false,
    this.processing = VoiceProcessing.focused,
    this.noiseSuppression = true,
    this.echoCancellation = true,
    this.automaticGain = true,
    this.pushToTalk = false,
    this.playTestBack = true,
  });

  final int inputVolume;
  final int outputVolume;
  final bool normalizeVoices;
  final VoiceProcessing processing;
  final bool noiseSuppression;
  final bool echoCancellation;
  final bool automaticGain;
  final bool pushToTalk;
  final bool playTestBack;

  bool get useNoiseSuppression => switch (processing) {
    VoiceProcessing.focused => true,
    VoiceProcessing.direct => false,
    VoiceProcessing.custom => noiseSuppression,
  };

  bool get useEchoCancellation => switch (processing) {
    VoiceProcessing.focused => true,
    VoiceProcessing.direct => false,
    VoiceProcessing.custom => echoCancellation,
  };

  bool get useAutomaticGain =>
      processing != VoiceProcessing.direct && automaticGain;

  VoiceAudioPreferences copyWith({
    int? inputVolume,
    int? outputVolume,
    bool? normalizeVoices,
    VoiceProcessing? processing,
    bool? noiseSuppression,
    bool? echoCancellation,
    bool? automaticGain,
    bool? pushToTalk,
    bool? playTestBack,
  }) => VoiceAudioPreferences(
    inputVolume: (inputVolume ?? this.inputVolume).clamp(0, 200),
    outputVolume: (outputVolume ?? this.outputVolume).clamp(0, 200),
    normalizeVoices: normalizeVoices ?? this.normalizeVoices,
    processing: processing ?? this.processing,
    noiseSuppression: noiseSuppression ?? this.noiseSuppression,
    echoCancellation: echoCancellation ?? this.echoCancellation,
    automaticGain: automaticGain ?? this.automaticGain,
    pushToTalk: pushToTalk ?? this.pushToTalk,
    playTestBack: playTestBack ?? this.playTestBack,
  );

  factory VoiceAudioPreferences.fromJson(
    Map<String, dynamic> json,
  ) => const VoiceAudioPreferences().copyWith(
    inputVolume: json['inputVolume'] is int ? json['inputVolume'] as int : null,
    outputVolume: json['outputVolume'] is int
        ? json['outputVolume'] as int
        : null,
    normalizeVoices: json['normalizeVoices'] is bool
        ? json['normalizeVoices'] as bool
        : null,
    processing: VoiceProcessing.values
        .where((value) => value.name == json['processing'])
        .firstOrNull,
    noiseSuppression: json['noiseSuppression'] is bool
        ? json['noiseSuppression'] as bool
        : null,
    echoCancellation: json['echoCancellation'] is bool
        ? json['echoCancellation'] as bool
        : null,
    automaticGain: json['automaticGain'] is bool
        ? json['automaticGain'] as bool
        : null,
    pushToTalk: json['pushToTalk'] is bool ? json['pushToTalk'] as bool : null,
    playTestBack: json['playTestBack'] is bool
        ? json['playTestBack'] as bool
        : null,
  );

  Map<String, dynamic> toJson() => {
    'inputVolume': inputVolume,
    'outputVolume': outputVolume,
    'normalizeVoices': normalizeVoices,
    'processing': processing.name,
    'noiseSuppression': noiseSuppression,
    'echoCancellation': echoCancellation,
    'automaticGain': automaticGain,
    'pushToTalk': pushToTalk,
    'playTestBack': playTestBack,
  };
}
