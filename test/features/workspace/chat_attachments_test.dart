import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/platform/native_media_bridge.dart';
import 'package:piko/features/workspace/widgets/chat_pane.dart';
import 'package:piko/features/workspace/workspace_state.dart';

void main() {
  testWidgets('composer stages every file selected in one picker action', (
    tester,
  ) async {
    const channel = MethodChannel('dev.piko/media');
    final bridge = NativeMediaBridge(channel: channel);
    var allowedMultiple = false;
    final sentFiles = <String>[];
    final captions = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method != 'pickFiles') return null;
          allowedMultiple =
              (call.arguments as Map<dynamic, dynamic>)['allowMultiple'] ==
              true;
          return <Map<String, Object>>[
            <String, Object>{
              'path': '/tmp/first.png',
              'name': 'first.png',
              'size': 2048,
              'mime': 'image/png',
            },
            <String, Object>{
              'path': '/tmp/second.mp4',
              'name': 'second.mp4',
              'size': 4096,
              'mime': 'video/mp4',
            },
          ];
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      bridge.dispose();
    });

    final state = WorkspaceState(
      currentUserId: 'me',
      activeChannelId: 'dm-1',
      dmChannels: const <YapinChannel>[
        YapinChannel(id: 'dm-1', kind: 'dm', memberIds: <String>['me', 'you']),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(
          body: ChatPane(
            state: state,
            isFavorite: false,
            compactMode: false,
            showTypingIndicators: false,
            sendOnEnter: true,
            mediaBridge: bridge,
            onSendMessage: (_, {replyToId}) async {},
            onSendAttachment:
                (file, {caption = '', replyToId, onProgress}) async {
                  sentFiles.add(file.name);
                  captions.add(caption);
                },
            onEditMessage: (_, _, _) async {},
            onDeleteMessage: (_, _) async {},
            onRetryMessage: (_, _) async {},
            onDiscardMessage: (_, _) {},
            onToggleReaction: (_, _, {superReaction = false}) async {},
            onLoadOlder: () {},
            onToggleFavorite: () {},
            onToggleMembers: () {},
            onSearchChanged: (_) {},
            onDismissUnreadBanner: () {},
            onAuthorTap: (_, _) {},
            onChannelMentionTap: (_) {},
            onLinkTap: (_) {},
            onPressButton: (_, _) async {},
            onJoinInvite: (_) {},
            onRunCommand: ({
              required channelId,
              required botId,
              required commandName,
              required args,
            }) async {},
            onTyping: () {},
            onDismissNotice: () {},
            onLoadStickers: () async => const [],
            onSearchGifs: (_) async => const [],
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload files'));
    await tester.pumpAndSettle();

    expect(allowedMultiple, isTrue);
    expect(find.text('first.png'), findsOneWidget);
    expect(find.text('second.mp4'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('first.png')).dx,
      lessThan(tester.getSize(find.byType(ChatPane)).width / 2),
    );
    await tester.tap(find.bySemanticsLabel('Edit file name for first.png'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'renamed.png');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('renamed.png'), findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('second.mp4')));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(find.bySemanticsLabel('Remove second.mp4'));
    await tester.pumpAndSettle();
    expect(find.text('second.mp4'), findsNothing);

    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload files'));
    await tester.pumpAndSettle();
    expect(find.text('renamed.png'), findsOneWidget);
    expect(find.text('second.mp4'), findsOneWidget);
    final composerInput = find.byType(EditableText).last;
    await tester.tap(composerInput);
    await tester.enterText(composerInput, 'Here are both files');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(sentFiles, <String>['renamed.png', 'second.mp4']);
    expect(captions, <String>['Here are both files', '']);
  });
}
