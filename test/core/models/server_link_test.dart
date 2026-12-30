import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/server.dart';

void main() {
  group('ServerLink.normalizeUrl', () {
    test('adds https and rejects non web addresses', () {
      expect(ServerLink.normalizeUrl('example.com/a'), 'https://example.com/a');
      expect(
        ServerLink.normalizeUrl('http://example.com'),
        'http://example.com',
      );
      expect(ServerLink.normalizeUrl('javascript:alert(1)'), isNull);
      expect(ServerLink.normalizeUrl('ftp://example.com'), isNull);
      expect(ServerLink.normalizeUrl('localhost'), isNull);
      expect(ServerLink.normalizeUrl('   '), isNull);
      expect(
        ServerLink.normalizeUrl('https://example.com/${'a' * 200}'),
        isNull,
      );
    });
  });

  test('YapinServer.fromJson parses tags, links and discovery flags', () {
    final server = YapinServer.fromJson(<String, dynamic>{
      'id': 's1',
      'name': 'S',
      'owner_id': 'u1',
      'tags': <String>['music', ' ', 'art'],
      'links': <Map<String, String>>[
        <String, String>{'label': 'YT', 'url': 'https://youtube.com'},
        <String, String>{'label': 'empty', 'url': ''},
      ],
      'join_questions': <String>['Why?'],
    });
    expect(server.tags, <String>['music', 'art']);
    expect(server.links, const <ServerLink>[
      ServerLink(label: 'YT', url: 'https://youtube.com'),
    ]);
    expect(server.joinQuestions, <String>['Why?']);
    // Yapin lists servers unless discoverable is explicitly false.
    expect(server.discoverable, isTrue);
    expect(
      YapinServer.fromJson(<String, dynamic>{
        'id': 's1',
        'name': 'S',
        'owner_id': 'u1',
        'discoverable': false,
      }).discoverable,
      isFalse,
    );
  });

  test('copyWith can clear icon and banner paths', () {
    const server = YapinServer(
      id: 's',
      name: 'S',
      ownerId: 'u',
      iconPath: 'i.png',
      bannerPath: 'b.png',
    );
    expect(server.copyWith(name: 'X').iconPath, 'i.png');
    expect(server.copyWith(iconPath: null).iconPath, isNull);
    expect(server.copyWith(bannerPath: null).bannerPath, isNull);
  });

  test('server folder serialization uses lowercase color hex', () {
    const folder = YapinServerFolder(
      id: 'fld-a',
      name: 'Projects',
      color: '#9B59B6',
      serverIds: <String>['s1', 's2'],
    );

    expect(folder.toJson()['color'], '#9b59b6');
  });
}
