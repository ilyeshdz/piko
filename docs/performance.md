# Piko performance audit

## In-app measurements

Settings → Advanced → Performance monitor enables a local workspace panel. It defaults off and persists on the device. Move it between the upper corners, collapse it to RAM and CPU, or copy a text snapshot. Closing it turns the setting off. Sampling stops when the workspace is hidden or unmounted. It collects no message text, account IDs, channel names or credentials.

The panel samples approximately once a second. Its own updates generate frames, so leave it off for external idle tests. CPU is the change in user plus kernel time across all Piko threads divided by actual elapsed time. One fully occupied core equals 100%. A dash means no reading. RSS includes resident shared pages and differs from macOS memory footprint. Peak RSS covers the process lifetime. The raster image cache counts retained image bytes, excluding live-only images, vector caches and native decoder buffers. Frame counts reflect batches delivered by Flutter. An idle window can deliver zero frames. Raster duration measures a rendering stage. GPU utilization, energy, helper processes and network throughput require separate instruments.

The startup reading begins at Dart entry and ends when Flutter signals first rasterization. It excludes native launch and can precede authentication, history and media readiness.

## Measurements on 1 January 2027

Apple M2, 16 GiB, macOS 27.0.1, Flutter 3.50.1, Dart 3.14.0. These are local observations. No Yap++ installation was available.

### Workspace operations

Run `flutter test --no-pub benchmark/workspace.dart -r expanded`. The harness discards three warm-up batches and reports the median of nine batches. The baseline used the merge logic from 9187b62 and called the original badge function for each server. The revised version recomputes all badges in one pass, without counting subsequent cache hits. Checksums matched. These are JIT microbenchmarks with synthetic data.

| Operation | Baseline | Revised |
| --- | ---: | ---: |
| Append to 400 messages | 35.21 µs | 2.33 µs |
| Edit row 199 of 400 | 35.49 µs | 1.47 µs |
| Count badges across 20 servers, 6,000 channels and 60 mentions | 1,223.51 µs | 114.69 µs |

### Desktop demo

Build with `flutter build macos --release --no-pub -t test/benchmark/desktop.dart` and run the executable inside the resulting app bundle from a terminal. The harness exits automatically. Rebuild with `-t lib/main.dart` before using or packaging the real client. The harness opens the workspace directly with an in-memory demo repository, preferences and cache. It bypasses login, updates and tray startup. The run below preceded the decorative animation change. Dart entry to first raster signal was 90 ms.

| Phase | CPU | End RSS | Frames | p95 build / raster |
| --- | ---: | ---: | ---: | ---: |
| Idle after five seconds of warm-up, 15 s | 0.12% | 186.1 MiB | 0 | No frames |
| 60 switches among three text channels, 9.73 s including pauses | 16.05% | 202.4 MiB | 87 | 17.31 / 5.24 ms |
| Idle after switching, 15 s | 2.35% | 205.8 MiB | 30 | 0.79 / 7.14 ms |

Peak RSS was 223.9 MiB. The last interval still had frame activity. This short run cannot establish leak freedom or hours-long stability.

### Signed-in idle test

The user selected the same account and channel in Piko and the official Yapin client. The monitor was off. Samples use macOS process CPU time deltas over 30 s and median RSS from 31 one-second observations. The Piko release process had no direct child processes. The web estimate uses the new T3 renderer identified by launch time and process tree. Its viewport was 2019 × 1262 CSS pixels. The two windows differed in focus and possibly size. Incoming events, cache temperature and visible media were uncontrolled.

Before adjusting decorative playback, Piko used 88.25% CPU and 320.6 MiB median RSS. The web renderer used 5.40% CPU and 294.5 MiB. A separate three-second native sample found repeated multi-frame decoding, GIF decompression, pixel copying and Metal rendering. The signed-in web page used still WebP variants of many avatar and server icon GIFs. The exact web preference, scope and default were unverified. Piko now defaults to hover playback for decorative imagery and name effects. Settings → Appearance → Autoplay decorative animations restores continuous playback. Reduce motion takes precedence. Message media remains independent.

After restarting the final release build, the user confirmed the same channel and monitor state. The browser reported visible and focused. The sample began about 15 seconds after Piko launched. The renderer remained alive between tests. Piko and the renderer had different warm-up times.

| Final 30-second sample | Mean CPU | CPU by 10-second interval | Median RSS | RSS range |
| --- | ---: | --- | ---: | --- |
| Piko | 1.10% | 1.7%, 0.9%, 0.7% | 271.5 MiB | 248.2–274.6 MiB |
| Yapin renderer | 6.56% | 6.1%, 6.4%, 7.2% | 241.4 MiB | 239.6–243.0 MiB |

Piko's CPU fell substantially after the playback change. A second native sample during development showed very little multi-frame decoding. Piko's final RSS exceeded the web renderer by about 30 MiB. Both processes used less memory in the second test, so the change in RSS cannot be attributed solely to the patch. The baseline already included the message and sidebar optimizations. There was no signed-in measurement of the untouched checkout.

The shared browser has other active views and shared services. Renderer-only measurements omit browser, GPU, network and utility overhead. No dedicated-browser total or clean incremental baseline was available. These results cannot establish an overall client ranking.

## Signed-in memory follow-up

Flutter’s multi-frame decoder can ignore target dimensions. Pausing playback alone left large images and codec state alive. Check the release process with `vmmap -summary PID` and use `vmmap PID` to verify the FlutterMacOS surface dimensions and format. The samples below used a 2940 × 1846 w40a surface occupying 41.5 MiB. Smaller windows were excluded. The macOS physical footprint includes memory charged to the app outside its resident address space. RSS and footprint overlap and must never be added together.

An intermediate build reduced the “owned unmapped (graphics)” category from 59.9 to 20.6 MiB. Requesting allocator pressure relief after startup and resizing still left 45.8 MiB in empty large allocations, so that native experiment was removed. Process age and memory compression matter. During the next build, the previous process dropped to 228.5 MiB RSS while its physical footprint stayed at 262.5 MiB.

After the user confirmed the same channel and maximized window, the release build of 97a4529 was sampled together with the same shared web renderer for 30 seconds. The build included pre-existing local rich message edits. CPU and RSS follow the method above. Footprint is the median of 31 one-second Darwin `proc_pid_rusage` readings of `ri_phys_footprint`. Piko had no child processes.

| Process | CPU, one core | 10 s windows | Median RSS | Median physical footprint |
| --- | ---: | --- | ---: | ---: |
| Piko | 0.33% | 1.0%, 0.0%, 0.0% | 259.1 MiB | 219.4 MiB |
| Yapin renderer | 1.47% | 2.3%, 1.0%, 1.1% | 234.4 MiB | 153.8 MiB |

Compared with the earlier Piko sample, RSS fell 4.6% from 271.5 MiB. Footprint fell about 15.7% from a 260.4 MiB snapshot. The final `vmmap` snapshot showed 219.6 MiB footprint, 23.0 MiB of owned unmapped graphics and 45.8 MiB of empty large allocations. Peak footprint barely moved from 479.7 to 478.6 MiB. The measurements show a reduction in steady graphics memory. They do not establish lower GPU utilization or a reproducible CPU improvement across workloads. The renderer excludes shared processes, and its own CPU varied substantially between runs. The 100–115 MB target remains open.

## Engineering findings and outstanding work

- Startup overlaps bootstrap and two independent disk reads. The cache returns owned maps, so merging no longer needs two additional copies. Large JSON parsing and cache serialization still run on the UI isolate.
- Real-time updates avoid copying decoded maps and sorting whole histories. Repeated presence and typing signals retain state identity. Overlapping mark-read calls coalesce while a channel stays active. Lookups and immutable list copies still scale with history length.
- Live traffic normally retains 12 channels, 400 active rows and 120 inactive rows per channel. Explicit pagination can extend the active window until switching away. Pending and failed local sends take priority over eviction. Row counts do not guarantee a byte ceiling. Message metadata is pruned with removed rows.
- Visibility, permission, participation, filter and mute inputs invalidate the relevant derived lists. Unrelated chat events reuse sidebar structure, badge counts and thread projections. The shell still observes the full workspace. Presence changes can still regroup a large member list.
- Voice access checks now skip unrelated chat events. Existing media subscription, encryption, normalization and quality settings remain intact. Calls, screen sharing and audio device changes need controlled live workloads.
- The raster keep-alive budget is 96 entries or 16 MiB, down from 32 MiB. Mounted images and native buffers can exceed it. SVG limits are unchanged. First-party GIF stills reduce decoder work. For paused GIF and WebP artwork without a still, Piko caches one fitted frame under a separate key and releases the temporary animation stream. Hover can request the original again. The existing playback setting controls this automatically. Active chat GIFs, visible video and animated profile pages can still dominate frame cost.
- Heartbeats, WebSocket pings and reconnect timers remain protocol-driven. No polling service runs for the disabled monitor.

For a competitive run, use release builds on the same machine and repeat identical workloads in alternating order. Fix display size, scaling, focus, power source, network, account, channel history, animation preferences and call participants. Measure a blank dedicated browser and then the signed-in browser with all helper processes. Report both the total and the delta, accounting for shared pages. Collect cold and warm launch to usable history, repeated switches, scroll frame percentiles, burst delivery, background idle, matched voice and video calls, energy and GPU counters, and memory over several hours. Repeat on low-end hardware before drawing hardware-wide conclusions.
