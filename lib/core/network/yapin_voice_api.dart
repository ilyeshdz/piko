import 'yapin_http_client.dart';

/// Short-lived credentials for a Yapin media room.
class YapinVoiceTicket {
  const YapinVoiceTicket({
    required this.url,
    required this.token,
    required this.encrypted,
    required this.serverMuted,
    required this.usesCloudflare,
    required this.isFallback,
    this.stage,
  });

  final Uri url;
  final String token;
  final bool encrypted;
  final bool serverMuted;
  final bool usesCloudflare;
  final bool isFallback;
  final String? stage;
}

class YapinVoiceApi {
  const YapinVoiceApi(this._http);

  final YapinHttpClient _http;

  Future<YapinVoiceTicket> requestTicket(
    String channelId, {
    bool fast = false,
    bool supportsCloudflare = false,
    Uri? lostServer,
  }) async {
    final response = await _http.webApiPost(
      '/api/livekit-token',
      <String, dynamic>{
        'channelId': channelId,
        'e2ee': true,
        if (supportsCloudflare) 'cf': true,
        if (fast) 'fast': true,
        if (lostServer != null) 'lost': lostServer.toString(),
      },
    );
    final rawUrl = response['url'];
    final url = rawUrl is String ? Uri.tryParse(rawUrl) : null;
    final token = response['token'];
    if (url == null ||
        url.scheme != 'wss' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        token is! String ||
        token.trim().isEmpty) {
      throw const YapinApiException('Yapin returned an invalid voice ticket.');
    }

    return YapinVoiceTicket(
      url: url,
      token: token,
      encrypted: response['e2ee'] == true,
      serverMuted: response['voiceMuted'] == true,
      usesCloudflare: response['cf'] == true,
      isFallback: response['fallback'] == true,
      stage: response['stage'] is String ? response['stage'] as String : null,
    );
  }
}
