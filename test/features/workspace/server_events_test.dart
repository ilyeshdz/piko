import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/models/server_event.dart';
import 'package:piko/features/workspace/widgets/server_events_dialog.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';

const server = YapinServer(id: 's1', name: 'Test', ownerId: 'owner');

class EventsController extends WorkspaceController {
  EventsController(this.owner);
  final bool owner;
  bool failLoad = false;
  Map<String, dynamic>? saved;
  final List<YapinServerEvent> events = [];
  @override
  WorkspaceState build() => WorkspaceState(
    currentUserId: owner ? 'owner' : 'member',
    servers: const [server],
  );
  @override
  Future<List<YapinServerEvent>> fetchServerEvents(String serverId) async {
    if (failLoad) throw StateError('offline');
    return List.of(events);
  }

  @override
  Future<YapinServerEvent> saveServerEvent(
    String serverId,
    String? eventId,
    Map<String, dynamic> data,
  ) async {
    saved = data;
    final event = YapinServerEvent.fromJson({
      ...data,
      'id': 'e1',
      'server_id': serverId,
    });
    events.add(event);
    return event;
  }
}

void main() {
  Future<void> pump(WidgetTester tester, EventsController controller) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => controller)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(body: ServerEventsDialog(server: server)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('owner creates a validated event and sees it in the list', (
    tester,
  ) async {
    final controller = EventsController(true);
    await pump(tester, controller);
    expect(find.text('No upcoming events yet.'), findsOneWidget);
    await tester.tap(find.text('Create event'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Enter a name, a valid start and end, and a location or voice channel.',
      ),
      findsOneWidget,
    );
    final title = find.byWidgetPredicate(
      (w) => w is PikoInput && w.label == 'Event name',
    );
    final location = find.byWidgetPredicate(
      (w) => w is PikoInput && w.label == 'Location',
    );
    await tester.enterText(title, 'Game night');
    await tester.ensureVisible(location);
    await tester.enterText(location, 'Online');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(controller.saved?['title'], 'Game night');
    expect(controller.saved?['location'], 'Online');
    expect(find.text('Game night'), findsOneWidget);
  });
  testWidgets('restricted member sees load error and no create action', (
    tester,
  ) async {
    final controller = EventsController(false)..failLoad = true;
    await pump(tester, controller);
    expect(find.textContaining('offline'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Create event'), findsNothing);
  });
}
