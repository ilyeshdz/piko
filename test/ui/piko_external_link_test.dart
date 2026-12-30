import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/ui/piko_ui.dart';

void main() {
  testWidgets('untrusted external link can be opened and trusted', (
    tester,
  ) async {
    var approved = false;
    final trusted = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Builder(
          builder: (context) => Scaffold(
            body: PikoButton(
              label: 'Open external link',
              onPressed: () async {
                approved = await confirmPikoExternalLink(
                  context: context,
                  url: 'https://example.com/page',
                  trustedDomains: const <String>{},
                  onTrustDomain: trusted.add,
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open external link'));
    await tester.pumpAndSettle();
    expect(find.text('Leaving Piko'), findsOneWidget);
    expect(
      find.text('This link is taking you to the following website.'),
      findsOneWidget,
    );
    expect(find.text('https://example.com/page'), findsOneWidget);
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('piko-external-link-url')))
          .height,
      lessThan(42),
    );
    expect(
      find.text('Trust example.com links from now on', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(PikoExternalLinkTrustOption), findsOneWidget);
    final urlDisplay = tester.widget<SelectableText>(
      find.byType(SelectableText),
    );
    final urlSpans = (urlDisplay.textSpan as TextSpan).children!
        .whereType<TextSpan>()
        .toList();
    expect(urlSpans[0].text, 'https://');
    expect(urlSpans[1].text, 'example.com');
    expect(urlSpans[1].style?.fontWeight, FontWeight.w600);
    expect(find.text('Go Back'), findsOneWidget);
    expect(find.text('Visit Site'), findsOneWidget);

    await tester.tap(find.byType(PikoCheckbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Visit Site'));
    await tester.pumpAndSettle();

    expect(approved, isTrue);
    expect(trusted, <String>['example.com']);
  });
}
