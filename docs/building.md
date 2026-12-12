# Building ChatGPT X

ChatGPT X is Objective-C with manual retain/release (MRC). It is built with Theos
against the iOS 6.1 SDK for armv7 and links only public iOS 6 frameworks.

From a fresh clone, three commands build the IPA:

```bash
make toolchain     # once: Theos, the iOS 6.1 SDK and an armv7 linker in ~/theos
make deps          # once: fetch and build the third-party inputs into .artifacts/deps/
make phone-build   # build ChatGPTX.ipa (runs `make deps` first, which is quick when nothing changed)
```

Two clones in different folders on the same Mac produce a byte-identical IPA.

## Toolchain

- macOS on Apple Silicon with full Xcode, GNU make (`gmake`), CMake, `ldid`
  (all from Homebrew), git, curl, Python 3.9+ and Node.js 20+.
- Rustup and the pinned nightly compiler with its unmodified standard-library
  source. Install with `rustup toolchain install nightly-2026-08-21 --profile minimal --component rust-src`.
- [Theos](https://theos.dev) at `~/theos`, or set `THEOS`, with the
  `iPhoneOS6.1.sdk` and a legacy cctools/ld64 that can still link armv7 for
  iOS 6. `make toolchain` installs this pinned setup, and `make toolchain-doctor`
  checks it (see [development.md](development.md)).
- `ldid` for fake signing. AppSync Unified on the phone accepts the result.

## Third-party inputs: `make deps`

`scripts/deps.py` fetches every input from its upstream source, checks its
SHA-256 and builds it with the toolchain above. Everything goes to the
git-ignored `.artifacts/deps/`. The first run takes about a minute plus the
downloads (about 90 MB, plus the npm packages) and needs about 600 MB of disk. Later runs only check hashes and rebuild steps whose
recipe changed.

| Step | Input | Used for | Pin | Recipe |
|---|---|---|---|---|
| `tools` | Babel, core-js and other npm tools | Preparing JavaScript for the iOS 6 web view | `tools/package-lock.json` | `npm ci --ignore-scripts` in `tools/` |
| `mbedtls` | Mbed TLS 3.6.7 | Native HTTPS and TLS 1.3 | release tarball and source tree hash in `third-party/pins.json` | `third-party/mbedtls/build.py` with `mbed-user-threaded.h` |
| `sentinel` | Two chatgpt.com JavaScript files | The Sentinel module (below) | URLs and hashes in `third-party/pins.json` | downloaded only |
| `libssh2` | libssh2 1.11.1 on that Mbed TLS | Codex over SSH | tarball hash in `third-party/pins.json` | `third-party/libssh2/build.py` |
| `voice` | libpeer, libsrtp, usrsctp, Opus and a private Mbed TLS | Realtime voice | git commits in `third-party/pins.json` | `third-party/voice/build.py` |
| `pocketsphinx` | PocketSphinx 5.0.4 and the en-US model | Offline dictation fallback | tag, commit and tarball hash in the recipe | `third-party/pocketsphinx/build.py` |
| `md4c` | [md4c](https://github.com/mity/md4c) 0.5.2 (MIT) | Answer Markdown as a syntax tree (`CGXMarkdownDocument`), CommonMark with GFM tables, task lists, strikethrough and math spans | tarball and source tree hash in `third-party/pins.json` | `third-party/md4c/build.py`: armv7 and host archives |
| `iosmath` | [iosMath](https://github.com/kostub/iosMath) 0.9.4 (MIT) and its Latin Modern Math font (GUST Font License) | Typeset formulas in answers (`CGXMathFormula`) | tarball and source tree hash in `third-party/pins.json` | `third-party/iosmath/build.py`: adapts the sources to the iOS 6.1 SDK (no `@import`, generics or nullability), builds an armv7 archive with ARC and a host archive of the parser for tests, copies `mathFonts.bundle`; the app ships the bundle and both licences |
| `merman` | [Merman](https://github.com/Latias94/merman) 0.12.1 | Mermaid diagram layout and native rasterization in answers | `third-party/merman/Cargo.lock` and the pinned Rust nightly | `third-party/merman/build.py`: ARMv7 static archive, iOS 6 compatibility object and licence notices |
| `webport` | [Web Port](https://lululab.net/) by lululab | Modern web engine for sign-in and web pages | packages in `third-party/webport/inputs.json`, result in `runtime.json` | `scripts/webport-bundle.py` |

```bash
make deps-check                       # state of every step: ok, missing, stale or modified
python3 scripts/deps.py voice         # build only some steps
python3 scripts/deps.py --force voice # rebuild a step and every step after it that depends on it
```

`.artifacts/deps/state.json` records, for every step, a hash of its recipe (the
script, its config headers and its pins) and the hashes of what it produced.
`scripts/build-chat.py` refuses to build if any step is missing or its outputs
changed. The voice step compiles `ios/voice/CGXVoice{Peer,Packet,PCM}.c`, so
editing them makes the step stale and `make phone-build` rebuilds it.

Paths of the checkout never end up in the archives or the app: the compilers get
`-ffile-prefix-map=<checkout>=/build`, and archives get zero timestamps
(`ZERO_AR_DATE=1`). A different Xcode (clang) version gives different bytes.

### Patches to upstream code

Each patch is applied by its recipe to an exact upstream preimage. If upstream
code changes, the recipe stops instead of patching blindly.

- **libpeer:** bounds checks for STUN, RTP, RTCP, SDP and SCTP data, cancellation,
  a channel-ready callback, `arc4random` for IDs, an audio-only answer without an
  SDP SSRC and two consent hooks. The full diff is written to
  `.artifacts/deps/voice/compatibility.patch`.
- **libssh2:** `mbedtls_rsa_init` in the in-memory RSA key loader, which threaded
  Mbed TLS needs.
- **PocketSphinx:** explicit unsigned shifts in place of undefined signed
  left shifts (`.artifacts/deps/pocketsphinx/portable.patch`).

### Root certificates

The app's TLS trust store is
`third-party/mbedtls/system-public-roots.pem`, an export of the macOS
public system roots. It contains public CA certificates only and is committed so
that every build gets the same store. To refresh it from your Mac, run
`make roots` and commit the result.

### The Sentinel module

To send a message, chatgpt.com requires the browser to run its Sentinel checks.
ChatGPT X does not reimplement or bypass them. At build time,
`third-party/sentinel/extract.mjs` reads two public JavaScript files that
chatgpt.com serves to every browser. It copies four modules from them unchanged
and wraps them in a small loader. The app then runs these modules in its web view,
exactly as a browser would.

These files are OpenAI's code. They are **not** stored in this repository:
`make deps` downloads them by the URLs and hashes pinned in
`third-party/pins.json`. When chatgpt.com ships new versions, the pins and the
module names in `extract.mjs` must be updated.

## Build

```bash
make phone-build
```

This runs `scripts/build-chat.py`. The script copies every source file it uses
into a snapshot, compiles that snapshot with Theos and adds the resources (web
engine, models, licences, localizations). Then it verifies the Mach-O (armv7,
iOS 6.0 minimum, SDK 6.1, public frameworks only) and writes a deterministic
`ChatGPTX.ipa` to `.artifacts/phone-theos-20261110/ordinary<N>/`.
The IPA uses ZIP Deflate at level 6 and preserves the signed executable and
resource bytes. Archive bytes are reproducible with the same Python and zlib
versions.

These builds write `Documents/ChatUIState.json`, a diagnostics receipt that
`scripts/phone.py install`/`check` and the device tests read. A public release
is built with [`make release`](updates.md), which
compiles the receipt out (`CGX_RELEASE=1`), along with the perf probe and the
acceptance code; the install tooling can't verify such a build.

Each development build gets the next build number (`CFBundleVersion`), counted
from the tracked version and the builds in `.artifacts/`. Build numbers never go down, and the installer refuses to
downgrade.

## Install

See [Device workflow](device.md) for USB installs during development, or the
README for installing an IPA by hand.
