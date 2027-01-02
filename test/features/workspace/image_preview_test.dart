import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/config/yapin_endpoints.dart';
import 'package:piko/features/workspace/widgets/message_embeds.dart';
import 'package:piko/ui/piko_ui.dart';

void main() {
  testWidgets(
    'PikoImagePreview uses lean inline decode bounds and CDN thumbnail variant',
    (tester) async {
      const url = '${YapinEndpoints.filesCdnUrl}/attachments/ch1/photo.png';
      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(
            body: Center(
              child: PikoImagePreview(
                imageUrl: url,
                maxWidth: 440,
                maxHeight: 320,
              ),
            ),
          ),
        ),
      );

      final image = tester.widget<Image>(find.byType(Image));
      expect(image.image, isA<ResizeImage>());
      final resized = image.image as ResizeImage;
      expect(resized.width, lessThanOrEqualTo(320));
      expect(resized.height, lessThanOrEqualTo(256));
      expect(resized.imageProvider, isA<PikoFallbackNetworkImage>());
      final fallback = resized.imageProvider as PikoFallbackNetworkImage;
      expect(fallback.primaryUrl, '$url.w400.webp');
      expect(fallback.fallbackUrl, url);
    },
  );

  testWidgets('PikoImagePreview opens and dismisses lightbox cleanly', (
    tester,
  ) async {
    const url = 'https://cdn.example.com/chat/sample.png';
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: const Scaffold(
          body: Center(
            child: PikoImagePreview(
              imageUrl: url,
              maxWidth: 200,
              maxHeight: 160,
            ),
          ),
        ),
      ),
    );

    final inlineImage = tester.widget<Image>(find.byType(Image));
    final inlineResized = inlineImage.image as ResizeImage;
    expect(inlineResized.width, lessThanOrEqualTo(256));
    expect(inlineResized.height, lessThanOrEqualTo(192));

    await tester.pumpAndSettle();
    await tester.tap(find.byType(PikoImagePreview));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);

    await tester.tap(find.byType(PikoIconButton));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
