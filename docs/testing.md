# Testing

ChatGPT X has three kinds of checks. Report them separately in commits and pull
requests (see [CONTRIBUTING.md](../CONTRIBUTING.md#building-and-testing)).

| Level | Command | Needs |
|---|---|---|
| Offline | `make test` | a Mac with `make toolchain` and `make deps` |
| Kit gallery and app on the device | `make gallery-sweep`, `make e2e` | a set-up iOS 6 device (`make phone-setup`) |
| Live | a short, paced manual check | your own ChatGPT account |

## Offline: `make test`

```bash
make test                         # every suite, in parallel, about a minute
make test ONLY=codex-pair         # one suite
make test ONLY=replay             # every domain replay
python3 scripts/test.py --list    # suite names
```

Each suite compiles fixtures from `tests/` together with the app sources for the
Mac, once as a normal build and once with AddressSanitizer and
UndefinedBehaviorSanitizer, and runs them with outgoing network denied by
`sandbox-exec`. A suite passes when it exits with 0 and prints its `*_OK` marker.
Logs go to `.artifacts/tests/<time>/`.

| Suite | What it covers |
|---|---|
| `replay/<domain>` | one API domain (`ios/api/<domain>`): operations, schemas, admission policy, errors and stale contexts, against synthetic responses (`tests/<domain>/replay.m`, driven by `tests/domain-replays/run.py`) |
| `localization` | English and Russian Client and Kit tables, literal lookups, plural forms, and the Codex schedule formatter in separate localized bundles |
| `release` | version bump, IPA validation, checksums, dry-run publication with mocked GitHub responses |
| `app-updates` | anonymous release check, version/build order, success and error intervals, skipped versions and fixed OTA destination |
| `chat-ui-models` | conversation, composer and generation view models with recorded fixtures |
| `dictation-streaming` | dictation capture, the recognition protocol and recovery |
| `codex-pair` | Codex pairing: OAuth, enrollment, the ssh-agent device key, relay sessions |
| `voice-realtime` | the realtime voice lifecycle against a synthetic runtime |

### Adding a suite

- For a new API domain, add `tests/<domain>/replay.m` and register it in
  `tests/domain-replays/run.py`; `make test` picks it up from the runner's list.
- Fixtures that stand in for `CGXAPIHTTPPerform` return canonical header names
  (`Content-Type`), as the real client does (see [AGENTS.md](../AGENTS.md)).
- Print one `<NAME>_OK` marker at the end and exit non-zero on any failed check.
- Never put real account data, tokens or conversation text in fixtures.

## On the device

Device checks run on a jailbroken iOS 6 device set up with `make phone-setup`
([device.md](device.md)). They never sign in, send messages or change server
settings.

- **Kit gallery sweep** (`make gallery-sweep`, `PAGES="Form HUD"` for some
  pages): opens every gallery page in light and dark, scrolled to the end, with
  its sheets, drawer and variants and a frame-by-frame burst of their
  animations, and saves screenshots and a contact sheet per page to
  `.artifacts/gallery-sweep/`. It reports a page whose state crashed the
  gallery. Needs the gallery installed (`make gallery-install`) and ImageMagick
  (`brew install imagemagick`). See [ui-kit.md](ui-kit.md) for the pages.
- **End-to-end** (`make e2e`): installs an acceptance build with offline
  fixtures, drives the app through its main flows with the in-app acceptance
  actor, checking the app state after each step, and installs the ordinary
  build again. See [e2e.md](e2e.md). It is slow, so run it by hand before a
  release or after a change to a flow it covers, not after every commit;
  nothing runs it automatically.
- **Your change**: `make phone` installs the current source and waits until the
  app runs signed in; `make phone-screen` takes a screenshot.

## Live

A live check talks to the real service with your own account. Keep it short:
set a small budget of requests first, run it by hand, reuse the existing
session, and stop at any rate limit, security challenge or unusual-activity
warning. Never script live checks in a loop.
