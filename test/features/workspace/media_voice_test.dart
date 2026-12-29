import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/message.dart';
import 'package:piko/core/platform/native_media_bridge.dart';
import 'package:piko/features/workspace/widgets/voice_message_player.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('encodeWaveform produces valid URL-safe unpadded base64 matching Yapin regex', () {
    final samples = List<double>.generate(120, (i) => (i % 10) / 10.0);
    final encoded = encodeWaveform(samples, maxBars: 36);
    expect(RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(encoded), isTrue);

    final decoded = decodeWaveform(encoded, targetBars: 36);
    expect(decoded, hasLength(36));
    expect(decoded.every((v) => v >= 0.08 && v <= 1.0), isTrue);
  });

  test('YapinMessage detects voice message clips cleanly', () {
    final msg = YapinMessage.fromJson(<String, dynamic>{
      'id': 'v-1',
      'channel_id': 'c-1',
      'author_id': 'u-1',
      'content': '',
      'created_at': '2026-12-29T07:00:00Z',
      'attachment_path': 'u-1/clip/voice.m4a',
      'attachment_name': 'voice.m4a',
      'voice_secs': 14.5,
      'voice_wave': 'AQIDBAUG',
    });
    expect(msg.isVoiceMessage, isTrue);
    expect(msg.isImageAttachment, isFalse);
  });

  testWidgets(
    'PikoVoiceMessagePlayer renders waveform, duration, and triggers play',
    (tester) async {
      final calls = <String>[];
      const channel = MethodChannel('dev.piko/media.test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            return null;
          });
      final bridge = NativeMediaBridge(channel: channel);
      addTearDown(() {
        bridge.dispose();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: Center(
              child: PikoVoiceMessagePlayer(
                messageId: 'm-voice',
                audioUrl: 'https://example.com/voice.m4a',
                durationSecs: 12,
                waveform: 'AQIDBAUGBwg',
                bridge: bridge,
              ),
            ),
          ),
        ),
      );

      expect(find.text('0:12'), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.play));
      await tester.pump();
      expect(calls, contains('playAudio'));
    },
  );
}
