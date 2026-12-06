# Development guide

The quick path from a fresh Mac to a change running on an iOS 6 iPhone. It is
written for people and for AI agents alike. For the rules see
[AGENTS.md](../AGENTS.md) and [CONTRIBUTING.md](../CONTRIBUTING.md).

## 1. Toolchain: Theos for iOS 6

iOS 6 needs an old SDK and an old linker, which current Xcode no longer has.
`tools/theos/` installs a user-local, pinned setup:

| Piece | Pin |
|---|---|
| Theos | commit in `tools/theos/pins.json` |
| iPhoneOS 6.1 SDK | archive checked by SHA-256 |
| cctools-port (`ld64-956.6`) | built natively for Apple Silicon, targets `arm-apple-darwin11` |

```bash
make toolchain          # once: installs into ~/theos (or $THEOS)
make toolchain-doctor   # checks pins, SDK, linker and ldid; prints THEOS_LEGACY_ENV_OK
source tools/theos/env.sh   # exports THEOS and THEOS_LEGACY_PREFIX for manual gmake runs
```

You need macOS on Apple Silicon, full Xcode, Python 3.9+, Node.js 20+ and
Homebrew; `make toolchain` installs `ldid`, GNU `make` and CMake with it.

Then fetch and build the pinned third-party inputs once:

```bash
make deps          # into .artifacts/deps/; a minute plus downloads the first time
make deps-check    # what is built, what is missing or out of date
```

`make phone` and `make phone-build` run `make deps` first, so a step whose
recipe changed is rebuilt automatically. See [building.md](building.md).

## 2. The device

- An iOS 6 iPhone, iPod touch or iPad, jailbroken, with **AppSync Unified**
  (`https://cydia.akemi.ai/`), **OpenSSH** and **uiopen** from Cydia.
- On the Mac: `brew install libimobiledevice` for `idevice_id` and `iproxy`.
- Connect it over USB, unlock it, then run `make phone-setup` once in a terminal.
  It writes a private profile, sets up an SSH key (you type the device's root
  password once) and starts the USB tunnel. See [device.md](device.md).
- For `tap`, `swipe` and `longpress`, also run `make phone-touch-install`.

## 3. The everyday loop

```bash
make phone          # build current source → install → verify the running app
make phone-screen   # native screenshot (path printed as JSON)
```

1. Edit the code.
2. Run `make phone`. It builds a new numbered IPA, backs up the app's data, installs
   it, checks the installed bytes and waits until the app is running and signed in.
3. Take a screenshot and look at it. To navigate, take a fresh screenshot and tap
   coordinates from it, in the screenshot's pixels:

   ```bash
   python3 scripts/phone.py screen --output /tmp/s1
   python3 scripts/phone.py tap --observation /tmp/s1/deployment.json --x 48 --y 84 --output /tmp/t1
   ```

   Each observation is single-use. `swipe` and `longpress` work the same way.

Install rules the tool enforces: no downgrades, no update while a send is in
progress, and an unsent draft must be preserved with `--draft-file`. The first
install of a bundle ID needs a manual sign-in on the phone. Agents never type
passwords or codes; ask the user to sign in.

## 4. Where things go

| To add… | Put it in |
|---|---|
| A request to the service | An operation in `ios/api/…` (provider and policy) and its JSON schema in `contracts/<module>/contracts.json` |
| A screen | Its feature directory in `ios/screens/` or `ios/chat/`, built only from kit components |
| A new control or visual state | The kit, `ios/ui/CGX*.h/m`, plus a gallery page in `ios/ui/gallery/` and an entry in `docs/ui-kit.md` |
| Text | `CGXL(@"English")` → `ios/localization/Resources/{en,ru}.lproj/Client.strings`; kit text `CGXKitL()` → `Kit.strings` |
| A feature status change | `docs/feature-map.json`, then `python3 scripts/feature-matrix.py` |

Keys are English sentences. A translation may be shorter than its key; change the
value in both languages instead of editing the key in code.

## 5. The kit gallery (ChatGPTXKit)

A separate offline app (`io.ozio.chatgptx.kit`) shows kit components in named
scenarios, in light and dark themes and at all five text sizes, in English and
Russian. It never contacts the network.

```bash
make gallery                                          # .artifacts/gallery/latest/ChatGPTXKit.ipa
make gallery-install                                  # install it on the set-up device
make gallery-open PAGE=Form QUERY='scenario=tools&dark=1'
make gallery-sweep PAGES="Form HUD"                   # screenshot pages for review (see testing.md)
```

`make gallery` builds in a copy of the sources, so the tree stays clean. A page
route is `chatgptxkit://page/<Name>?scenario=<id>&size=0…4&open=N&dark=0|1&y=<pt>`;
leave out what you don't need. Scenario IDs are `core`, `text`, `media`, `tools`
and `full`; `open=1…9` opens the page's sheet, drawer or variants, and `y`
scrolls. A valid legacy `stage` is recognised when a named scenario is absent.
The pages and what they show are listed in [ui-kit.md](ui-kit.md).

A Home Screen screenshot after opening a page means the gallery crashed; its
report is `/var/mobile/Library/Logs/CrashReporter/LatestCrash-ChatGPTXKit.plist`
on the device (`make gallery-sweep` stops on it and names the state). Use the
gallery to check a component before you wire it into the app.

## 6. Checking your work

Report three levels separately:

1. **Offline:** the build passes (`make phone-build`), the gallery page renders, and
   fixtures pass.
2. **Live on a modern host:** a minimal, paced request to the real service, if
   one is needed.
3. **On the phone:** installed with `make phone` and checked with screenshots.

For scrolling, memory or launch work, measure on the phone with the development
probe (`CGX_PERF_PROBE=1` builds and `scripts/perf.py`, see
[performance.md](performance.md)) before and after the change.

Then commit following [CONTRIBUTING.md](../CONTRIBUTING.md#commits).

## 7. Troubleshooting

| Symptom | Likely cause |
|---|---|
| `Wrong pin` from the doctor, or `is at another revision` from `make toolchain` | `~/theos` holds another Theos. Keep it and install beside it: `THEOS=$HOME/theos-chatgptx make toolchain`, then export that `THEOS` for every build. |
| `missing tool: …` from `make deps` | Install it (`brew install cmake`, Node.js 20+), or rerun `make toolchain`, which installs `ldid`, GNU `make` and CMake. |
| `source drift` from `extract.mjs` | The pinned chatgpt.com files changed or are missing (see building.md). |
| `Refusing to downgrade` | A newer build is installed. Build again; build numbers only go up. |
| `Prior install has an unresolved outcome` | Run `make phone-check PHONE_ARGS='--package … --launch'` to reconcile. |
| `App reported service stop` | A rate limit or security challenge. Stop live work and investigate offline. |
| Home screen instead of the app | The app crashed. Check the device log; a crash shows as the Home Screen in screenshots. |
