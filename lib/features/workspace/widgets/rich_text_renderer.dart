// Message token extraction helpers used for workspace loading and cache
// hydration. Rich text rendering is exported by the shared Piko UI barrel.
export '../../../ui/piko_rich_text.dart' show PikoRichText;

final RegExp _inviteLinkRegex = RegExp(
  r'https?://(?:www\.)?yapin\.gg/invite/([A-Za-z0-9_-]+)',
  caseSensitive: false,
);

List<String> extractInviteCodes(String text) => _inviteLinkRegex
    .allMatches(text)
    .map((match) => match.group(1)!)
    .toSet()
    .toList();

List<String> extractMentionedUserIds(String text) {
  final pattern = RegExp(r'<@!?([0-9a-fA-F-]{36})>');
  return pattern
      .allMatches(text)
      .map((match) => match.group(1)!)
      .toSet()
      .toList();
}

List<String> extractCustomEmojiIds(String text) {
  final pattern = RegExp(r'<a?:[A-Za-z0-9_-]+:([0-9a-fA-F-]{36})>');
  return pattern
      .allMatches(text)
      .map((match) => match.group(1)!)
      .toSet()
      .toList();
}

List<String> extractStickerIds(String text) {
  final pattern = RegExp(r'<sticker:([0-9a-fA-F-]{36})>', caseSensitive: false);
  return pattern
      .allMatches(text)
      .map((match) => match.group(1)!)
      .toSet()
      .toList();
}
