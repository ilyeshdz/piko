# AGENTS.md — Piko Engineering & Design System Guide

Piko is an alternative desktop client for Yapin' built with Flutter, Riverpod (`flutter_riverpod`), `material_ui`, and `lucide_icons_flutter`.

Every new feature, refactor, or bug fix **must** follow the architecture, design system contract, and stability rules below.

---

## 1. Architecture & Directory Boundaries

```
lib/
  app/        # App bootstrap (app.dart) and ThemeData builder (theme.dart)
  core/       # Domain models, HTTP/WS clients, repositories, cache, keybinds, permissions, platform bridges
  ui/         # Piko design system primitives & tokens (barrel: lib/ui/piko_ui.dart)
  features/   # Feature slices: auth, settings, startup, workspace (controllers, state, widgets)
test/         # Unit, widget, and static enforcement tests mirroring lib/
```

**Strict dependency rules:**
- `lib/core/` **never** imports `lib/ui/` or `lib/features/`.
- `lib/ui/` **never** imports `lib/features/` or Riverpod providers/controllers. Components in `lib/ui/` must be pure, reusable, theme-aware widgets (accepting only plain values, callbacks, and lightweight `lib/core/models/` display types where already established).
- `lib/features/` widgets delegate state mutations, API calls, and side effects to Riverpod controllers (`NotifierProvider`) and repositories (`WorkspaceRepository`).

---

## 2. Mandatory Design System Contract (`lib/ui/piko_ui.dart`)

Always import the barrel:

```dart
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '.../ui/piko_ui.dart';
```

Never import `package:flutter/material.dart` and never use Material `Icons.*` anywhere in `lib/`.

### Component Catalog — Use These Instead of Raw Material Widgets

| UI Need | Required Piko Component (`lib/ui/piko_ui.dart`) | Forbidden Raw Alternative |
|---|---|---|
| Primary / secondary / ghost / danger / pill button | `PikoButton` | `ElevatedButton`, `FilledButton`, `OutlinedButton`, `TextButton`, `MaterialButton`, `FloatingActionButton` |
| Square icon button with hover + shortcut tooltip | `PikoIconButton` | `IconButton` |
| Text input (normal, dense, multiline, borderless, prefix/suffix, maxLength) | `PikoInput` | `TextField`, `TextFormField` |
| Toggle switch (supports `onChanged: null` disabled state) | `PikoSwitch` | `Switch`, `SwitchListTile`, `Checkbox`, `CheckboxListTile`, `Radio`, `RadioListTile` |
| Setting row (title, description, trailing control, `danger`, `compact`) | `PikoSettingTile` | `ListTile`, ad-hoc title/switch rows |
| Setting group heading / labeled form field | `PikoSettingsSection`, `PikoSettingsField` | Ad-hoc heading + spacing columns |
| Select dropdown menu | `PikoDropdown<T>` | `DropdownButton`, `DropdownButtonFormField`, `DropdownMenu`, `PopupMenuButton` |
| Modal dialog / centered window | `showPikoDialog` + `PikoDialog` (standard form) or `PikoModalFrame` (custom multi-pane) | `showDialog`, `showGeneralDialog`, `Dialog`, `AlertDialog`, `SimpleDialog`, `showModalBottomSheet` |
| Floating popover / context menu | `showPikoPopover`, `showPikoPopoverMenu`, `PikoPopoverSurface`, `PikoMenuList`, `PikoMenuEntry` | `showGeneralDialog`, ad-hoc `BoxShadow` containers |
| Tooltip & shortcut keycaps | `PikoTooltip`, `PikoKeycap` | `Tooltip` |
| User avatar (initials, image, decoration, presence dot, cutout ring) | `PikoAvatar` | `CircleAvatar` |
| Rounded square server icon | `PikoServerIcon` | Custom `Container` + `Image.network` |
| Styled display name (font, solid/gradient color, hover underline) | `PikoStyledName` | Custom `ShaderMask` + `Text` |
| Badges, pills, channel icons | `PikoBadgePill`, `PikoBotBadge`, `PikoRolePill`, `PikoUnreadBadge`, `PikoNewBadge`, `PikoPlusBadge`, `PikoServerTagBadge`, `PikoProfileBadgeChip`, `PartnerHomeBadge`, `PikoChannelIcon` | `Chip`, `ActionChip`, `FilterChip`, `InputChip`, `ChoiceChip`, hand-rolled pills |
| Inline feedback / full-bleed notice bar | `PikoBanner` (`info`, `success`, `warning`, `danger`) | Hand-rolled tinted containers |
| Transient toast notification | `showPikoToast` (`info`, `success`, `danger`) | `SnackBar`, `ScaffoldMessenger` |
| Circular spinner / linear progress bar | `PikoSpinner`, `PikoProgressBar` | `CircularProgressIndicator`, `LinearProgressIndicator` |
| Theme-aware circular color swatch selector | `PikoColorSwatchPicker` | Hand-rolled swatch `Wrap`s |
| Desktop integrated window titlebar | `PikoWindowTitleBar` | Custom draggable titlebars |

### Tokens, Themes & Icons
- Use `final colors = context.pikoColors;` for **all** surfaces, borders, text, statuses, accents, and links (`colors.link`). Do not hardcode hex colors inside `lib/features/` (only user/server data colors parsed via `parseHexColor` or badge identity palettes belong there).
- Use `PikoRadii` (`xs`, `sm`, `md`, `lg`, `xl`) for corner radii.
- Every new screen or component must look legible and balanced across all three presets (**OLED Black**, **Obsidian**, **Light**), custom primary colors, and **High Contrast** mode.
- Always use `LucideIcons.*` instead of `Icons.*`.

### When a Needed Primitive Does Not Exist
Do **not** drop down to raw Material widgets or copy-paste ad-hoc `BoxShadow` cards inside `lib/features/`. Instead:
1. Add or extend the primitive in `lib/ui/piko_<name>.dart` (using `context.pikoColors`, `PikoRadii`, `LucideIcons`, and `package:material_ui/material_ui.dart`).
2. Export it from `lib/ui/piko_ui.dart`.
3. Add widget test coverage in `test/ui/piko_ui_test.dart`.
4. Consume it from `lib/features/`.

### Automated Enforcement
`test/ui/design_system_enforcement_test.dart` runs automatically inside `flutter test` and CI (`.github/workflows/ci.yml`). It fails the build if:
- `package:flutter/material.dart` is imported anywhere in `lib/`.
- Material `Icons.*` is used anywhere in `lib/`.
- Forbidden raw Material widgets or raw `BoxShadow(` appear in `lib/features/`.
- Any `lib/ui/piko_*.dart` file is missing from `lib/ui/piko_ui.dart`.
- `lib/ui/piko_dropdown.dart` reverts to `PopupMenuButton`.

Never weaken or bypass this test to ship a feature faster.

---

## 3. Feature Creation & Stability Guidelines

### Customization & Settings Discovery
- For every new feature, decide whether its behavior, visibility, or resource use should be user-configurable. Consider accessibility, privacy, safety, notification, and performance needs; make a setting when a meaningful user preference exists, and record why when it does not.
- Before implementing settings for a feature that mirrors Yepin, inspect the current Yepin web client settings and behavior when available. Document the observed label, choices, default, scope, and behavior; distinguish verified behavior from assumptions or unavailable account-only details.
- Place settings in the existing settings section that best matches their purpose (profile/privacy, communication, notifications, chat/display, account, or connections). Avoid adding a setting only because it is technically possible; describe its effect clearly and choose a safe, predictable default.
- Keep settings state persistent and typed through the established settings model/controller/repository flow. Ensure dependent feature behavior reads the setting, and cover defaults, changes, and disabled/enabled behavior in tests.

### State Management
- Keep feature state immutable with `const` constructors, safe defaults, and `copyWith` (using a `_sentinel` object for nullable fields that need to be explicitly cleared, matching `WorkspaceState`).
- Manage state and side effects through Riverpod `NotifierProvider`s. Avoid mutating global singletons or storing business state inside widgets.

### Async & Lifecycle Safety
- Always guard `setState`, `Navigator.of(context)`, and `context` usage after `await` with `if (!mounted) return;`.
- Inside Riverpod controllers, check `if (!ref.mounted) return;` after every `await` before reading or writing `state` / `ref`.
- Dispose every `TextEditingController`, `FocusNode`, `ScrollController`, `ValueNotifier`, `StreamSubscription`, and `Timer` in `dispose()`. Overlay widgets (like toasts or tooltips) must cancel timers and remove overlay entries on `deactivate()`/`dispose()` to avoid leaks and Flutter test pending-timer failures.
- Keep optimistic UI updates recoverable: surface real errors with `PikoBanner` or `showPikoToast`, and never show a false success state (e.g., `"Saved!"`) when a request throws or returns an error.

### Permissions & Demo Mode Parity
- Gate moderation, channel, role, poll, and invite actions using `WorkspaceState.hasPermission`, `outranksMember`, and `canOpenServerSettings` (backed by `lib/core/permissions/yapin_permissions.dart`).
- When adding a method to `WorkspaceRepository`, implement it in both the live repository and `DemoWorkspaceRepository` so demo/widget flows remain consistent and testable offline.

### Desktop UX, Accessibility & Performance
- Register global keyboard shortcuts through `KeybindRegistry` (`lib/core/keyboard/keybind_registry.dart`), respect `settings.keybindOverrides`, and ensure modals/popovers dismiss cleanly on `Esc`.
- Provide `PikoTooltip` (with shortcut keycaps where applicable) and `Semantics` labels/states on custom interactive controls.
- Use `SystemMouseCursors.click` on interactive regions and `SystemMouseCursors.basic` when disabled.
- Always cap decoded raster sizes with `cacheWidth` / `cacheHeight` (or `ResizeImage.resizeIfNeeded`) on network/file images and wrap expensive panes in `RepaintBoundary`.
- Clamp floating popovers safely against viewport dimensions with `math.max` guards so narrow windows never throw `clamp` `ArgumentError`s.

### Platform Bridges & Testing
- Keep platform-specific channels isolated in `lib/core/platform/` with clean Dart interfaces and safe fallbacks when a native plugin/method channel is absent (e.g. unit tests or unsupported OS).
- Design dialogs and frames (`PikoModalFrame` / `PikoDialog`) so they render cleanly both via `showPikoDialog` and when pumped directly inside a `Scaffold(body: ...)` in tests.
- Add unit tests for new models/controller logic and widget tests for new interactive UI (covering validation errors, disabled/loading states, and success paths).

---

## 4. Verification Before Finishing Any Change

Run both checks before completing work (matches `.github/workflows/ci.yml`):

```bash
flutter analyze --no-pub && flutter test --no-pub
```

Both commands must pass with zero issues and zero failing tests.


## 5. Conventional Commits

- Configure this checkout once with `git config core.hooksPath .githooks` so Git checks commit messages locally.
- Commit every completed, coherent code change, including small fixes. Stage the files for that change and keep unrelated edits in separate commits.
- Use Conventional Commits for all commits. Write subjects as `type(scope): describe the change`, such as `fix(profile): preserve the saved banner`. The scope is optional. Use `!` for a breaking change and explain the migration in the commit body.
- Keep the commit hook enabled. CI also checks every new non-merge commit in pushes to main and pull requests.

## 6. Changelog

- Update the **Unreleased** section of [CHANGELOG.md](CHANGELOG.md) only for user-facing changes that are intended to be included in the next release and that users of the prior release need to know about.
- Do not add a changelog entry for a bug fixed during development before users received the affected behavior. In particular, describe the released feature or behavior once; do not list intermediate implementation fixes as separate release changes.
- Skip routine internal refactors, tests, and maintenance when they have no user-facing impact.
