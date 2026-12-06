# Contributing to ChatGPT X

Thanks for helping. ChatGPT X is a fan project: a native ChatGPT client for iOS 6.
Before you start, read the disclaimer in the [README](README.md). Contributions
must follow it too.

## Ground rules

- **No original assets, strings or decompiled code.** Don't copy images, sounds,
  localization strings or code from the official ChatGPT app or its binaries into
  this repository. Write your own implementation and your own texts. You may
  observe how the official app behaves, but write the code yourself.
- **Protect accounts.** Test with your own account. Prefer offline fixtures.
  Make live requests few and paced, and never write retry loops, stress tests or
  bulk actions. Treat rate limits, security challenges and "unusual activity"
  warnings as a signal to stop and investigate offline. Never bypass service
  controls.
- **Never put credentials, session tokens, device identifiers (UDID, serial),
  personal data or real conversation content into commits, fixtures, logs or
  screenshots.** Private state belongs in the git-ignored `.private/` and
  `.artifacts/`.
- **iOS 6 first.** Target armv7, iOS 6.0, SDK 6.1 and manual retain/release, and
  use only public iOS 6 frameworks. Don't assume APIs from iOS 7 or later.

## Project layout

| Path | What it is |
|---|---|
| `ios/app/` | Theos project for the app itself: `main.m`, resources, `Makefile` |
| `ios/chat/` | App controllers: root, conversation, session, coordinator, Codex screens |
| `ios/screens/` | Feature screens, one folder per feature, built from the kit |
| `ios/ui/` | The UI kit (`CGX*` classes), its gallery and the ChatGPTXKit gallery app |
| `ios/api/` | Client request layer. `CGXAPICore` routes named operations to providers grouped by domain. |
| `ios/auth/` | Web session, sign-in page and keychain storage |
| `ios/core/` | Shared code without UI: message content parsing, the file store, audio recording |
| `ios/voice/`, `ios/webport/` | Realtime voice runtime and the embedded web engine loader |
| `ios/localization/` | `Client.strings` (app) and `Kit.strings` (UI kit), English and Russian |
| `contracts/` | Operation contracts (JSON) shipped in the app, and the scripts that extract them |
| `third-party/` | Pinned third-party inputs (`pins.json`) and their build recipes; `make deps` builds them |
| `scripts/` | Build (`build-chat.py`) and device tooling (`phone.py`) |
| `design/` | Icon sources and the HTML prototype of every screen (`design/uxui/`) |
| `docs/` | Building, device workflow, UI kit and the feature map |
| `tests/` | Offline replays and fixtures (`make test`), and fixtures for acceptance builds |

### Code style and naming

- Objective-C with manual retain/release: every `alloc`, `copy` and `retain` has
  its `release` or `autorelease`, and `dealloc` releases ivars and removes
  observers. No ARC. Watch blocks, timers and delegates that keep `self` alive.
- Prefix project symbols with `CGX`. Name a module after what it is responsible
  for (`CGXChatSessionController`, `ios/api/<domain>`), never after a version or
  a stage of the project.
- Keep the spelling of persisted keys, stored values and versioned external
  contracts. To rename one, read the old value through a compatibility adapter
  ([state-compatibility.md](docs/state-compatibility.md)).
- Read HTTP response headers only with `CGXAPIHTTPHeaderValue` (see
  [AGENTS.md](AGENTS.md)).
- Follow the formatting of the file you are editing.

## Picking something to work on

[docs/feature-matrix.md](docs/feature-matrix.md) lists every feature of the
current official iOS app, its status in ChatGPT X, and how the public API and
the Codex SDK compare. It is not a roadmap, only a map of what exists and what
is open. Good first tasks:

- 🔧 **Client API only**: the request layer exists, so the work is a screen built
  from the kit.
- 🟡 **Partial**: finish the missing states.
- ⬜ **Not implemented**: start from the operation contract and the screen in the
  prototype.

The matrix is generated from `docs/feature-map.json`. When a status changes,
update the JSON and run `python3 scripts/feature-matrix.py` in the same commit.

## Comparing with the official app

To see how a feature really behaves (which requests it makes, which states and
errors it handles, what the screen flow is), study the official app on your own
device or from your own copy of its binary.

Agents and contributors who use Claude Code will find the **`rea` skill**
(reverse-engineer-anything) useful. Point it at the real ChatGPT binary you
legally own to trace a feature, list its screens and states, and compare versions.
Use what you learn only as a behavioural reference. Then write the implementation,
the strings and the UI here yourself, and don't commit dumps, decompiled output,
symbol lists or extracted resources.

## UI: only the kit

Every screen is built from the UI kit in `ios/ui` (`CGX*` classes, `CGXTheme`,
`CGXGlyph`). Don't add ad-hoc views, colours, fonts or icons in feature
code.

1. Find the screen in the prototype (`design/uxui/`) and the matching kit
   component in [docs/ui-kit.md](docs/ui-kit.md).
2. Reuse the kit's example for that exact scenario. A missing native class doesn't
   mean the design is missing: port it from the prototype into the kit.
3. Kit strings go through `CGXKitL()` with English keys and Russian in
   `ru.lproj/Kit.strings`. App strings go through `CGXL()` in `Client.strings`.
   Every new string needs both languages.
4. Check light and dark themes, all five text sizes and VoiceOver.

New controls and changes to the visual language need design work. Describe them
first with the "Kit request" template in [docs/ui-kit-brief.md](docs/ui-kit-brief.md).

## Your first pull request

You need a Mac with Apple Silicon and Xcode. A device is optional at first.

1. Fork and clone the repository, then build everything once:
   ```bash
   make toolchain   # Theos, the iOS 6.1 SDK and an armv7 linker in ~/theos
   make deps        # third-party inputs into .artifacts/deps/
   make test        # offline checks, a few minutes
   make phone-build # the app IPA
   ```
2. Pick a 🔧 or 🟡 row in [docs/feature-matrix.md](docs/feature-matrix.md), or an open
   issue. Say in the issue that you are on it.
3. Find the screen in `design/uxui/` and the components in
   [docs/ui-kit.md](docs/ui-kit.md). Kit work can be checked in the gallery
   app (`make gallery`) on any jailbroken iOS 6 device; the app itself needs
   your own ChatGPT account.
4. Add or extend the fixtures in `tests/` for logic you change, run `make test`,
   and commit in the format below.
5. Open the pull request with the template: what changed, which checks you ran,
   English screenshots.

If you get stuck on the toolchain or the device, open an issue with the output
of `make toolchain-doctor` or `make phone-doctor`.

## Building and testing

See [docs/building.md](docs/building.md), [docs/device.md](docs/device.md) and
[docs/testing.md](docs/testing.md). Keep these three kinds of check separate and
say which ones you ran:

1. **Offline:** the build passes, plus fixtures and gallery pages.
2. **Live on a modern host:** a minimal, paced request against the real service.
3. **On a real iOS 6 phone:** the change is installed and checked on the device.

## Commits

Use one logical change per commit. Format:

```
<area>: <imperative summary, at most 72 characters>

<why the change is needed and what it changes; wrap at 72>
```

Areas: `chat`, `codex`, `voice`, `kit`, `api`, `auth`, `l10n`, `build`, `device`,
`docs`, `design`. Examples:

```
kit: add side menu visibility settings
codex: replace device check with connection status row
docs: regenerate feature map after projects work
```

- Use the imperative mood ("add", "fix", "remove"), with no trailing period.
- The body says what was verified: offline, live or on the phone.
- AI agents follow [AGENTS.md](AGENTS.md) and add no attribution trailers.
- Never commit `.private/`, `.artifacts/`, IPAs, keys or anything personal.

## Pull requests

Describe the user-visible change, link the feature-matrix rows it affects and
attach screenshots taken with the **English** interface. Mention any limits that
remain.
