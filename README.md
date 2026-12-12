<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="ChatGPT X icon">
</p>

<h1 align="center">ChatGPT X</h1>

<p align="center">
  A native ChatGPT client for iPhones and iPads running <b>iOS 6</b>.<br>
  Your ChatGPT account and your chat history on a 2012 iPhone or iPad, in the iOS 6 look.
</p>

<p align="center">
  <a href="https://revivr.sh/"><b>Install on iOS 6</b></a>
  &nbsp;·&nbsp; <a href="https://github.com/ozio/chatgpt-x/releases/latest">Download the .ipa</a>
  &nbsp;·&nbsp; version 1.1.2
</p>

> [!IMPORTANT]
> **ChatGPT X is an unofficial fan project.** It is not affiliated with, endorsed by
> or sponsored by OpenAI. I hold no rights to ChatGPT, OpenAI or their trademarks;
> "ChatGPT", "OpenAI" and the OpenAI logo belong to OpenAI.
>
> **Use this code at your own risk.** OpenAI's internal ChatGPT and Codex APIs
> can change without notice and break features in this app. Using these APIs
> from a third-party client may violate OpenAI's terms and could lead to account
> suspension or termination. See [OpenAI's Terms of Use](https://openai.com/policies/row-terms-of-use/).
>
> The project is a hobby experiment, not a product: no support, no guarantees, and
> not meant for real-world use. It is completely free and always will be. The repository has no
> assets or strings taken from the official app and no decompiled code. The code
> and texts were written from scratch. The icon is a new drawing in the iOS 6 style
> of the OpenAI logo.
>
> If OpenAI finds that this project breaks its rules, the repository will be taken
> down at their first request.

<!-- English interface. iPhone 5 on iOS 6.1.4, iPad 4 and iPad mini on iOS 6.1.3 -->
<p align="center">
  <img src="docs/images/screenshots/chat.png" width="200" alt="Chat on iPhone">
  <img src="docs/images/screenshots/menu.png" width="200" alt="Side menu on iPhone">
  <img src="docs/images/screenshots/voice.png" width="200" alt="Voice conversation on iPhone">
</p>
<p align="center">
  <img src="docs/images/screenshots/ipad-code.png" width="200" alt="C ring buffer with syntax highlighting and a wraparound table">
  <img src="docs/images/screenshots/ipad-image.png" width="200" alt="Generated illustration of a record shop inside a cassette in the iPad image viewer">
  <img src="docs/images/screenshots/ipad-band.png" width="200" alt="LADYBABY listening guide with a group photo and Japanese song titles">
</p>
<p align="center">
  <img src="docs/images/screenshots/ipad-new-chat.png" width="300" alt="New chat on iPad">
  <img src="docs/images/screenshots/ipad-chat.png" width="300" alt="Chat on iPad">
</p>

## What it can do

ChatGPT X is the full ChatGPT, not a chat box on top of an API key. You sign in
with your normal ChatGPT account, and the app talks to the same service as
chatgpt.com: no API key, no developer account and no Mac or proxy in between.

Chats and history, models and reasoning, web search, voice, files and images,
projects, the Library and GPTs, tasks, memory, account settings and Codex. The
[feature matrix](docs/feature-matrix.md) lists every feature and how it compares
with the official iOS app.

## How it works

- **App.** Objective-C with manual memory management and its own UIKit component
  library, built with Theos and the iOS 6.1 SDK for armv7.
- **ChatGPT and Codex.** The app uses your ChatGPT session to call OpenAI's
  internal ChatGPT and Codex APIs directly, not the public OpenAI API or the
  Codex SDK. A paired computer is reached through OpenAI's relay, or over SSH
  with libssh2.
- **Sign-in and networking.** [Web Port](https://lululab.net/), lululab's port of
  a modern WebKit engine to iOS 6, shows the sign-in page and web content. Native
  HTTPS uses Mbed TLS and a bundled root certificate store.
- **Voice.** Realtime voice uses WebRTC with Opus audio.

## Compatibility

We tested ChatGPT X 1.1.0 (build 364) on an iPhone 5 and a first-generation
iPad mini. On both devices, the app launched after an update, kept the existing
session, loaded chat history and received a live reply in a temporary chat.
On the iPad mini, we also verified that build 365 launched after the update
and showed the developer name in the About section.

| Device | iOS | What we checked |
|---|---|---|
| iPhone 5 | 6.1.4 | Portrait layout, Russian UI and keyboard. On 1.1.1 test build 371 we checked live chat, code, tables, photos, image generation, Mermaid, math, PNG download and voice. Release build 372 kept the session and opened a saved image and diagram from history. |
| iPad mini (1st generation) | 6.1.3 | Chat list beside the conversation in landscape. In portrait, the same reply and message field were visible in a single column. |
| iPhone 4 | 6.1.3 | Updated from build 31 to 1.1.0 (build 365) and reached the sign-in screen. Sign-in and chat remain untested on this device. |
| iPad (4th generation) | 6.1.3 | Signed in and received a live reply in landscape (build 365). In portrait on test build 369, verified live replies with code, tables, photos, Mermaid diagrams and math, image generation, a PNG download and a voice conversation with transcript. Release build 370 kept the session, reopened a saved chat and loaded Answers and Devices and sessions. |
| iPad (1st generation) | 5.1.1 | Unsupported. ChatGPT X requires iOS 6.0 or later. |
| Other armv7 iPhones, iPads and iPod touch | 6.0–6.1.6 | Untested |

## Installing

ChatGPT X is not signed by Apple, so the device needs a jailbreak.

1. **Jailbreak the device.** On iOS 6.1.3–6.1.6 the usual untethered tool is
   [p0sixspwn](https://theapplewiki.com/wiki/P0sixspwn).
2. **Install from Cydia:**
   - **AppSync Unified** from Karen's repo `https://cydia.akemi.ai/`. It lets iOS
     install apps that are not signed by Apple and adds the `appinst` command.
   - **OpenSSH.** Codex needs it to pair a computer (see [Limitations](#limitations)),
     and it lets you install the app from a computer. Safari installation works without OpenSSH.
3. **Install the app.** Open [revivr.sh](https://revivr.sh/) on the device in
   Safari, tap **Install**, confirm the iOS prompt and wait for the icon on
   the Home screen to finish installing. If the button is missing or installation
   fails, download the IPA from [Releases](https://github.com/ozio/chatgpt-x/releases/latest)
   and use Filza or copy it to the device and run `appinst <filename>.ipa` over SSH.
4. **Sign in.** Open ChatGPT X and tap **Log in**. The ChatGPT sign-in page opens
   inside the app: use email and password, Google or a phone number. Your password
   and codes go only to that page, and the app keeps the session in the device's
   keychain.

**Updating.** Keep the installed copy and finish any active sends or drafts
first. On an iPhone 5 with iOS 6.1.4, installing build 373 over 372 from Safari
preserved the signed-in session. Use Safari to upgrade from 1.1.1 or earlier.

Builds from this source also check [revivr.sh](https://revivr.sh/chatgpt-x/latest.json)
on launch and when returning after 24 hours, without sending account details,
cookies or device IDs. Choose **Install**, **Later** (next launch) or
**Skip This Version** (until the next version).
To check manually, go to **Account → About → Check for updates**. Installation
requires your confirmation in iOS. See [Updates and releases](docs/updates.md).

To build and install from source instead, see [Building](#building).

## Limitations

**Codex pairing lasts until the device restarts.** Pairing a computer registers
a device key with OpenAI that must never leave the device: the app may sign with
it, but must not be able to read or copy it. Current iPhones keep such keys in
the Secure Enclave, a separate security chip. Devices that run iOS 6 have no such
chip, and iOS 6 has no API for hardware-protected keys. ChatGPT X therefore
leaves the key to OpenSSH's `ssh-agent`: the agent creates the key, keeps it only
in its memory and signs for the app. Nothing writes the key to disk, so it is gone
after a restart and the computer has to be paired again. A Codex connection over
SSH is not affected. Details: [docs/codex-connection.md](docs/codex-connection.md).

**Never on iOS 6.** These features need parts of iOS that version 6 does not
have, so they will not come to ChatGPT X:

- Sign in with Apple and passkeys.
- Face ID and Touch ID. Locked chats use the PIN instead.
- Siri, Shortcuts, widgets, Live Activities, CarPlay, Handoff, Spotlight, the
  Share menu and iMessage stickers.
- Screen sharing in voice conversations, Apple Health and Apple Wallet.

## Building

You need a Mac with Apple Silicon, full Xcode, Homebrew, Python 3.9+ and
Node.js 20+.

```bash
make toolchain     # once: Theos, the iOS 6.1 SDK and an armv7 linker
make deps          # once: pinned third-party libraries
make phone-build   # build ChatGPTX.ipa
make test          # offline checks
```

To install on a connected device during development, set it up once with
`make phone-setup`, then run `make phone` to build, install and check the app over
USB. [docs/development.md](docs/development.md) is the full guide;
[docs/building.md](docs/building.md) lists every build input.

## Documentation

| Document | For |
|---|---|
| [docs/development.md](docs/development.md) | Toolchain, the build-and-install loop, kit gallery, troubleshooting |
| [docs/building.md](docs/building.md) | Every build input and release builds |
| [docs/device.md](docs/device.md) | Device setup and the USB install tooling |
| [docs/testing.md](docs/testing.md) | Offline, device and live checks |
| [docs/feature-matrix.md](docs/feature-matrix.md) | What the app can do, feature by feature |
| [docs/message-rendering-map.md](docs/message-rendering-map.md) | How the official iOS app renders messages |
| [docs/README.md](docs/README.md) | Index of the implementation guides |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Project layout, rules, commits and pull requests |
| [AGENTS.md](AGENTS.md) | Instructions for AI agents |
| [SECURITY.md](SECURITY.md) | Reporting a security problem |

## Contributing

Contributions are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## License

The code in this repository is released under the [MIT License](LICENSE).
Third-party components keep their own licenses, listed in
[THIRD_PARTY.md](THIRD_PARTY.md).
