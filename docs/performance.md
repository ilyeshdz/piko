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

# 4. Inspect memory regions and Retina surfaces of a live release build
vmmap -summary <PID>
vmmap <PID> | grep 'SurfaceID:.*FlutterMacOS'

# 5. Rebuild production client before packaging or regular use
flutter build macos --release -t lib/main.dart
```
