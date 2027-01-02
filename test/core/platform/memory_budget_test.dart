import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/platform/memory_budget.dart';

void main() {
  const gib = 1024 * 1024 * 1024;

  test('forPhysicalMemoryBytes selects expected tiers', () {
    final low = PikoMemoryBudget.forPhysicalMemoryBytes(4 * gib);
    expect(low.tier, PikoMemoryTier.low);
    expect(low.imageCacheMaxEntries, 32);
    expect(low.skiaActiveMaxBytes, 8 * 1024 * 1024);
    expect(low.maxCachedChannels, 4);
    expect(low.maxRetainedServerMemberLists, 2);
    expect(low.maxRetainedProfiles, 600);

    final balanced = PikoMemoryBudget.forPhysicalMemoryBytes(8 * gib);
    expect(balanced.tier, PikoMemoryTier.balanced);
    expect(balanced.maxCachedChannels, 6);
    expect(balanced.maxRetainedProfiles, 800);

    final unknown = PikoMemoryBudget.forPhysicalMemoryBytes(null);
    expect(unknown.tier, PikoMemoryTier.balanced);

    final standard = PikoMemoryBudget.forPhysicalMemoryBytes(16 * gib);
    expect(standard.tier, PikoMemoryTier.standard);
    expect(standard.imageCacheMaxEntries, 56);
    expect(standard.skiaActiveMaxBytes, 12 * 1024 * 1024);
    expect(standard.svgMaxEntries, 80);
    expect(standard.maxRetainedProfiles, 900);
  });

  test('parseProcMeminfoTotalBytes parses MemTotal accurately', () {
    const sample = 'MemTotal:       16384000 kB\nMemFree:         1024 kB\n';
    expect(
      PikoMemoryBudget.parseProcMeminfoTotalBytes(sample),
      16384000 * 1024,
    );
    expect(PikoMemoryBudget.parseProcMeminfoTotalBytes('invalid'), isNull);
  });
}
