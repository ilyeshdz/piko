import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/platform/native_browser_bridge.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/workspace/widgets/server_discovery_settings_panel.dart';
import 'package:piko/features/workspace/widgets/server_links_bar.dart';
import 'package:piko/features/workspace/widgets/server_profile_panel.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';

class _Stub extends WorkspaceController {
  _Stub(this._initial);
  final WorkspaceState _initial;
  ({bool on, String description, List<String> tags})? discovery;
  List<ServerLink>? links;
  String? profileName;
  String? linkError;

  @override
  WorkspaceState build() => _initial;

  @override
  Future<String?> saveServerDiscovery(
    String serverId, {
    required bool discoverable,
    required String description,
    required List<String> tags,
  }) async {
    discovery = (on: discoverable, description: description, tags: tags);
    state = state.copyWith(
      servers: <YapinServer>[
        state.servers.first.copyWith(
          discoverable: discoverable,
          description: description,
          tags: tags,
        ),
      ],
    );
    return null;
  }

  @override
  Future<String?> saveServerLinks(
    String serverId,
    List<ServerLink> links,
  ) async {
    if (linkError != null) return linkError;
    this.links = links;
    state = state.copyWith(
      servers: <YapinServer>[state.servers.first.copyWith(links: links)],
    );
    return null;
  }

  @override
  Future<String?> updateServerProfile(
    String serverId, {
    required String name,
    required int verificationLevel,
    required bool joinApply,
  }) async {
    profileName = name;
    state = state.copyWith(
      servers: <YapinServer>[state.servers.first.copyWith(name: name)],
    );
    return null;
  }
}

Widget _host(_Stub stub, Widget child, {NativeBrowserBridge? browserBridge}) =>
    ProviderScope(
      overrides: [
        workspaceControllerProvider.overrideWith(() => stub),
        if (browserBridge != null)
          nativeBrowserBridgeProvider.overrideWithValue(browserBridge),
      ],
      child: MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

class _FakeBrowserBridge extends NativeBrowserBridge {
  final List<String> openedUrls;

  _FakeBrowserBridge(this.openedUrls);

  @override
  Future<bool> openExternalUrl(String url) async {
    openedUrls.add(url);
    return true;
  }
}

void main() {
  WorkspaceState state({List<ServerLink> links = const <ServerLink>[]}) =>
      WorkspaceState(
        currentUserId: 'u-me',
        servers: <YapinServer>[
          YapinServer(
            id: 's-1',
            name: 'Piko HQ',
            ownerId: 'u-me',
            memberCount: 2,
            links: links,
          ),
        ],
      );

  testWidgets('discovery settings save visibility, description and tags', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final stub = _Stub(state());
    await tester.pumpWidget(
      _host(stub, const ServerDiscoverySettingsPanel(serverId: 's-1')),
    );
    await tester.pumpAndSettle();

    // Pristine form cannot be saved.
    expect(find.byType(PikoUnsavedChangesBar), findsNothing);
    expect(find.textContaining('Listed once the server has 5'), findsOneWidget);

    final inputs = find.byType(EditableText);
    await tester.enterText(inputs.at(0), 'A cozy place');
    await tester.enterText(inputs.at(1), 'Music, art, music');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('music'), findsOneWidget);
    expect(find.text('art'), findsOneWidget);

    await tester.tap(find.widgetWithText(PikoButton, 'Save'));
    await tester.pumpAndSettle();
    expect(stub.discovery?.description, 'A cozy place');
    expect(stub.discovery?.tags, <String>['music', 'art']);
    expect(find.text('Discovery settings saved.'), findsOneWidget);
  });

  testWidgets('links can be added, validated and saved', (tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final stub = _Stub(state());
    await tester.pumpWidget(
      _host(stub, const ServerDiscoverySettingsPanel(serverId: 's-1')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(PikoButton, 'Add link'));
    await tester.pumpAndSettle();
    final linkFields = find.byType(EditableText);
    // description, tag input, label, url
    await tester.enterText(linkFields.at(2), 'Site');
    await tester.enterText(linkFields.at(3), 'piko.app');

    stub.linkError = 'Could not save links.';
    await tester.tap(find.widgetWithText(PikoButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save links.'), findsOneWidget);
    expect(find.text('Links saved.'), findsNothing);

    stub.linkError = null;
    await tester.tap(find.widgetWithText(PikoButton, 'Save'));
    await tester.pumpAndSettle();
    expect(stub.links, <ServerLink>[
      const ServerLink(label: 'Site', url: 'piko.app'),
    ]);
    expect(find.text('Links saved.'), findsOneWidget);
  });

  testWidgets('profile panel saves a renamed server', (tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final stub = _Stub(state());
    await tester.pumpWidget(
      _host(stub, const ServerProfilePanel(serverId: 's-1')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Upload icon'), findsOneWidget);
    expect(find.text('Upload banner'), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, 'Piko Prime');
    await tester.pump();
    await tester.tap(find.widgetWithText(PikoButton, 'Save changes'));
    await tester.pumpAndSettle();
    expect(stub.profileName, 'Piko Prime');
    expect(find.text('Changes saved.'), findsOneWidget);
  });

  testWidgets(
    'links bar renders one row per link and opens the link when a row is tapped',
    (tester) async {
      final bridge = _FakeBrowserBridge(<String>[]);
      final openedUrls = <String>[];
      final stub = _Stub(state());
      await tester.pumpWidget(
        _host(
          stub,
          ServerLinksBar(
            links: const <ServerLink>[
              ServerLink(label: 'Docs', url: 'https://docs.piko.app'),
              ServerLink(label: '', url: 'https://www.example.com/x'),
            ],
            onOpenLink: openedUrls.add,
          ),
          browserBridge: bridge,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Docs'), findsOneWidget);
      expect(find.text('example.com'), findsOneWidget);
      // Each link is its own row: exactly one tap target per link.
      expect(find.byType(GestureDetector), findsNWidgets(2));
      await tester.tap(find.text('Docs'));
      await tester.pump();
      expect(openedUrls, <String>['https://docs.piko.app']);
      expect(bridge.openedUrls, isEmpty);
    },
  );
}
