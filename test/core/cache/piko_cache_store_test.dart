import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/cache/piko_cache_store.dart';
import 'package:piko/core/models/profile.dart';

void main() {
  test('PikoCacheStore persists profiles, emojis, and bootstrap snapshots to disk and clears cleanly', () async {
    final tempDir = await Directory.systemTemp.createTemp('piko_cache_test_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final store = PikoCacheStore(directory: tempDir);
    await store.putProfiles(const <YapinProfile>[
      YapinProfile(
        id: 'u-1',
        username: 'kari',
        displayName: 'Kari',
        bio: 'Testing disk cache',
      ),
    ]);
    await store.putEmojiMaps(const <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'e-1',
        'name': 'cat',
        'path': 'emojis/e-1.png',
        'animated': false,
      },
    ]);
    await store.putBootstrapSnapshot('u-1', <String, dynamic>{
      'servers': <dynamic>[],
    });

    final stats = await store.getStats();
    expect(stats.profileCount, 1);
    expect(stats.emojiCount, 1);
    expect(stats.bytesOnDisk, greaterThan(0));

    // Re-open from disk to verify persistence across sessions
    final reopened = PikoCacheStore(directory: tempDir);
    final profiles = await reopened.getCachedProfiles();
    expect(profiles['u-1']?.displayName, 'Kari');
    final emojis = await reopened.getCachedEmojiMaps();
    expect(emojis['e-1']?['name'], 'cat');
    final typedEmojis = await reopened.getCachedEmojis();
    expect(typedEmojis['e-1']?.path, 'emojis/e-1.png');
    final snap = await reopened.getBootstrapSnapshot('u-1');
    expect(snap, isNotNull);

    await reopened.clearAll();
    final afterClear = await reopened.getStats();
    expect(afterClear.profileCount, 0);
    expect(afterClear.emojiCount, 0);
    expect(afterClear.bytesOnDisk, 0);
  });

  test('PikoCacheStore.inMemory operates without touching disk', () async {
    final store = PikoCacheStore.inMemory();
    await store.putProfiles(const <YapinProfile>[
      YapinProfile(id: 'u-mem', username: 'mem'),
    ]);
    final profiles = await store.getCachedProfiles();
    expect(profiles['u-mem']?.username, 'mem');
    final stats = await store.getStats();
    expect(stats.profileCount, 1);
    expect(stats.bytesOnDisk, 0);
  });

  test('PikoCacheStore caps profiles and emojis to bounded sizes', () async {
    final store = PikoCacheStore.inMemory();
    await store.putProfileMaps(
      List<Map<String, dynamic>>.generate(
        PikoCacheStore.maxCachedProfiles + 25,
        (i) => <String, dynamic>{'id': 'u-$i', 'username': 'user_$i'},
      ),
    );
    await store.putEmojiMaps(
      List<Map<String, dynamic>>.generate(
        PikoCacheStore.maxCachedEmojis + 15,
        (i) => <String, dynamic>{'id': 'e-$i', 'name': 'e$i', 'path': 'p/$i'},
      ),
    );
    final stats = await store.getStats();
    expect(stats.profileCount, PikoCacheStore.maxCachedProfiles);
    expect(stats.emojiCount, PikoCacheStore.maxCachedEmojis);
  });

  test('resolveDefaultCacheDirectory handles Windows without HOME', () {
    final winLocal = PikoCacheStore.resolveDefaultCacheDirectory(
      isMacOS: false,
      isLinux: false,
      isWindows: true,
      env: const <String, String>{
        'LOCALAPPDATA': r'C:\Users\dev\AppData\Local',
      },
    );
    expect(winLocal?.path, r'C:\Users\dev\AppData\Local\Piko\cache');

    final winFallback = PikoCacheStore.resolveDefaultCacheDirectory(
      isMacOS: false,
      isLinux: false,
      isWindows: true,
      env: const <String, String>{'USERPROFILE': r'C:\Users\dev'},
    );
    expect(winFallback?.path, r'C:\Users\dev\AppData\Local\Piko\cache');

    final macDir = PikoCacheStore.resolveDefaultCacheDirectory(
      isMacOS: true,
      isLinux: false,
      isWindows: false,
      env: const <String, String>{'HOME': '/Users/dev'},
    );
    expect(macDir?.path, '/Users/dev/Library/Application Support/Piko/cache');

    final linuxXdg = PikoCacheStore.resolveDefaultCacheDirectory(
      isMacOS: false,
      isLinux: true,
      isWindows: false,
      env: const <String, String>{
        'HOME': '/home/dev',
        'XDG_CACHE_HOME': '/tmp/xdg',
      },
    );
    expect(linuxXdg?.path, '/tmp/xdg/piko');
  });

  test(
    'concurrent putProfiles writes remain valid JSON without corruption',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('piko_cache_race_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = PikoCacheStore(directory: tempDir);
      await Future.wait(
        List<Future<void>>.generate(
          10,
          (i) => store.putProfiles(<YapinProfile>[
            YapinProfile(id: 'u-$i', username: 'user_$i'),
          ]),
        ),
      );

      final reopened = PikoCacheStore(directory: tempDir);
      final loaded = await reopened.getCachedProfiles();
      expect(loaded.length, 10);
    },
  );

  test(
    'large cache payloads (>32 KB) round-trip via background isolate and disk-backed bootstrap is not retained in RAM',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'piko_cache_large_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = PikoCacheStore(directory: tempDir);
      final profiles = List<YapinProfile>.generate(
        260,
        (i) => YapinProfile(
          id: 'u-$i',
          username: 'user_$i',
          displayName: 'User $i',
          bio: 'Bio text ${'x' * 140}',
        ),
      );
      await store.putProfiles(profiles);

      final bigBootstrap = <String, dynamic>{
        'payload': 'b' * 40000,
      };
      await store.putBootstrapSnapshot('u-big', bigBootstrap);

      final reopened = PikoCacheStore(directory: tempDir);
      final loadedProfiles = await reopened.getCachedProfiles();
      expect(loadedProfiles.length, 260);
      expect(loadedProfiles['u-259']?.displayName, 'User 259');

      final snap = await store.getBootstrapSnapshot('u-big');
      expect((snap?['payload'] as String?)?.length, 40000);

      final file = File(
        '${tempDir.path}${Platform.pathSeparator}bootstrap_u-big.json',
      );
      expect(await file.exists(), isTrue);
      await file.delete();
      expect(await store.getBootstrapSnapshot('u-big'), isNull);

      expect(store.hasInMemoryMirrors, isTrue);
      store.releaseInMemoryCache();
      expect(store.hasInMemoryMirrors, isFalse);
      final reloaded = await store.getCachedProfiles();
      expect(reloaded.length, 260);
      store.dispose();
      reopened.dispose();
    },
  );
}
