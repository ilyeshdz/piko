# Yepin settings audit

**Audit date:** 2026-12-31  
**Source:** `https://www.yapin.gg/` (the requested `yepin.gg` host did not resolve)  
**Status:** Public website and signed-in settings navigation reviewed. Account-specific values below are the observed session's current values, not confirmed product defaults. No settings were changed.

## Verified from the public site

- The site presents Yapin’ as a chat app for friends and communities with servers, direct messages, voice calls, and screen sharing.
- The public FAQ says the browser and desktop app share the same account, servers, and message history.
- The public FAQ says the product supports 15 languages and identifies **Settings → Language** as the place to choose one.
- The public FAQ describes messages as encrypted in transit and at rest, but not end-to-end encrypted. It says automated safety checks scan messages for spam and abuse; staff review is limited to reported or flagged cases. It also says Yapin’ does not sell data or build ad profiles.
- The website exposes sign-in, account creation, forgotten-password, and forgotten-email flows. None expose account settings while signed out.

## Signed-in settings inventory

This inventory records labels and behavior visible in the signed-in settings UI. Values described as current are observations from the account used for the audit; they are not claims about first-run defaults. The audit did not activate controls that would edit account data, revoke apps, download private data, or alter settings.

### My Account

- **Identity:** display name and username edits; username is limited to five changes per day and the old name is held for seven days. Email has a reveal action and edit flow.
- **Password and login:** password change (logs out other devices), authenticator-based two-factor authentication, one-time backup codes, and passkeys (add, rename, remove).
- **Account standing:** shows standing categories and says warnings count for three days; one warning limits the account, two limit it further, three suspend it.
- **Verification:** creator verification application for accounts with 1,000+ followers on listed social platforms.
- **Help and data:** bug report; download account/messages/friends and more as one JSON file (up to three times a day); leave selected servers or a folder (owned servers stay).
- **Recovery and lifecycle:** deleted server restore window, log out this device, log out all devices, and irreversible account deletion covering profile, messages, friends, uploads, and owned servers.

### My Profile

- **Identity and looks:** username, display name, pronouns, profile picture, banner, server tag and icon, local time/timezone name, badge, avatar decoration, profile effect, profile frame, name banner, name style, profile theme, and about-me text/links.
- **Per-server and saved profiles:** server-specific picture/banner/bio; saved looks (up to 10); profile section order/visibility (About me, Interests, Links, Wearing, Yapin’ since, Comments).
- **Birthday:** day/month only (never year); visible to people in servers only when its **Show** control is on.
- **Connections:** Steam, AniList, Last.fm, and Trakt were offered in the UI. Each connection supports refresh/disconnect and a profile visibility control; Steam also has **Customize** for choosing what is shown. Displayed connection data is limited by the connected service's own public/privacy settings.
- **Profile privacy controls:** similar-interest suggestions; hide from leaderboards; show/hide owned public servers; show/hide streak; profile comments audience. The comments picker included **Nobody** and the explanatory UI says blocked people can never comment. The UI also says comments remain hidden when nobody can comment.
- No global "who can view my profile" audience selector was found in the inspected Profile or Privacy & Safety pages. That is a meaningful gap relative to the initially proposed friends/communities audience setting.

### Privacy & Safety

- **Who can reach you:** **Who can message you** (current value observed: “People in my servers and friends”; friends can always message and blocked people never can); **Who can send you friend requests** (current value observed: Everyone); **Who can add you to group chats** (current value observed: Friends; UI explains Nobody still allows you to create your own group chats).
- **What others see:** read receipts are off unless enabled; “Seen” appears in 1:1 DMs only after a read and only if both participants enabled it.
- **Blocked people:** block list management; hide blocked users’ server messages completely instead of showing a blocked-message bar (device-local).
- **Streamer mode:** screen-sharing/streaming privacy mode, with a **What it hides** detail view; current UI reported 4 of 4 protections on. Device-local.
- No incoming poll privacy control or sensitive-content show/blur/block control appeared on this page.

### Authorized Apps

- Lists third-party sites/apps signed into with Yapin’ and the specific data scopes granted. Current examples only displayed username, display name, profile picture, and avatar decoration access.
- Removing an app revokes access immediately. This is a useful first-class privacy feature for Piko if OAuth/authorized-app management is supported by the API.

### Appearance

- Theme (Dark/Light/System), named color themes, custom theme colors/intensity, use server colors, seasonal holiday treatment, snowfall, font family, unread DM bubbles, server unread dots, muted-server ordering, top bar visibility (device-local), layout lock/reset, profile colors, nameplates, animated visual elements, and **Lite mode**.
- Lite mode reduces blur/animation and makes link preview pictures wait for a tap, specifically targeting older/low-resource devices. This directly supports the requested media-rendering/performance option.
- Profile color, nameplate, and animated-stuff controls affect what is rendered locally for everyone viewed; the UI describes these as display preferences.

### Chat

- Message density (Cozy/Compact/Spacious), chat font size, message-group spacing, device-local chat background, always show full messages (device-local), emoticon-to-emoji conversion, typing indicator style (device-local), custom typing text (“what others see when you type”), mention color, and quick reactions (3–5; follows account across devices).
- No explicit general embed on/off or direct image auto-render toggle was visible in the Chat page. Appearance → Lite mode does defer link preview pictures until tapped.

### Accessibility

- Saturation; increase contrast with Auto/On/Off; role-color rendering as inline names/dot/off; always underline links; reduce motion with Auto/On/Off. Text size links to the Chat page.
- These options cover readability, color differentiation, motion, and text display.

### Voice & Audio

- Microphone/speaker selection; output volume; soundboard volume; mic test; input mode (voice activity/push to talk); ask before joining voice; join calls muted; AI noise suppression; advanced echo/volume leveling/stereo options; stream preview; clip capture and clip length; **Let people clip me** (device-local, off means other people's clips omit your voice and stream); reset voice settings.
- Clip capture is described as keeping recent audio/stream in device memory and sending nothing until the user posts a clip.

### Notifications

- Notification sounds master toggle; desktop notification permission; quiet hours (no pushes or sounds during selected daily hours); per-event sounds for DMs, mentions/replies, group chats, incoming calls, and sound effects; custom short sound upload; master sound volume; email product-news/tips opt-in with age confirmation. Account/security emails always remain enabled.
- The page explains app sound volume is separate from call and soundboard volume.

### Language

- Time format Auto/12-hour/24-hour. Language applies immediately and follows the account to every device. The page exposed English, Spanish, German, French, Brazilian Portuguese, Italian, Polish, Dutch, Czech, Romanian, Arabic, Hindi, Indonesian, Turkish, and Russian.

### Keybinds

- User-editable shortcuts for switcher, channel navigation, edit-last-message, mark server read, call mute/deafen, clip, show shortcuts, open settings, server navigation, upload, and streamer mode. Explicitly marked saved on this device. The page also lists always-on typing, new-line, Esc, page-scroll, delete, and formatting shortcuts.

### Advanced

- Developer Mode (adds copy-ID actions); staff application; daily tip card; trusted sites list (trusted links open without asking). No more account privacy controls were visible here.

### Other settings categories

- The settings navigation also has **Yapin’ Plus**, **Shards**, **Subscriptions**, **Leaderboards**, **Creators**, and **Developer**. Billing/payment controls should remain out of Piko scope per the request. The Developer area and account connection flows need a separate inspection if Piko later supports those capabilities.

## Piko implementation notes

## Piko implementation notes

Piko already has settings tabs for **Profile, Account, Privacy, Appearance, Themes, Chat, Accessibility, Keybinds, Updates, and Advanced** in `lib/features/settings/settings_modal.dart`. Existing local settings are persisted by `SettingsController` in `lib/features/settings/settings_controller.dart`; profile edits use the workspace controller. Map verified Yepin controls into these existing sections where they fit, and distinguish server-backed account preferences from device-local presentation preferences. Piko already has typing indicator, profile cosmetics, reduced motion, accessibility, and link trust settings, so compare existing behavior before proposing duplicate controls.

Potential follow-ups based on the request: implement only when Piko's API and feature behavior support them. The strongest verified parity candidates are account data export, profile privacy controls (including comments, owned servers, streak, suggestions), read receipts, friend/DM/group reachability, blocked-user behavior, and account authorized-app visibility/revocation. Device-local candidates include Lite/media-preview rendering, streamer mode, visual motion/performance, and per-event notifications. Incoming polls, sensitive-content filtering, and a profile-wide audience selector were not found in the inspected settings and need API/behavior confirmation before treating them as parity work. The proposed “do not auto-render direct media links” control remains a plausible Piko-specific option even if Yepin has no matching control.

## Piko follow-up implementation

Piko now has a device-local **Show rich previews in chat** switch under Chat. It defaults on and persists locally. When off, chat still shows message text, attachments, polls, and invite cards; it suppresses message embed cards, including their remote preview images. This mirrors Yepin's Lite-mode tap-to-load direction while preserving a direct user choice. Direct image URLs written as plain message text are not independently rendered as images by Piko today, so this setting does not claim to control that behavior.

