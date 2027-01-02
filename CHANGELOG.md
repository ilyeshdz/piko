# Changelog

Changes are grouped by published Piko alpha build. The number in `0.1.0-alpha.9` is the build number and matches the GitHub tag `alpha-9`.

## [Unreleased]

- Edit a different avatar, banner, decoration, profile effect, and About Me for each server.

### Added

- Turn on the performance monitor in Settings → Advanced to see RAM, macOS physical memory footprint, CPU, frame timings and cache usage while chatting. Move or collapse the panel and copy a snapshot without message content.
- Join encrypted server voice channels with a Yapin-style call stage, sidebar connection panel, participant profiles, mute, deafen, camera, screen sharing, speaking indicators, and automatic reconnection. Voice settings include device selection, volume, microphone processing, push-to-talk, and a live local microphone test on macOS.
- Choose a screen or application window, content optimization (`Sharp text` or `Smooth motion`), resolution (`720p`, `1080p`, `1440p`, or `Source`), and frame rate (`15`, `30`, or `60 fps`) from the screen-share picker before going live, and switch between multiple active screen shares in the call stage.
- Configure server notifications by message level, suppress @everyone and role mentions, and mute a server for a chosen duration from its menu.
- Windows and Linux now use Piko's integrated titlebar by default, with window dragging, double-click to maximize or restore, and minimize, maximize, and close controls.
- Settings → Appearance → Window can switch to the native titlebar immediately on Windows, Linux, and macOS. Piko remembers your choice.

### Changed

- Animated avatars, decorations, names, server icons and sidebar banners now play on hover. Turn on continuous playback in Settings → Appearance → Autoplay decorative animations.
- Reduced memory usage, peak RAM, and idle CPU on desktop by switching macOS to the Skia Metal backend, capping Skia's GPU resource cache, releasing offscreen image and SVG caches when hidden or switching servers, pausing text cursor animations while unfocused, evicting stale server caches, and isolating workspace pane rebuilds during live activity.
- Inline image, banner, forum, profile, and staged attachment previews now decode smaller display-sized bitmaps, load verified first-party CDN thumbnails with automatic fallback to originals, and evict full-resolution lightbox images when closed.
- Piko now adapts image, SVG, Skia, and workspace cache budgets to system RAM (`<= 4 GiB`, `<= 8 GiB`, and standard tiers), responds to macOS OS memory-pressure warnings, releases idle disk-cache mirrors and stale workspace state automatically, and caps HTTP connections and idle TLS keep-alive sockets.
- Small animated emojis and animated WebP nameplates now pause at rest and play on hover when decorative autoplay is off, styled display-name font sizes are quantized to cut font scaler overhead, and the performance monitor isolates its 1-second metric refreshes inside its own repaint boundary.
- Piko now keeps live message histories bounded in busy conversations. Loading older messages can now extend beyond 400 rows while the channel stays open.
- Server member lists now apply live joins, leaves, and nickname updates, and refresh after reconnects.
- Clicking a channel mention in a message now jumps straight to that channel.
- Edit messages directly in their chat row, with the composer’s mention and emoji autocomplete.
- GitHub release notes and the in-app updater use the same curated changelog. Alpha build numbers come from the versioned changelog entry.

### Fixed

- Fixed image handle leaks, unpaused animated fallbacks when a `.still.webp` preview is missing, and cancelled single-frame still decodes throwing after rapid channel switches.
- Fixed a multi-gigabyte memory spike when opening the macOS screen-share picker by listing screens and windows natively with bounded thumbnails, guarding WebRTC thumbnail resizing against extreme window aspect ratios, and stopping background 3-second source polling.

## [0.1.0-alpha.9] - 2026-12-31

[Download Alpha 9](https://github.com/ilyeshdz/piko/releases/tag/alpha-9) · [Compare with Alpha 7](https://github.com/ilyeshdz/piko/compare/alpha-7...alpha-9)

### Added

- Open threads and forum channels in Piko, see your own discussions, and enter server lobbies from the workspace.
- Manage channel and thread settings, including channel permissions, from the channel menus. Reorder channels by dragging and open channel settings from the empty state.
- Configure server lobbies and featured channels, manage server emoji and stickers, and configure AutoMod rules and alerts in Server Settings. Restore deleted channels, categories, threads, and roles from Trash during Yapin’s recovery window.
- Autocomplete user, role, and channel mentions in the composer. Mentions display as chips while you type and retain their labels in reply previews.
- Send Super Reactions with animated bursts. Customize the emoji in your quick-reaction row.
- Browse emoji, GIFs, and stickers in the redesigned media picker, preview item details on hover, pin emoji, and save media to favorites.
- Stage multiple attachments in one message, preview them together, and rename files before sending.
- Reorder servers by dragging. Drop one server onto another to start a group, move servers between groups, and edit or leave groups.
- Create, edit, and organize custom palettes in Settings → Themes. Choose an interface font and Fluent, Twemoji, or system emoji in Appearance.
- Manage who can send direct messages or friend requests, who can comment on your profile, profile visibility, read receipts, and blocked users in Privacy.
- Set account quiet hours with a time zone and optional exceptions for friends. Review and revoke authorized apps.
- Manage trusted link domains in Privacy and turn link and server embed cards on or off in Chat.

### Changed

- Server Settings has a reorganized sidebar, and channel creation, channel settings, and thread actions follow the corresponding Yapin' flows more closely.
- Settings pages have section navigation, searchable font and emoji selectors, a shared theme color picker, and save actions placed inside the relevant forms.
- Profile badges show updated artwork and hover details. Server links and tags open previews with access to server artwork.
- External links use a consistent warning across chat and server previews. Direct image links render inline.

### Fixed

- Live reaction updates now keep regular reactions, Super Reactions, and their bursts in sync.
- Emoji picker scrolling and custom emoji rendering are faster, and saved media favorites display correctly.
- Deleted servers disappear from the sidebar, folder expansion stays within its bounds, and unread badges only count relevant activity.
- Channel permissions save through Yapin's channel permission records, and channel options retain safe defaults after a reload.
- Privacy saves complete reliably, including read receipt updates.
- Fixed focus restoration after composer actions, popover placement at different zoom levels, clickable cursors, and spacing around mentions and attachment previews.
- Escape closes the active dialog, and dialogs return their results promptly while keeping their controls alive through the close animation.

## [0.1.0-alpha.7] - 2026-12-30

[Download Alpha 7](https://github.com/ilyeshdz/piko/releases/tag/alpha-7) · [Compare with Alpha 6](https://github.com/ilyeshdz/piko/compare/0abc5f7...alpha-7)

### Added

- Manage server discovery details, links, icons, and banners. Create and manage server events, edit and preview onboarding, and manage bot Feature Tools.
- Change your server nickname, sort and filter members, search role permissions, and use role actions from a dedicated role list.
- Adjust app zoom, chat text size, and message spacing with keyboard-accessible sliders. Settings reuse a shared emoji picker.

### Changed

- Large lists render entries as you scroll. Piko uses smaller image caches, bounds profile and member caches, loads profiles on demand, and batches cache writes.
- Server menus share the same actions, IDs use a consistent cross-platform monospace font, and the default accent matches Piko’s purple logo.

### Fixed

- Protected role edits, preserved permission drafts, and added confirmation before deleting roles. Channel access and read-only rules follow Yapin' permissions.
- Improved member nickname updates, message selection and jumps, popover alignment when zoomed, and Linux sign-in via the alternate Yapin' domain.

## [0.1.0-alpha.6] - 2026-12-29

[Download Alpha 6](https://github.com/ilyeshdz/piko/releases/tag/alpha-6) · [Compare with Alpha 5](https://github.com/ilyeshdz/piko/compare/alpha-5...0abc5f7)

### Added

- Alpha updates can be checked, downloaded, and verified inside Piko, including in-place updates for Linux AppImage installations.
- Releases include a macOS DMG, a Windows installer, and Linux AppImage, DEB, RPM, and tar.gz packages.
- Discover and create servers, manage friends and blocked users, and use group DMs.
- Customize profiles with visual pickers, community cosmetics, name styles, gradient previews, and badge artwork with hover details.
- Use Fluent emoji, decorative nameplates, DM rail avatars, and controls for decorative and animated text effects.

### Fixed

- Improved the server creation flow and kept discovery navigation visible when creation failed.
- Improved sign-in, realtime and cache recovery, draft overlays, name animations, and reduced-motion behavior while saving settings.
- Updated the Linux sign-in window for WebKitGTK 4.1.

## [0.1.0-alpha.5] - 2026-12-29

[Download Alpha 5](https://github.com/ilyeshdz/piko/releases/tag/alpha-5) · [Compare with Alpha 4](https://github.com/ilyeshdz/piko/compare/alpha-4...alpha-5)

### Changed

- Expanded the desktop interface for chat, profiles, settings, server navigation, invites, mentions, and the media picker.
- Reworked native sign-in, with WebView2 integration on Windows and WebKitGTK integration on Linux.
- Introduced shared controls for dialogs, menus, inputs, toggles, buttons, banners, and toasts.

## [0.1.0-alpha.4] - 2026-12-29

[Download Alpha 4](https://github.com/ilyeshdz/piko/releases/tag/alpha-4)

### Added

- Published the first available Piko alpha archives for macOS and Windows.
- Included live member lists, server settings and invite management, role permissions, moderation actions, polls, and rich message components.
- Included a composer media picker, attachments and voice messages, upload progress, file drops on macOS, message menus, and clickable replies.
- Included profile banners, decorations, name styles, and expanded profile views.

### Changed

- Limited decoded image sizes and bounded caches to reduce memory use.
