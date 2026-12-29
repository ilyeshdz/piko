# Server management parity: initial assessment

Assessment on 2026-12-29 against the currently checked-out code, including
pre-existing uncommitted changes. This is a starting inventory, not a claim of
backend compatibility or completed end-to-end testing. Official observations
are from a signed-in owner viewing one server; no settings were changed.

| Domain | Piko evidence / status | Remaining verification or work |
| --- | --- | --- |
| Server overview | Partial: name, description, verification and applications in server settings; repository update exists. | Icon, banner, discovery and other metadata; permissions, persistence and errors against live backend. |
| Server menu | Partial: channel sidebar and server rail expose actions. | Compare both entry points and share action definitions; inspect each official action. |
| Discovery | Partial: discovery pane exists; server model has description and discoverable flag. | Public links, tags, editing and backend contracts need investigation. Official overview offers description, tags and up to five links; listing requires five members according to the displayed UI. |
| Community / access | Partial: join applications and verification fields exist. | Confirm full access modes and rules-channel mutation; do not infer unsupported modes. |
| Onboarding | Missing configuration UI in the inspected server settings. | Official UI shows enablement, a send-message requirement, starting channel and questions assigning roles; determine exact API, validation and sync. |
| Safety / AutoMod | Partial: bans, timeouts and verification controls exist. | Official Safety page also exposes join restrictions, raid lockdown, raid mode and AutoMod; inspect contracts and permissions. |
| Channels and categories | Partial: existing sidebar and repository operations. | Verify reordering, overrides, context actions and permission enforcement end to end. |
| Roles and members | Partial: settings includes role editing, member list and moderation. | Hierarchy, full permissions, appearance, search, scale and live synchronization require detailed review. |
| Bans and invites | Partial: settings and live/demo repository methods exist. | Confirm backend metadata, permissions, error handling and full workflows. |
| Expressions | Unverified: emoji and sticker use exists elsewhere in the application. | Determine management, soundboard, limits and backend support. |
| Events | Not found in the inspected settings/repository interface. | Inspect official event flows and API; no inference that the backend lacks them. |
| Server tools | Partial in pre-existing working-tree changes: built-in bot management. | Official UI calls these Bots, lists free built-ins and separate paid Bots+ extras. Verify configuration and distinguish paid features. |
| Server templates | Partial: local server-creation templates exist. | Sharing and managing server templates require separate backend investigation. |
| Partner | Unverified. | Determine eligibility, price and available backend operations before exposing. |
| Notifications per server; lobbies | Deferred by request. | Preserve extensibility. |
| Supercharge, Promote, paid extras | Excluded by request. | Do not expose or bypass backend restrictions. |

## Architecture and evidence gaps

Feature widgets use Riverpod controllers and the workspace repository; live and
demo implementations both need changes for new operations. Existing real-time
handling includes server, channel, member-role and role updates, but coverage of
new resources must be established individually. The official network snapshot
showed `server_builtin_bots` and `channel_overrides` requests; request bodies,
mutation contracts, validation and permission boundaries have not yet been
established. No destructive operation or live mutation was performed.

Before implementing each domain, capture its read and mutation contracts through
legitimate test-server interactions, validate permission failures and synchronize
server responses. Do not equate an empty/error response with a confirmed absence
of backend support. A numerical parity estimate is premature until the complete
official surface and Piko workflows have been audited and exercised.
