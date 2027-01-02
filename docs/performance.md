# Piko performance audit

Comprehensive Phase 1 and Phase 2 performance engineering audit for Piko on macOS. All binary memory values use **MiB** (`2²⁰` bytes); decimal sizes (bundle files, Dart VM heap class totals reported by the VM service, target budgets stated in MB) use **MB** (`10⁶` bytes). Resident set size (**RSS**) includes shared clean pages and overlaps macOS physical footprint (`ri_phys_footprint`) — **never add RSS and physical footprint together**.

## Test environment

- Hardware: Apple M2 (`Mac14,2`), 8 cores, 16 GiB RAM
- OS: macOS 27.0.1 (`26A434`)
- Toolchain: Flutter 3.50.1 (`ae9b586f34`), Dart 3.14.0, Xcode 27 / Swift 6.4
- Displays: built-in Liquid Retina (`2940×1846` maximized `FlutterMacOS` surface) and external `1920×1080 @ 60 Hz` (`1920×1050` maximized)
- Availability: no Yap++ installation was available; physical low-end Windows/Linux machines (2–4 GB RAM) were unavailable.

## In-app performance monitor

**Settings → Advanced → Performance monitor** enables a local overlay panel inside the workspace. It defaults off and persists on the device. Move it between the upper corners, collapse it to RAM and CPU, or copy a text snapshot. Closing it disables the setting, and sampling stops when the workspace is hidden or unmounted. It collects no message text, account IDs, channel names, or credentials.

The panel samples roughly once per second (leave it off for external idle tests because its own updates render frames):

- **RAM · resident**: `ProcessInfo.currentRss` (includes clean shared pages).
- **RAM · footprint** *(macOS only)*: Darwin `proc_pid_rusage(RUSAGE_INFO_V2)` `ri_phys_footprint` via `dev.piko/window` (`processFootprintBytes`); omitted when unsupported (Windows, Linux, tests).
- **Peak RAM**: `ProcessInfo.maxRss` across process lifetime.
- **CPU · one core = 100%**: delta of user + kernel time across all Piko threads divided by elapsed wall time.
- **Frame timings**: frame count, mean build ms, mean raster ms, and slowest build or raster stage.
- **Image cache / live images**: Flutter raster keep-alive bytes (excludes live-only images, SVG cache, and native decoder buffers).
- **Workspace & connection status**: cached message/channel counts, profile count, realtime connection state, active voice phase, and camera/screen-share counts.

A dash means no reading. GPU utilization, energy impact, and helper processes require separate OS tools (`ioreg`, `top`, `vmmap`).

---

## Executive summary

### Signed-in maximized Retina (`2940×1846`, matched account & channel)

User-confirmed same account, same channel, maximized Retina window, performance monitor off, pointer away from animated artwork. Each sample is 31 one-second readings (30 s window) using Darwin `proc_pid_rusage` (`ri_phys_footprint` and `ri_resident_size`) plus `ps` CPU deltas. Piko had zero child processes.

| Metric | Phase 1 initial | Phase 1 final (`c29404e`, Impeller) | **Phase 2 final (`59f9a88`, Skia Metal, PID `60929`)** | Yapin renderer alone (PID `35611`) |
| --- | ---: | ---: | ---: | ---: |
| Idle CPU (30 s, 1 core = 100%) | 88.25% | 0.33% | **1.17%** (`[2.4, 0.1, 1.0]`) | 7.92% (`[8.3, 8.0, 7.5]`) |
| `top` snapshot CPU / POWER | — | — | **0.0% / 0.0** | 8.6% / 8.7 |
| Median RSS | 320.6 MiB | 259.1 MiB | **230.6 MiB** (`230.0–231.3`) | 299.3 MiB (`297.9–310.1`) |
| Median physical footprint | 260.4 MiB *(snap)* | 219.4 MiB | **184.3 MiB** (`183.7–259.9`) | 189.8 MiB (`185.5–209.1`) |
| Peak physical footprint | 479.7 MiB | 478.6 MiB | **284.7 MiB** | 217.3 MiB *(renderer only)* |
| Retina `IOSurface` | 41.5 MiB (`w40a`) | 41.5 MiB (`w40a`) | **20.7 MiB (`BGRA`, 1 buffer)** | shared GPU process |
| `Malloc Large (empty)` | 45.8 MiB | 45.8 MiB | **9.0 MiB** (2 regions) | — |
| `IOAccelerator (graphics)` virt / res | — | 151.1 MiB / 7.1 MiB | **10.1 MiB / 1.6 MiB** | shared GPU process |
| `owned unmapped (graphics)` | 59.9 MiB | 23.0 MiB | **30.1 MiB** | shared GPU process |

**Key comparisons (`59f9a88`):**

- vs **Phase 1 initial**: **-98.7% CPU**, **-28.1% (-90.0 MiB) RSS**, **-29.2% (-76.1 MiB) footprint**, **-40.6% (-195.0 MiB) peak footprint**.
- vs **Phase 1 final (`c29404e`)**: **-11.0% (-28.5 MiB) RSS**, **-16.0% (-35.1 MiB) footprint**, **-40.5% (-193.9 MiB) peak footprint**, **-50.1% `IOSurface`**, **-80.3% `Malloc Large (empty)`**, **-93.3% virtual / -77.5% resident `IOAccelerator`**.
- vs **Yapin web renderer alone (excluding shared Electron main/GPU/network processes)**: **-85.2% CPU**, **-22.9% (-68.7 MiB) RSS**, **-2.9% (-5.5 MiB) physical footprint**, **0.0 vs 8.7 `top` POWER score**. Peak footprint was higher than the renderer alone (284.7 vs 217.3 MiB) because the renderer excludes GPU/network process allocations.

Note on Phase 1 aging: in the earlier Impeller run, process PID `43680` dropped to 161–167 MiB footprint (213.6 MiB RSS) after 6–10 minutes of idle once macOS reclaimed empty `Malloc Large` regions. Phase 2 PID `60929` was sampled ~90 s after launch, before extended idle reclaim.

### Signed-in minimized (`Cmd+M`, PID `60929`, 15 s)

- CPU: **0.07%**, `top` CPU/POWER: **0.1% / 0.1**.
- Active malloc allocated dropped **56.6 → 48.0 MiB (-8.6 MiB)** after `PikoImageCache.trimBackgroundCaches()` ran; Dart `Untagged` dropped **34.3 → 32.8 MiB**.
- Total footprint rose temporarily from **184.2 → 208.3 MiB** (**240.0 MiB** RSS) because macOS Dock's live minimized preview added a **20.7 MiB dirty `owned unmapped` bitmap** (`owned unmapped`: `7.0 MiB` clean → `22.5 MiB` / `20.7 MiB` dirty) while `FlutterMacOS` retained its non-purgeable (`PURGE=N`) **20.7 MiB** `IOSurface`, and `Malloc Large (empty)` rose from **9.0 → 13.5 MiB**.
- Using `Cmd+H` (hide) or minimizing to tray avoids the Dock preview bitmap; releasing the `IOSurface` itself while minimized/occluded requires an upstream Flutter macOS embedder change.

### Demo release progression (`1280×800`, 3× unobstructed runs)

Alternate entry point (`test/benchmark/desktop.dart`) with in-memory demo repository, cache, and preferences. Bypasses login, updater, and tray startup.

| Metric | Stage 1 Impeller (med of 3) | Stage 1 Skia warm (2 runs) | Stage 2 Skia (`1d07790`, 3 runs) | **Stage 3 final (`59f9a88`, 3 runs)** |
| --- | ---: | ---: | ---: | ---: |
| First raster (warm / cold) | 64 ms (`57–73`) | 59 / 59 ms (cold 544 ms) | 58–60 ms (cold 410 ms) | **60–61 ms** (run 1: 87 ms) |
| Idle footprint (`t=12s`) | 148.3 MiB | 74.55 / 74.56 MiB | 73.55–73.74 MiB | **73.3–73.7 MiB** (`-50.3%`) |
| Idle peak footprint (`t=12s`) | 195.8 MiB | 81.0 / 81.1 MiB | 81.0–86.1 MiB | **81.0–82.9 MiB** (`-58.6%`) |
| Post-switch footprint (`t=38s`) | 149.0 MiB | 94.50 / 93.64 MiB | 93.89–95.69 MiB | **95.8–97.1 MiB** (`-34.8%`) |
| Post-switch peak footprint | 235.3 MiB | 110.6 / 110.2 MiB | 110.7–114.2 MiB | **101.8–108.5 MiB** (`-56.7%`) |
| Idle RSS | 162.6 MiB | 138.0 / 137.9 MiB | 133.2–136.8 MiB | **132.1–133.0 MiB** |
| Post-switch RSS | 178.7 MiB | 149.6 / 148.7 MiB | 148.7–149.4 MiB | **149.8–152.0 MiB** |
| Idle CPU (15 s) / frames | 0.08% / 0 | 0.09% / 0 | 0.07–0.08% / 0 | **0.03–0.04% / 0** |
| 60 switches CPU / p95 b/r ms | 18.27% / 16.55/5.60 | 15.75% / 15.97/4.79 | 11.05–16.36% / 14.03/2.99–16.45/4.46 | **14.42–14.67% / 14.24/3.64–15.34/3.10** |
| Post-switch idle CPU / frames | 2.64% / — | 1.30–1.41% | 1.17–1.41% / 28–30 | **1.13–1.32% / 28–29** |
| `Malloc Large (empty)` | 20.0 MiB | 4.0 MiB | 4.0 MiB | **0 B** *(absent from `vmmap`)* |
| `IOAccelerator` virt / res | 72–80 / 19–48 MiB | 4.7–5.9 / 4.6 MiB | 4.7–7.2 / 1.7–4.8 MiB | **4.6–4.8 / 1.7–4.6 MiB** |
| `owned unmapped (graphics)` | 22.5 MiB | 13.5–14.6 MiB | 13.5–14.6 MiB | **13.5 MiB idle / 14.6–15.4 MiB post** |

Stage 1 anomaly: the very first cold Skia run (`skia_1`) took 544 ms to first raster and 384.65 s for 60 switches (with 43 idle frames, ~0.43% CPU). All seven subsequent Skia runs (Stage 1 verify 1–2, Stage 2 ×3, Stage 3 ×3) completed cleanly in 9.3–9.9 s.

In Stage 3 `idle after switching`, 28–29 frames still ran (0.81–0.87 ms build / 4.56–5.88 ms raster) because the launched test binary stayed foreground/resumed, keeping `EditableText`'s 500 ms blinking cursor active. When unfocused (`AppLifecycleState.inactive`), `PikoInput` disables its inner `TickerMode` and stops cursor blink frames.

Note also `IOSurface` rose from `4.0 MiB` (3 regions) at idle to `8.0–11.7 MiB` (5–15 regions) post-switch (+4–7.7 MiB, likely triple-buffered swapchain surfaces still held after frames stopped).

### Progress vs engineering targets

| Target | Status | Measured |
| --- | --- | --- |
| Idle memory 100–115 MB (stretch < 100 MB) | **Met on `1280×800` demo; display-bounded on Retina** | **73.7 MiB (77.3 MB)** demo idle; **184.3 MiB (193.2 MB)** signed-in `2940×1846` Retina |
| Idle CPU < 1% (stretch < 0.3%) | **Met** | **0.03–0.04%** demo idle; **0.07%** signed-in minimized; **1.17%** signed-in focused (`0.1%` mid-window, `0.0` `top` POWER) |
| Cold startup < 2 s (stretch < 1 s) | **Met (first raster)** | **401–410 ms** cold / **60–87 ms** warm Dart-to-first-raster (excludes native launch/auth/history fetch) |
| Cached channel switch < 100 ms (stretch < 50 ms) | **Met** | **14.2–15.3 ms** p95 build, **3.1–3.8 ms** p95 raster |
| Voice call < 200 MB | Unverified | Live multi-participant call not yet benchmarked |
| Multi-hour leak freedom & low-end PCs | Partial / unverified | 120 s soak stable GC sawtooth (`91.0–100.8 MiB`); multi-hour & 2–4 GB Windows/Linux unverified |

---

## Minimal Flutter 3.50.1 desktop baseline vs Piko overhead

To separate unavoidable Flutter framework overhead from Piko's own cost, a minimal empty Flutter desktop app using the same Flutter 3.50.1 / Dart 3.14.0 release configuration was benchmarked under both Impeller and Skia Metal (`FLTEnableImpeller=false`):

| Scenario | Minimal Impeller fp (peak) | Minimal Skia Metal fp (peak) | Minimal delta |
| --- | ---: | ---: | ---: |
| `1280×800` idle | 62.9 MiB (67.0 MiB, `w40a` 8.0 MiB, ML 20.0 MiB) | **37.8 MiB** (39.4 MiB, `BGRA` 4.0 MiB, ML 0 B) | **-40.0%** |
| `1920×1050` maximized idle | 72.5 MiB (78.4 MiB, `w40a` 15.4 MiB, ML 20.0 MiB) | **42.1 MiB** (44.2 MiB, `BGRA` 7.7 MiB, ML 0 B) | **-41.9%** |
| 10× resize storm (`1000×700` ↔ `1920×1050`) | 78.9 MiB (104.2 MiB, ML 25.5 MiB) | **50.5 MiB** (58.1 MiB, ML 7.7 MiB) | **-36.0% / -44.2% peak** |
| Extrapolated `2940×1846` Retina (`BGRA` 20.7 MiB) | — | **~54.5 MiB** *(estimate)* | — |

**Piko delta above the empty Flutter floor:**

- **`1280×800` demo idle (`73.7 MiB` vs `37.8 MiB`)**: **~35.9 MiB** for full Piko UI, Riverpod state, demo workspace, SVG/emoji infrastructure, and theme/fonts.
- **Signed-in `2940×1846` Retina (`184.3 MiB` vs `~54.5 MiB` est.)**: **~129.8 MiB** for live multi-server workspace data, profiles, decoded avatars/banners/stickers, Metal textures (`owned unmapped (graphics)` 30.1 MiB), macOS ColorSync LUTs, and transient empty malloc regions.

---

## Complete memory breakdown (active vs reserved vs reclaimable vs shared)

From `vmmap -summary 60929`, `heap -s 60929`, and the Profile Dart VM service heap inspection (`test/benchmark/desktop.dart`):

| Category | Type | Signed-in `60929` (`vmmap`) | Notes |
| --- | --- | ---: | --- |
| `Malloc Small` allocated (`heap -s`: 56.6 MiB / 130,928 nodes) | Active | **56.6 MiB** | Includes macOS ColorSync `CMMParaCurveTag::MakeInvertedTRC` LUTs (`~6.7 MB` / 24 × 278 KB), decoded image/ICU/Skia/AppKit objects |
| `Malloc Large` allocated | Active | **4.5 MiB** | Single active 4,544 KB buffer |
| `Untagged` (Dart VM heap + runtime) | Active | **34.3 MiB** | Profile demo Dart VM heap: `22.85 MiB` used / `28.09 MiB` capacity (`0.14 MiB` external) |
| `owned unmapped (graphics)` | Active GPU | **30.1 MiB** | Metal textures & Skia surfaces (down from 59.9 MiB Phase 1 initial) |
| `IOSurface` (`2940×1846` `BGRA`, `PURGE=N`) | Active GPU | **20.7 MiB** | Single native Retina surface shared with `WindowServer[418]` |
| `IOAccelerator (graphics)` | Active / volatile | **1.6 MiB** dirty (`10.1 MiB` virt) | Metal command/resource pools (down from 151.1 MiB virt / 7.1 MiB dirty Impeller) |
| `Malloc Small` fragmentation + `(empty)` | Reserved / reclaimable | **19.0 MiB** frag + **1.2 MiB** empty | 26% fragmentation in `DefaultMallocZone` (`126.7M` virt / `75.6M` resident) |
| `Malloc Large (empty)` | Reserved / reclaimable | **9.0 MiB** *(0 B on `1280×800` demo)* | Dropped from 45.8 MiB (-80.3%). Re-tracing remaining 9.0–13.5 MiB on signed-in Retina requires `MallocStackLogging=lite` |
| Shared libs `__TEXT`, `mapped file` (`Apple Color Emoji` 192 MB, CoreGlyphs `Assets.car` 117 MB, `libicucore` 36 MB, CoreGlyphs private 24.8 MB) | Clean shared (RSS only) | **0 B dirty** (`430.0M` `__TEXT` + `28.1M` mapped in RSS) | Counted in macOS RSS views, **not** in `ri_phys_footprint` |

**Top Dart VM heap classes (Profile `test/benchmark/desktop.dart`, `heapUsage = 22.85 MiB`):**

1. `InstructionsSection`: 8.84 MB
2. `Code`: 5.61 MB
3. `_OneByteString`: 4.01 MB (58,712 instances)
4. `CodeSourceMap`: 3.42 MB
5. `_List`: 3.11 MB
6. `Function`: 2.72 MB
7. `Field`: 1.43 MB
8. `Class`: 1.33 MB
9. `WeakArray`: 1.05 MB
10. `SemanticsConfiguration`: 626 KB (1,631 instances)
11. `ObjectPool`: 508 KB
12. `_Type` / `_Map` / `_GrowableList`: 440 / 379 / 378 KB
13. `GoogleFontsFile`: **243 KB** (7,594 instances from `google_fonts_lite.dart` constant snapshot map even when `fontFamily == 'Default'`)

---

## Root-cause deep dives

### 1. The 45.8 MiB `Malloc Large (empty)` mystery (solved)

`MallocStackLogging=lite` + `malloc_history` attributed all four regions observed in Phase 1:

- **16.0 MiB (`16,809,984 B`)** — `impeller::TypographerContextSkia::CreateGlyphAtlas` (`typographer_context_skia.cc:720`) → `SkBitmap::HeapAllocator::allocPixelRef` → `_xzm_malloc_large_huge`. *(Impeller only — eliminated by Skia Metal.)*
- **4.0 MiB (`4,243,456 B`)** — `impeller::ToA8Bitmap` (`typographer_context_skia.cc:97`) → `SkBitmap::HeapAllocator::allocPixelRef` → `_xzm_malloc_large_huge`. *(Impeller only — eliminated by Skia Metal.)*
- **4.0 MiB (`4,128,768 B`) at `1280×800` / 20.8 MiB at `2940×1846`** — AppKit `-[NSPersistentUIWindowSnapshotter captureAndWriteSnapshotForWindowNumber:forWindowID:waitUntilDone:]` (full-resolution window snapshot bitmap). *(Eliminated on `1280×800` demo by `self.isRestorable = false` in `MainFlutterWindow.swift`, leaving **0 B** in `vmmap -summary`.)*
- Signed-in Retina `60929` showed **9.0 MiB** `Malloc Large (empty)` (2 regions: 4,096 KB + 5,136 KB) at 90 s and **13.5 MiB** after minimizing — an 80.3% drop from 45.8 MiB. Those remaining 2–3 regions were not re-traced under `MallocStackLogging=lite`.

### 2. The 41.5 MiB Retina rendering surface (`FlutterMacOS` disassembly)

Disassembly of `FlutterMacOS` arm64 confirmed:

- `-[FlutterDartProject enableImpeller]` defaults to `YES` unless `FLTEnableImpeller` in `Info.plist` is `false`.
- `-[FlutterDartProject enableWideGamut]` checks `enableImpeller` AND `[MTLCreateSystemDefaultDevice() supportsFamily: 0x3eb]` (`MTLGPUFamilyApple3`). There is **no** standalone `Info.plist` key to disable wide gamut independently of Impeller.
- `+[FlutterSurface createIOSurfaceWithSize:enableWideGamut:]` allocates **8 bpp (`w40a`)** with wide gamut enabled (**41.5 MiB** at `2940×1846`) and **4 bpp (`BGRA`)** with Skia Metal (**20.7 MiB** at `2940×1846`, preserving full native Retina resolution and crisp text).
- Supported `FLT*` `Info.plist` keys present in the binary: `FLTEnableImpeller`, `FLTEnableFlutterGPU`, `FLTAssetsPath`, `FLTEnableMergedPlatformUIThread`, `FLTEnableSurfaceDebugInfo`, `FLTDisablePartialRepaint`.
- `FlutterBackBufferCache::reschedule` flushes idle back buffers after `1.0 s`. A focused 500 ms blinking cursor fires faster than that 1.0 s window; pausing `PikoInput` cursor tickers when `AppLifecycleState != resumed` lets unfocused windows go idle with 0 frames and flush spare back buffers.
- Impeller's raster thread also allocated `GaussianBlurFilterContents::RenderFilter` → `ContentContext::MakeSubpass` → `IOGPUResourceCreate` pools and 130 × 48 KB (`6.39 MB`) `MTLResourceList` buffers.

---

## Architecture, scaling, stress, soak & pipeline audits

### Dart microbenchmarks (`benchmark/workspace.dart`)

JIT microbenchmarks, 3 warm-up batches discarded, median of 9 batches:

| Operation | Phase 1 baseline | Phase 1 revised | **Phase 2 final (`93e346c`)** |
| --- | ---: | ---: | ---: |
| `append` (400 msgs) | 35.21 µs/op | 2.33 µs/op | **2.31 µs/op** |
| `edit` (row 199 of 400) | 35.49 µs/op | 1.47 µs/op | **1.41 µs/op** |
| `history_100` append / edit / page50 / search | — | — | **0.57 / 0.38 / 5.41 / 4.26 µs/op** |
| `history_1000` append / edit / page50 / search | — | — | **6.03 / 3.88 / 19.77 / 46.56 µs/op** |
| `history_10000` append / edit / page50 / search | — | — | **63.58 / 40.78 / 209.07 / 481.82 µs/op** |
| `rail` (20 servers, 6,000 ch, 60 mentions) | 1,223.51 µs/op | 114.69 µs/op | **119.47 µs/op** |
| `unread_by_server` (20 servers, 6,000 ch) | — | — | **198.98 µs/op** |
| `primary_role_2000` (2,000 members, 12 roles) | — | — | **389.30 µs/op** (`~0.19 µs/member`) |
| `wire_v2_decode` (nested message event) | — | — | **2.08 µs/op** |
| `json_decode` (equivalent JSON event) | — | — | **0.99 µs/op** |

Finding: `WireV2Decoder` trades ~2.1× decode CPU (still only 2.08 µs per message) for smaller WebSocket payload size compared with Dart's native C++ `jsonDecode`.

### Stress & 120-second soak (`tool/benchmark/macos_bench.py`)

**Stress** (`PIKO_BENCH_MODE=stress`: 1,000 messages in `ch-general` + 2,000 synthetic members/profiles in `srv-piko-hq`, scrolled + 200 incoming messages + 500 presence updates):

| Phase | Duration | CPU | RSS (peak) | Footprint | Frames | p95 build / raster |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `stress_initial_idle` | 5.00 s | 0.03% | 135.2 (135.4) MiB | 74.3 MiB | 0 | n/a |
| `stress_load_1000_scroll` | 0.49 s | 38.55% | 145.9 (159.5) MiB | 93.3 MiB | 0 | n/a |
| `stress_burst_200msg_500pres` | 0.42 s | 30.09% | 150.8 (161.6) MiB | 98.1 MiB | 0 | n/a |
| `stress_recovery_idle` | 15.00 s | 1.63% | 151.9 (161.6) MiB | **94.3 MiB** | 82 | 4.33 / 4.17 ms |

Footprint min/median/max: 0.08 / **93.86** / **98.08 MiB**; second-half recovery slope: **-2.58 MiB/min**.

**Soak** (`PIKO_BENCH_MODE=soak`, 120 s alternating 6 channel switches + 9 s idle):

- Footprint oscillated in a Dart GC sawtooth between **91.0 and 100.8 MiB** across rounds 1–8 (`91.6, 94.7, 91.7, 96.7, 100.8, 91.0, 93.7, 100.0 MiB`; median **93.62 MiB**, peak **105.47 MiB**; RSS **146.6–156.5 MiB**, peak **162.7 MiB**; CPU **2.69–3.88%**). Naive second-half endpoint slope was `+4.74 MiB/min` due to ending on a pre-GC crest (`r6` dropped to `91.0 MiB` after `r5`'s `100.8 MiB`).
- Observation to track: `p95 build ms` drifted upward from `12.10–15.27 ms` (`r1–r3`) to `18.22–23.43 ms` (`r4–r8`). Longer multi-hour soak profiling should inspect whether `ListView` / image / GC pressure contributes.

### Visibility & resize runner checks (`1280×800` demo)

- **Visibility hide/restore (`macos_bench.py visibility`)**: visible baseline **74.41 MiB** fp / **137.05 MiB** RSS → hidden **74.44 MiB** fp / **137.11 MiB** RSS / **0.20%** CPU → restored +5 s **74.56 MiB** fp / **137.30 MiB** RSS.
- **Resize storm**: `macos_bench.py resize` exited with AppleScript Accessibility error `-1719` (`window 1` unavailable via `System Events` on the unactivated `/tmp/piko-stage3-demo.app`). Resize baseline was measured on the minimal Flutter app (`10×` `1000×700` ↔ `1920×1050`: Skia **50.5 / 58.1 peak MiB** vs Impeller **78.9 / 104.2 peak MiB**).

### Screen share picker memory explosion fix

On live signed-in PID `60929`, opening the macOS screen-share picker drove memory to **10.1 GiB peak physical footprint** (**1.7 GiB** retained after closing, 65 threads, 767 ports). `vmmap`, `heap`, `leaks --outputGraph`, and `CGWindowListCopyWindowInfo` traced two independent root causes:

1. **`flutter_webrtc` 1.8.0 `resizeImage:forSize:` aspect-fill blowup (`~941.3 MiB` TIFF inside a `1.0 GiB` buffer)**: `FlutterRTCDesktopCapturer.m` scales thumbnails with `max(320/w, 180/h)` (aspect-fill instead of aspect-fit), draws into a 2× Retina `[NSImage lockFocus]` bitmap, and returns uncompressed `TIFFRepresentation`. On-screen `Cra` window `wid=97` (`1904×1` px) expanded to `342,720×180` (`~941.3 MiB` at 2×), stayed pinned in `DesktopCapturerNative._sources`, and crossed two Flutter `MethodChannel`s.
2. **3-second `Timer.periodic` source polling leak**: `VoiceScreenShareDialog` re-invoked `listScreenShareSources()` every 3 s, causing `getDesktopSources` (`forceReload: YES`) to recreate `RTCDesktopMediaList` repeatedly — leaking 2+ `webrtc::Thread`s per tick and accumulating `10 × 22.5 MiB` `RTCDesktopSource._nativeMediaSource` bitmaps plus `77 MiB` `Mach Message` buffers.

Fix:

- Replaced `VoiceScreenShareDialog` polling with one-shot loading on open plus manual refresh.
- Added native macOS 14+ `listDesktopSources` using `SCShareableContent` + `SCScreenshotManager` (`scalesToFit = true`, `<= 320×180` JPEG encoded inside `autoreleasepool`, filtering tiny/system windows before capture and capping thumbnails to displays + first 24 windows).
- Installed a one-time defensive `FlutterWebRTCPlugin` `resizeImage:forSize:` IMP guard using strict aspect-fit (`min`) and capped `convertThumbnailToJPEG` input at 32 MiB inside `autoreleasepool`.
- Bypassed `RTCDesktopMediaList` entirely when sharing the main display on macOS (`sourceId = null` → `FlutterScreenCaptureKitCapturer` directly), and primed only the selected single source type once for secondary displays or windows.

### Key Phase 2 engineering improvements

- **Skia Metal & native lifecycle (`4cb094c`, `656e1d4`)**: switched macOS to Skia Metal (`FLTEnableImpeller=false`), added `NSWindow`/`NSApplication` visibility observers (miniaturize/occlusion/hide) trimming both raster keep-alive and SVG caches (`256 / 8 MiB`, down from `1024 / 24 MiB`), disabled AppKit window snapshot bitmaps (`self.isRestorable = false`), removed the synchronous `awakeFromNib()` platform channel call that logged `kInvalidArguments`, bounded `PikoVoiceAudioBridge.appIconCache` to 64, and exposed `processFootprintBytes` to the in-app monitor.
- **Startup, media & cache offloading (`a93fa26`)**: granular `.select(...)` theme watches and cached `ThemeData` in `PikoApp`, `appZoom == 100` fast-path skipping `LayoutBuilder`/`OverflowBox`/`Transform.scale`/`MediaQuery`, post-frame `DesktopTrayRuntime.initialize`, shared lazy `Dio` + 16-entry LRU + `TickerMode`-aware `decorativeProvider` in `PikoProfileEffect`, quantized `boundedNetworkProvider` across lobby/forum/embeds/profile popovers, removed permanent in-memory `_bootstraps` retention in disk-backed `PikoCacheStore`, and offloaded large `jsonDecode` (>32 KB) and `jsonEncode` (>200 entries / bootstraps) to `Isolate.run`.
- **WorkspaceShell & rendering isolation (`1d07790`, `c9a3274`, `e9890ea`)**: split monolithic `WorkspaceShell` watch into `_ServerRailHost`, `_ChannelSidebarHost`, `_VoiceConnectionHost`, `_UserFooterHost`, `_MainContentHost`, and `_MemberListHost` (verified via `debugOnRebuildDirtyWidget`: **0** rebuilds of `ServerRail`/`MemberListPane` on active-channel incoming message; **0** rebuilds of `ServerRail`/`ChatPane` on server-view presence update). Added `_Composer` `RepaintBoundary`, hoisted chat row settings `Consumer`/`MediaQuery` out of `ListView.builder` (`scrollCacheExtent: 400`), paused unfocused `PikoInput` `TextField` cursor tickers via shared `_WindowActiveNotifier`, guarded `_focusComposer()` when unfocused, hoisted `_typedMentionTokens` RegExp with `<` fast-path, split thread scanning cache from message updates, made `_replyTargets` sparse, added server-scoped presence checks in `MemberListPane`, 100 ms incremental presence burst coalescing, zero-allocation `primaryRoleForMember`, and single-pass `_canViewChannelFast` / `unreadCountsByServer()`.
- **Voice pipeline audit (`656e1d4` + code review)**: `WebRTC.framework` loads lazily (~768 KB clean idle text); `LiveKitVoiceSession` keeps `MicrophoneMuteMode.inputMixer` and `stopOnMute: false`, serializes `_micTransition`, routes `switchDevice` off the main thread on macOS, now uses non-blocking `os_unfair_lock_trylock` with cached gain in `PikoVoiceCaptureGain` on the CoreAudio realtime thread, and cleans up `_appliedVolumes` on `ParticipantDisconnectedEvent`. Live voice/video calls remain unmeasured.

### Dependency & bundle audit (`Piko.app`, 119.1 MB)

- `App.framework`: 50 MB (includes **17 MB** `assets/emojis` — 757 Fluent SVGs [14 MB] + 747 Twemoji [3 MB] — and `google_fonts_lite.dart`'s 57,188-line font metadata table contributing 243 KB of `GoogleFontsFile` objects).
- `FlutterMacOS.framework`: 30 MB.
- `WebRTC.framework`: 29 MB (lazy init).
- `livekit_ffi.framework`: 4.5 MB.
- Note: Xcode 27 also reports `flutter config --enable-macos-arm64-only` to drop the `x86_64` slice from universal macOS builds (not enabled yet to preserve Intel Mac compatibility unless desired for Apple Silicon packaging).

---

## Competitive scenarios & honest limitations

### Scenario A — Incremental browser renderer + shared T3 Code host context

Measured concurrently alongside PID `60929` (2 s helper snapshot via `tool/benchmark/macos_bench.py sample`):

| Process | Role | CPU | Median RSS | Median footprint |
| --- | --- | ---: | ---: | ---: |
| `29785` | T3 Code main *(shared)* | 0.00% | 234.6 MiB | 141.0 MiB |
| `29787` | T3 Code GPU/helper *(shared)* | 11.70% | 154.5 MiB | 189.1 MiB |
| `29788` | T3 Code network/helper *(shared)* | 0.00% | 59.5 MiB | 16.3 MiB |
| `35611` | **Yapin web renderer** | 9.75% *(30 s: 7.92%)* | 302.8 MiB *(30 s: 299.3)* | 191.3 MiB *(30 s: 189.8)* |
| `35623` / `35624` | T3 Code utility helpers *(shared)* | 0.00% | 39.2 / 47.6 MiB | 8.2 / 10.9 MiB |
| Shared group total (6 PIDs) | *(includes non-Yapin T3 Code work)* | 21.46% | 838.2 MiB | 556.8 MiB |
| **Piko (`60929`, standalone)** | **Complete app (0 child PIDs)** | **1.17%** *(30 s)* | **230.6 MiB** *(30 s)* | **184.3 MiB** *(30 s)* |

The shared host serves other views (including T3 Code's UI), so the 6-PID total is **not** a clean dedicated Yapin browser measurement. Even against only the Yapin renderer (`35611`), Piko used less CPU, RSS, physical footprint, and power.

### Unmeasured / unavailable items

- **Scenario B** — clean dedicated browser session running only Yapin (main + renderer + GPU + network + utility totals).
- **Scenario C** — Yap++ desktop client (not installed on this machine).
- **Scenario D** — controlled multitasking comparisons (browser tabs, IDE, game, media player).
- **Live voice calls** — CPU, RAM, mute/unmute latency, and multi-participant scaling.
- **GPU per-process utilization & battery draw** — `ioreg` reports system-wide `Device Utilization %` only (4–6% median during demo runs, 15% during signed-in window, 23% during minimized sample).
- **Low-end hardware** — physical 2–4 GB RAM older dual-core Windows/Linux PCs.
- **Multi-hour soak stability** — only a 120 s automated soak was executed.

---

## Rejected approaches

- **Native `malloc_zone_pressure_relief` after startup/resize**: left the same 45.8 MiB in `Malloc Large (empty)` during Phase 1 testing; removed immediately.
- **Top-level `TickerMode` pause on `AppLifecycleState.inactive`**: would hide `PerformanceMonitor` whenever the user clicks another window; scoped pausing inside `PikoInput` instead.
- **Custom Flutter engine fork**: rejected due to high maintenance cost when `FLTEnableImpeller=false` already achieves the surface and glyph-atlas savings through supported configuration.

---

## Phase 2 commit index

- `4cb094c` — `perf(macos): use Skia Metal backend and release caches when window is hidden`
- `a93fa26` — `perf(startup): isolate app theme rebuilds, bound media caches, and offload large cache JSON`
- `1d07790` — `perf(workspace): isolate composer repaints, hoist chat row settings, and coalesce presence bursts`
- `656e1d4` — `perf(macos): disable window snapshots, fix startup visibility channel, expose footprint, and harden voice gain lock`
- `c9a3274` — `perf(ui): pause unfocused input cursor tickers and reduce chat history rebuild overhead`
- `e9890ea` — `perf(workspace): scope shell pane rebuilds and optimize large workspace state lookups`
- `93e346c` — `test(benchmark): expand workspace microbenchmarks and add repeatable macOS benchmark suite`
- `59f9a88` — `fix(benchmark): compile self-contained rusage helper in macos_bench.py`

## Matched real-account 50-server tour (Piko vs `yapin.gg`)

A strictly read-only end-to-end tour (`test/benchmark/real_tour.dart` + `tool/benchmark/real_tour_bench.py`) ran inside the real signed-in account at `1280×800` on the MacBook Air M2 (`Mac14,2`, macOS 27.0.1, 16 GiB RAM):

- **Piko (`00addbf` before, `4c0c85f` after):** 50 servers, 96 channels (2 visible text channels per server), history scroll per channel, 48 member profile popovers, 3 full profile modals, inline image preview lightboxes (`4` before / `9–10` after), DMs, and Settings modal, then returned to the initial server/channel for 20 s recovery idle. (No private server, channel, or user names are recorded here.)
- **`yapin.gg` (T3 Code embedded Electron browser, renderer PID `2230`):** 52 servers, 103 channels, 37 member profile popovers, 4 image lightboxes, DMs, Settings, then returned to the initial server/channel. Two dialogs left open by synthetic `Escape` were closed via their buttons before taking a clean 20 s 0-dialog post-tour idle sample.

| Metric (`1280×800`) | Piko before (1,975 frames) | **Piko optimized** (5,933 frames, frontmost) | `yapin.gg` renderer only (PID `2230`) |
| --- | ---: | ---: | ---: |
| Initial idle footprint (median) | 117.11 MiB | **119.42 MiB** | 181.91 MiB |
| Initial idle RSS (median) | 177.84 MiB | **182.74 MiB** | 292.95 MiB |
| Initial idle CPU (1 core) | 0.96% | **1.20%** | 0.45% |
| Tour peak footprint | 317.39 MiB | **266.72 MiB** *(-16.0%)* | 846.91 MiB *(3.17× larger)* |
| Tour median footprint | 264.44 MiB | **203.94 MiB** *(-22.9%)* | 702.89 MiB *(3.45× larger)* |
| Tour peak RSS | 345.14 MiB | **350.16 MiB** | 1,082.00 MiB *(3.09× larger)* |
| Tour CPU (1 core) | 10.87% | 28.70% *(frontmost, 3× frames)* | 33.46% |
| `vmmap` peak footprint | 391.3 MiB | **294.2 MiB** *(-97.1 MiB)* | 850.5 MiB *(2.89× larger)* |
| Post-tour recovery footprint (median) | 264.92 MiB | **208.41 MiB** *(-21.3%, -56.5 MiB)* | 623.24 MiB *(2.99× larger)* |
| Post-tour recovery RSS (median) | 340.89 MiB | **336.84 MiB** | 597.62 MiB *(1.77× larger)* |
| Post-tour idle CPU (1 core) | 0.21% | **1.17%** | 21.00% *(18× higher)* |
| `cachedMemberRolesServers` @ peak | 45 *(leaked)* | **2** *(-95.6%)* | — |
| `cachedCommandsServers` @ peak | 50 *(leaked)* | **4** *(-92.0%)* | — |
| `cachedChannels` @ peak | 12 | **8** | — |
| `vmmap` `owned unmapped (graphics)` | 82.4 MiB | **24.2 MiB** *(-70.6%)* | — |
| `vmmap` `Untagged` (Dart/runtime) | 53.2 MiB | **36.7 MiB** *(-31.0%)* | — |

### Shared browser helper context (reported separately)

The `yapin.gg` preview ran inside T3 Code's embedded Electron host (`dpr=1`, CSS viewport `2019×1262` scaled into a `1280×800` frame). These shared processes serve non-Yapin views too and are **not** added to `yapin.gg`'s renderer total:

- GPU Helper (`1088`): median **267.69 MiB** footprint, peak **1,087.6 MiB**, median 244.08 MiB RSS, 21.15% CPU.
- Network Service (`1089`): median **17.47 MiB** footprint, peak 19.49 MiB, 1.24% CPU.

### Key findings & fixes (`d5c88ce`, `4c0c85f`, `00addbf`, `5df0f8a`)

- **Skia Metal GPU resource cache cap**: `SystemChannels.skia` (`Skia.setResourceCacheMaxBytes`) now limits Skia's pool to **16 MiB** active and **4 MiB** background/hidden, with a trim pulse when clearing keep-alive caches on server switches and dialog closes. That cut post-tour `owned unmapped (graphics)` from **82.4 MiB → 24.2 MiB** (-58.2 MiB).
- **Verified first-party CDN responsive thumbnails**: inspecting `yapin.gg`'s production bundle confirmed `files.yapper.website` serves pre-resized `<path>.w<width>.webp` variants (`avatars`/`icons`: `48,96,192`; `emojis`: `48,96`; `stickers`: `96,160,320`; `banners`: `480,960`; `attachments`: `400,800`) and `.still.webp` stills for `avatars`, `icons`, and `banners` GIF/WebP uploads (sampled live at HTTP `200 image/webp`). `PikoFallbackNetworkImage` loads the matching variant first, falls back to the original on error, and memoizes failed variants in a bounded 512-entry set.
- **Lean inline image previews & lightbox eviction**: `PikoImagePreview` now decodes via `PikoImageCache.previewProvider` (`<= 320×256` ≈ 320 KiB for single chat previews and `<= 256×192` ≈ 192 KiB for gallery tiles, vs `768×768` ≈ 2.25 MiB before — **7.2×–12× less decoded bitmap RAM**), and lightboxes evict their full-resolution provider immediately on close. Tightened forum (`320×256`), invite banner (`384×128`), sidebar banner (`384×192`), lobby banner (`640×320`), server profile banner (`512×256`), profile banner (`384×192` popover / `512×256` modal with `decorativeProvider`), and staged local `Image.file` preview (`256×192`) bounds. `PikoMediaImage` now defaults omitted `cacheHeight` to `maxW` (capped at `512`) instead of `maxW * 2`.
- **Multi-server workspace eviction**: tightened `maxCachedChannels` (`12 → 8`), `maxMessagesPerInactiveChannel` (`120 → 80`), `maxRetainedServerMemberLists` (`8 → 4`), and `maxRetainedProfiles` (`4000 → 1200`), and extended `_enforceServerMemberListBudget()` to evict stale servers from `memberRolesByServer` and `commandsByServer`.
- **Native `heap -s` diagnosis of remaining `Malloc Small` (`114.2 MiB` dirty)**: a follow-up tour run (`--capture-heap`, 215.7 MiB recovery footprint) confirmed `All zones` grew from `37.6 MiB` (`135,589` nodes) at `initial_idle` to `62.7 MiB` (`192,863` nodes) at `recovery_idle` (+25.1 MiB live malloc objects: `+15.4 MiB` `non-object` Skia/CoreText/runtime structs, `+4.5 MiB` Apple Metal `AGX::G14` compiled shader pipelines, `+1.8 MiB` `CFData`/`__DataStorage`), with no single >20 MiB class leak; the remaining delta reflects macOS `libsystem_malloc` small magazine retention/fragmentation and empty pages (`16.0 MiB` `Malloc Small (empty)`, `14.4 MiB` `Malloc Large (empty)`).
- **Caveat on occluded run**: an earlier unactivated optimized run hit 41/50 servers with `97.14 MiB` idle / `120.16 MiB` peak (`1.27%` CPU, `imageCacheEntries: 0`) because macOS occlusion triggered `trimBackgroundCaches()`; it was discarded from the headline table and replaced by the frontmost 50-server runs above. Also note `yapin.gg` rendered at `dpr=1` in the preview frame (`2019×1262` CSS viewport scaled into `1280×800`).

---

## Phase 4: Deep memory profiling, leak fixes, plateau & 15-minute soak

Building on Phase 3 (`4c0c85f`), Phase 4 profiled the live signed-in `Malloc Small` footprint (`114.2 MiB` dirty), audited macOS engine memory-pressure hooks, added adaptive RAM budgets and lifecycle trimming, fixed real image-handle/disposal leaks, isolated `PerformanceMonitor` updates, and validated stability across a **3-loop repeated 50-server tour** (`150` server visits / `288` channels) and a **15-minute continuous recovery soak** (`849` live samples across `893.6 s`).

### Native allocator call-site attribution (`MallocStackLogging=lite`)

`heap -s` on the `MallocStackLogging=lite`-instrumented release tour (`/tmp/piko_phase4_profile.json`, `200,923` live nodes / `72.15 MB` at recovery under profiling overhead) derived **1,290** non-object C++/Skia/CoreGraphics/ColorSync/Metal call sites:

| Call site / subsystem | Live bytes | Nodes | Owner / control |
| --- | ---: | ---: | --- |
| `sk_malloc_flags` (malloc + calloc) | **10.93 MB** | 7,468 + 12 | Skia CPU buffers inside `FlutterMacOS` |
| `CGGlyphBuilderLockBitmaps` + `CGGlyphBitmapCreate` + `SkTypeface_Mac::onCreateScalerContext` | **10.42 MB** | 1,760 + 13,332 + 545 | CoreGraphics + Skia glyph/scaler cache |
| `CMMParaCurveTag::MakeInvertedTRC` + `MakeTRC` | **8.41 MB** | 48 + 12 | macOS ColorSync ICC LUTs (fixed at startup) |
| `MTLCompilerFSCache` + `MTLResourceList` + `AGX::G14::VertexProgramVariant` | **4.54 MB** *(~5–6 MB total incl. smaller variants)* | 512 + 32 + 259 | Apple Metal compiled shaders & resource pools |
| `SSLFilter::InitializeBuffers` + `OPENSSL_malloc` *(at `initial_idle` before Pass A)* | **4.04 MB** | 184 + 10,047 | Dart BoringSSL/TLS sockets — now capped via `PikoHttpOverrides` |
| `Foundation` `__DataStorage._bytes` | **1.89 MB** | 613 | Cached HTTP/image/IO data buffers |
| `CG::Path::reserve_space` | **1.86 MB** | 1,071 | CoreGraphics path geometry |
| `libsystem_malloc` small-magazine retention *(Pass C recovery `vmmap` vs `heap -s`)* | **~34.4 MiB** frag + **15.7 MiB** empty | — | `98.1 MiB` dirty `Malloc Small` vs `63.7 MiB` live (`200,084` nodes); empty small pages shrank to `1.31 MiB` and `Malloc Large (empty)` dropped to `0` after extended idle |

### macOS `FlutterEngine` memory-pressure hook finding

Inspecting `FlutterMacOS` (`3.50.1`) via `otool -ov` confirmed that while the engine compiles in `FlutterEngineNotifyLowMemoryWarning`, `Shell::NotifyLowMemoryWarning`, `Dart_NotifyLowMemory`, and `StrikeCache::internalPurge`, **macOS `FlutterEngine` exposes no public ObjC/Swift selector or `DispatchSource` memory-pressure listener** (unlike iOS's `UIApplicationDidReceiveMemoryWarningNotification`). Private ivars/embedder structs were intentionally avoided so builds stay ABI-safe across Flutter upgrades.

### Phase 4 progression (`1280×800`, frontmost 50-server signed-in tour)

| Metric | Phase 3 Baseline (`00addbf`) | Phase 3 Optimized (`4c0c85f`) | Phase 4 Pass A (`ced5602`) | **Phase 4 Pass C (`8a3f46d`)** | `yapin.gg` renderer only (`PID 2230`) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Initial idle footprint (median) | 117.1 MiB | 119.4 MiB | 120.7 MiB | **114.4 MiB** *(settled `107.4`; `96.9` occluded)* | 181.9 MiB |
| Initial idle RSS (median) | 177.8 MiB | 182.7 MiB | 179.0 MiB | **173.1 MiB** | 293.0 MiB |
| Tour peak footprint (`vmmap` peak) | 317.4 MiB (`391.3`) | 266.7 MiB (`294.2`) | 253.5 MiB (`267.7`) | **239.4 MiB** (`279.9`) | 846.9 MiB (`850.5`) |
| Tour median footprint | 264.4 MiB | 203.9 MiB | 200.4 MiB | **198.0 MiB** | 702.9 MiB |
| Tour peak RSS | 345.1 MiB | 350.2 MiB | 347.0 MiB | **328.1 MiB** | 1,082.0 MiB |
| Post-tour recovery (+20 s, median) | 264.9 MiB | 208.4 MiB | 191.0 MiB | **195.4 MiB** *(`-68.6%` vs `yapin.gg`)* | 623.2 MiB |
| Post-tour idle CPU (1 core) | 0.21% *(occluded)* | 1.17% *(monitor on)* | 1.33% *(monitor on)* | **0.25%** *(last 8 s `0.00%`, `+0.00 MiB/s`; `-98.8%` vs `yapin.gg`)* | 21.00% |
| `imageCacheLive` @ recovery | — | — | 10 | **0** | — |
| `svgCacheEntries` @ peak / recovery | — | 152 *(prior)* | 13 / 16 | **15 / 18** | — |
| `heap -s` live malloc @ recovery | — | `62.7 MiB` (`192,863` nodes) | `58.9 MiB` (`182,246` nodes) | `63.7 MiB` (`200,084` nodes) | — |

**Transparency note on `performanceMonitor`:** `~/Library/Preferences/dev.piko.app.plist` had `flutter.piko.settings.performanceMonitor = True` left enabled during the Phase 3 optimized and Phase 4 Pass A/B tours. Native `sample` tracing showed `io.flutter.io` was completely idle (0% CPU) while the 1-second debug HUD rebuilt 34 `Text` paragraphs on the main thread every second. Pass C both isolated those 1-second ticks into a `RepaintBoundary` leaf widget and added `performanceMonitorSuppressedProvider` so automated tours suppress the overlay in memory without touching user preferences.

### 3-loop repeated tour plateau (`150` server visits / `288` channels)

Built with `PIKO_TOUR_LOOPS=3` and `PIKO_TOUR_CHECKPOINTS=20,60,300,900` (`1280×800`, monitor suppressed):

| Loop | Window state | Duration | CPU (1 core) | Median footprint | Peak footprint | End footprint | End RSS |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Loop 1 (servers 1–50) | Frontmost active | 148.2 s | 27.44% | **194.7 MiB** | 250.9 MiB | 202.7 MiB | 319.7 MiB |
| Loop 2 (servers 51–100) | Frontmost active | 144.3 s | 27.63% | **195.4 MiB** *(+0.7 MiB)* | **241.6 MiB** *(-9.2 MiB)* | **194.1 MiB** *(-8.5 MiB)* | **318.7 MiB** |
| Loop 3 (servers 101–150) | Occluded mid-loop (`~372 s`) | 240.1 s | 7.40% | 173.3 MiB | 231.2 MiB | 177.6 MiB | 334.6 MiB |

Loop 1 → Loop 2 (both fully active and frontmost) proves a flat plateau across doubled navigation volume. During Loop 3, macOS window occlusion around `~372 s` engaged `trimBackgroundCaches()`, lowering Skia and image caches further. At loop 3 end, all workspace caches remained strictly capped: `cachedChannels: 6`, `cachedMessages: 21`, `cachedMemberLists: 3`, `cachedMemberRolesServers: 1`, `cachedCommandsServers: 3`, `inviteCardsByCode: 16`, `profiles: 912`, `emojisById: 1,040`.

### Timed recovery curve (`20 s`, `1 min`, `5 min`, `15 min`)

Sampled continuously for `893.6 s` (`849` valid 1-second samples; note that the window stayed occluded/backgrounded from `~372 s` onward, so `imageCache=0`, `svgCache=0–2`, and `IOSurface=4 MiB`):

| Checkpoint | Dart footprint | RSS | Dart CPU (1 core) | Recent 10 s OS CPU | Frames | `Malloc Small` dirty / empty | `Untagged` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **20 s** | **181.13 MiB** | 338.05 MiB | 0.36% | 0.48% | 0 *(6 WS updates)* | — / `1.31 MiB` | `60.6 MiB` |
| **1 min (60 s)** | **176.38 MiB** | 333.30 MiB | 0.34% | 0.11% | 0 *(7 WS updates)* | `91.5` / `1.31 MiB` | `55.8 MiB` |
| **5 min (300 s)** | **178.42 MiB** | 335.34 MiB | 0.14% | 0.00% | 0 *(9 WS updates)* | `87.7` / `5.16 MiB` | `57.9 MiB` |
| **15 min (900 s)** | **184.97 MiB** | 258.67 MiB *(OS compressed)* | 0.15% | — *(exit race)* | 4 *(22 WS updates)* | `Malloc Large (empty)` absent (`0`) | — |

Across the full `893.6 s` live OS window before exit, `fp_min = 168.92 MiB`, `fp_median = 178.38 MiB`, `fp_max = 191.92 MiB`, and average OS CPU was **`0.144%`** of one core (`100.13 s → 101.42 s` CPU time) — zero unbounded drift over 15 minutes of live WebSocket activity. The final `900 s` external `proc_pid_rusage` poll overlapped `exit(0)`, so the table reports the pre-exit Dart snapshot alongside the `893.6 s` live OS summary.

### Quantitative evaluation against Phase 4 targets

| Metric | Phase 4 target | Measured (`1280×800`, Pass C) | Status / technical limit |
| --- | ---: | ---: | --- |
| Signed-in idle | 80–100 MiB | `114.4 MiB` frontmost med (`107.4` settled; **`96.9 MiB`** occluded 1-surface) | Close on active frontmost; **met when occluded** |
| Tour peak (50 servers) | 150–180 MiB | `239.4 MiB` (`vmmap` peak `279.9 MiB`, `-31.6%` Pass A / `-24.6%` Pass C vs baseline `317.4`) | Constrained by macOS Flutter floor + peak decode burst |
| Post-tour recovery | 110–130 MiB | `195.4 MiB` frontmost (+20 s); `176.4–185.0 MiB` backgrounded 1–15 min | Constrained by non-purgeable native caches below |
| Post-tour idle CPU | **< 0.3%** | **`0.25%`** frontmost (`0.00%` final 8 s); **`0.144%`** 15-min soak | **Met** |

**Why signed-in recovery plateaus around ~175–195 MiB on macOS without engine forks:** even with empty Flutter image/SVG caches (`0 MiB` live), a signed-in macOS Flutter process carries a largely fixed native stack totaling ~140–170 MiB of dirty/resident footprint after visiting 50 servers: Dart AOT/runtime + workspace state (`~34–44 MiB` `Untagged` on single tour, `~56–61 MiB` after 3 loops), Metal textures & buffers (`~22–29 MiB` `owned unmapped (graphics)`), display surface (`4–8 MiB` `IOSurface`), Skia CPU buffers (`10.9 MB`), CoreGraphics + Skia glyph/scaler cache (`10.4 MB` — not purgeable publicly on macOS), ColorSync ICC LUTs (`8.4 MB`), Metal compiler/pipeline cache (`~5–6 MB`), and `libsystem_malloc` small-magazine retention/fragmentation (`~30–35 MB` beyond live nodes). Reaching `110–130 MiB` post-tour recovery would require an upstream/forked Flutter macOS engine exposing `NotifyLowMemoryWarning` / `SkStrikeCache::PurgeAll` plus a tighter native allocator configuration (and possibly moving large profile/emoji maps to a disk-backed store like SQLite).

### Phase 4 commit index

- `d1eb67c` — `docs(readme): highlight lightweight architecture and macOS benchmarks`
- `a0061f5` — `perf(network): cap HTTP connections per host and idle TLS timeout`
- `7b9dee6` — `perf(memory): add adaptive RAM budgets and OS memory-pressure relief`
- `ae7e794` — `perf(cache): release disk cache mirrors and trim inactive workspace state`
- `641e8e0` — `perf(ui): pause small animated emojis at rest and quantize styled font sizes`
- `ced5602` — `test(benchmark): add malloc profiling, multi-loop, and idle diagnostics`
- `283069b` — `perf(media): fix fallback image handle leak and pause animated fallbacks`
- `8a3f46d` — `perf(ui): eliminate still-image disposal leak, pause webp nameplates, and isolate perf monitor`
- `85d14d1` — `test(benchmark): summarize multi-loop plateau and timed recovery checkpoints`

---

## Reproduction commands

```bash
# 1. Dart microbenchmarks (messages 100/1k/10k, 6,000 channels, 2,000 members, WireV2 vs JSON)
flutter test --no-pub benchmark/workspace.dart

# 2. Build demo release harnesses (copy out before building the next)
flutter build macos --release -t test/benchmark/desktop.dart
flutter build macos --release -t test/benchmark/desktop.dart --dart-define=PIKO_BENCH_MODE=stress
flutter build macos --release -t test/benchmark/desktop.dart --dart-define=PIKO_BENCH_MODE=soak

# 3. Run macOS benchmark runner (footprint, RSS, CPU, vmmap, system GPU stats)
python3 tool/benchmark/macos_bench.py standard --app /path/to/demo.app --runs 3
python3 tool/benchmark/macos_bench.py resize --app /path/to/demo.app --cycles 10
python3 tool/benchmark/macos_bench.py visibility --app /path/to/demo.app
python3 tool/benchmark/macos_bench.py stress --app /path/to/stress.app
python3 tool/benchmark/macos_bench.py soak --app /path/to/soak.app
python3 tool/benchmark/macos_bench.py sample --pid <PID> --seconds 30

# 4. Real-account read-only 50-server tour (single run, malloc profile, or 3-loop 15-min soak)
flutter build macos --release -t test/benchmark/real_tour.dart \
  --dart-define=PIKO_TOUR_MANIFEST=/tmp/piko_tour_manifest.json
python3 tool/benchmark/real_tour_bench.py piko \
  --app build/macos/Build/Products/Release/Piko.app \
  --width 1280 --height 800 --timeout 380 --capture-heap \
  --out /tmp/piko_tour.json

flutter build macos --release -t test/benchmark/real_tour.dart \
  --dart-define=PIKO_TOUR_LOOPS=3 --dart-define=PIKO_TOUR_CHECKPOINTS=20,60,300,900 \
  --dart-define=PIKO_TOUR_MANIFEST=/tmp/piko_soak_manifest.json
python3 tool/benchmark/real_tour_bench.py piko \
  --app build/macos/Build/Products/Release/Piko.app \
  --width 1280 --height 800 --timeout 1800 \
  --out /tmp/piko_soak.json

# 5. Inspect memory regions and Retina surfaces of a live release build
vmmap -summary <PID>
vmmap <PID> | grep 'SurfaceID:.*FlutterMacOS'

# 6. Rebuild production client before packaging or regular use
flutter build macos --release -t lib/main.dart
```
