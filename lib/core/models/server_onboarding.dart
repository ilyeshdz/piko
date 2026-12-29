/// Server onboarding configuration returned by Yapin's get_onboarding RPC.
class YapinOnboardingConfig {
  const YapinOnboardingConfig({
    this.enabled = false,
    this.required = false,
    this.defaultChannelId,
    this.questions = const <YapinOnboardingQuestion>[],
  });

  final bool enabled;
  final bool required;
  final String? defaultChannelId;
  final List<YapinOnboardingQuestion> questions;

  factory YapinOnboardingConfig.fromJson(Map<String, dynamic> json) {
    final rawQuestions = json['questions'];
    if (rawQuestions != null && rawQuestions is! List) {
      throw const FormatException('Invalid onboarding questions');
    }
    return YapinOnboardingConfig(
      enabled: json['enabled'] == true,
      required: json['required'] == true,
      defaultChannelId: json['default_channel_id'] as String?,
      questions: (rawQuestions as List? ?? const [])
          .map(
            (item) => YapinOnboardingQuestion.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'required': required,
    'default_channel_id': defaultChannelId,
    'questions': questions.map((question) => question.toJson()).toList(),
  };
}

class YapinOnboardingQuestion {
  const YapinOnboardingQuestion({
    required this.title,
    this.multi = false,
    this.answers = const <YapinOnboardingAnswer>[],
  });
  final String title;
  final bool multi;
  final List<YapinOnboardingAnswer> answers;
  factory YapinOnboardingQuestion.fromJson(Map<String, dynamic> json) =>
      YapinOnboardingQuestion(
        title: (json['title'] ?? '').toString(),
        multi: json['multi'] == true,
        answers: (json['answers'] as List? ?? const [])
            .map(
              (item) => YapinOnboardingAnswer.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
      );
  Map<String, dynamic> toJson() => {
    'title': title.trim(),
    'multi': multi,
    'answers': answers.map((answer) => answer.toJson()).toList(),
  };
}

class YapinOnboardingAnswer {
  const YapinOnboardingAnswer({
    required this.label,
    this.emoji,
    this.roleIds = const <String>[],
  });
  final String label;
  final String? emoji;
  final List<String> roleIds;
  factory YapinOnboardingAnswer.fromJson(Map<String, dynamic> json) =>
      YapinOnboardingAnswer(
        label: (json['label'] ?? '').toString(),
        emoji: json['emoji'] as String?,
        roleIds: (json['role_ids'] as List? ?? const [])
            .map((id) => id.toString())
            .toList(),
      );
  Map<String, dynamic> toJson() => {
    'label': label.trim(),
    'emoji': emoji?.trim().isEmpty == true ? null : emoji?.trim(),
    'role_ids': roleIds,
  };
}
