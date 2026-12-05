<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="ChatGPT X icon">
</p>

<h1 align="center">ChatGPT X</h1>

<p align="center">
  A native ChatGPT client for iPhones and iPads running <b>iOS 6</b>.<br>
  Your ChatGPT account and your chat history on a 2012 iPhone or iPad, in the iOS 6 look.
</p>

<p align="center">
  <a href="https://github.com/ozio/chatgpt-x/releases/latest"><b>⬇︎ Download the .ipa</b></a>
  &nbsp;·&nbsp; version 1.0.1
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

<!-- Screenshots: English locale, iPhone 5, iOS 6.1.4 -->
<p align="center">
  <img src="docs/images/screenshots/chat.png" width="200" alt="Chat">
  <img src="docs/images/screenshots/menu.png" width="200" alt="Side menu">
  <img src="docs/images/screenshots/models.png" width="200" alt="Model picker">
  <img src="docs/images/screenshots/voice.png" width="200" alt="Voice conversation">
</p>

## What it can do

ChatGPT X is the full ChatGPT, not a chat box on top of an API key or an SDK. You
sign in with your normal ChatGPT account, and the app talks to the same service as
chatgpt.com: your plan, models, history, projects, memory, voice and Codex. There
is no API key, no OpenAI developer account and no Mac or proxy in between.

- **Chats:** new chats, history and search, streaming answers with stop and
  continue, editing and regenerating, branches, temporary and locked chats, pins,
  archive, sharing links, Markdown, code blocks, tables and citations.
- **Models:** model and mode picker, reasoning effort, deep research, study mode,
  web search, translation.
- **Voice:** realtime voice conversations with interruptions, voice and language
  choice, transcripts, dictation and read aloud.
- **Files and images:** camera and photo attachments, image generation, an image
  library, a full-screen viewer, saving and sharing.
- **Projects, Library and GPTs:** projects with instructions, the Library with
  folders, trash and search, the GPT catalog.
- **Tasks:** scheduled tasks you can create, edit, pause and run now.
- **Memory and personalization:** saved memories, custom instructions, appearance
  (light and dark), English or Russian interface, and a side menu you can
  customise.
- **Account:** email, Google and authenticator sign-in, session restore, devices
  and sessions, privacy controls and locked chat PIN.
- **Codex:** connect a computer over SSH or pairing, or use a cloud environment.
  Run and review tasks, approve actions, read diffs and browse files.

The [feature map](docs/feature-map.md) tracks 539 scenarios from the
official iOS app through version 1.2026.328 and shows which ones ChatGPT X covers.

## How it works

- **App and interface.** The app is written in Objective-C with manual memory
  management and a custom UIKit component library. It builds with Theos and the
  iOS 6.1 SDK for armv7.
- **ChatGPT and Codex.** The app uses your ChatGPT session to call OpenAI's
  internal ChatGPT and Codex APIs directly. It uses neither the public OpenAI API
  nor the Codex SDK. For Codex tasks on a paired computer, the app connects to
  Codex App Server through OpenAI's relay. It can also connect over SSH using
  libssh2.
- **Sign-in and networking.** The app embeds [Web Port](https://lululab.net/),
  lululab's port of a modern WebKit engine to iOS 6, for sign-in and web content.
  Native HTTPS uses Mbed TLS and a bundled root certificate store.
- **Voice.** Realtime voice uses WebRTC with Opus audio.

## Compatibility

| | |
|---|---|
| **Tested on** | iPhone 5 (GSM, `iPhone5,2`), iOS 6.1.4 (10B350), English and Russian interface |
| **iPad** | iPad mini (Wi-Fi, `iPad2,5`), iOS 6.1.3 (10B329): signed in, with the chat list as a column beside the conversation (checked in landscape). Every page of the UI kit gallery is checked in portrait. |
| **Launches on** | iPhone 4 (GSM, `iPhone3,1`), iOS 6.1.3 (10B329). The app starts; the rest is not tested yet. |
| **Should work** | Other armv7 iPhones, iPads and iPod touch on iOS 6.0–6.1.6. Not tested. |

## Installing

ChatGPT X is not signed by Apple, so a stock iPhone or iPad can't install it.
Prepare the device first:

1. **Jailbreak the device.** On iOS 6.1.3–6.1.6 (iPhone 4, iPhone 5, iPad mini and
   others), the usual untethered tool is [p0sixspwn](https://theapplewiki.com/wiki/P0sixspwn).
2. **Install AppSync Unified** from Cydia. Add Karen's repo
   `https://cydia.akemi.ai/`. AppSync lets iOS install IPA files that are not
   signed by Apple.

Then get the app in one of two ways.

**A. Download the release.** Get `ChatGPTX-1.0.1.ipa` from
[Releases](https://github.com/ozio/chatgpt-x/releases/latest) and install it with
`appinst` (it comes with AppSync Unified), Filza or any IPA installer, for example
`appinst ChatGPTX-1.0.1.ipa` over SSH (install **OpenSSH** from Cydia for that). The IPA bundles the third-party components
listed in [THIRD_PARTY.md](THIRD_PARTY.md), including Web Port and the Sentinel
modules that chatgpt.com serves to every browser.

**B. Build it yourself.** Follow [docs/development.md](docs/development.md) and
[docs/building.md](docs/building.md), set the device up once with
`make phone-setup` ([docs/device.md](docs/device.md)), then run `make phone` to
build and install over USB.

Open **ChatGPT X** and tap **Log in**. The ChatGPT sign-in page opens inside the app,
and every method works there: email and password, Google, Apple or a phone number.
You enter your password and codes only on that page. The app keeps the session in
the device's keychain.

## Building

On a Mac with Apple Silicon, full Xcode, Homebrew, Python 3.9+ and Node.js 20+, a
fresh clone builds the IPA with three commands and checks it with a fourth:

```bash
make toolchain     # Theos, the iOS 6.1 SDK and an armv7 linker
make deps          # pinned third-party libraries and two chatgpt.com scripts
make phone-build   # ChatGPTX.ipa
make test          # offline checks
```

See [docs/building.md](docs/building.md) for what each step fetches and builds.

## What's where

```
ios/
  chat/             app controllers: root, conversation, session, Codex screens
  api/              request layer: CGXAPICore and domain providers
  auth/             sign-in page, web session, keychain
  ui/               the UI kit (CGX*), feature screens and kit gallery app
  voice/            realtime voice runtime (WebRTC, Opus)
  webport/          loader for the embedded modern web engine
  localization/     Client.strings (app) and Kit.strings (kit), English and Russian
  standalone/chat-app/   the Theos project that builds ChatGPTX.app
  phone-tools/      small on-device helper used by the install tooling
support/            operation contracts (JSON schemas) shipped in the app; build helpers
scripts/            build-chat.py (build an IPA), phone.py (USB install, screenshots, taps),
                    phone_setup.py (device setup), test.py (offline checks)
tools/              npm build tools; theos/ installs the pinned iOS 6 toolchain
design/             app icon sources; uxui/ is the HTML prototype of every screen
docs/               guides, UI kit catalogue and the feature map
tests/              offline replays and fixtures (make test), acceptance-build fixtures
```

| Document | For |
|---|---|
| [Documentation index](docs/README.md) | Implementation guides and regression checks |
| [docs/development.md](docs/development.md) | Toolchain, everyday build-and-deploy loop, kit gallery, troubleshooting |
| [docs/building.md](docs/building.md) | Every build input and how to get it |
| [docs/device.md](docs/device.md) | Device setup, USB install tooling and its safety rules |
| [docs/testing.md](docs/testing.md) | Offline, device and live checks |
| [docs/feature-map.md](docs/feature-map.md) | All official app features and their status here |
| [docs/ui-kit.md](docs/ui-kit.md), [docs/ui-kit-brief.md](docs/ui-kit-brief.md) | UI kit catalogue and rules |
| [AGENTS.md](AGENTS.md) | Instructions for AI agents |
| [SECURITY.md](SECURITY.md) | Reporting a security problem |

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first. It covers
the project layout, the UI kit rules, commit naming and how to compare behaviour
with the official app.

## License

The code in this repository is released under the [MIT License](LICENSE).
Third-party components keep their own licenses, listed in
[THIRD_PARTY.md](THIRD_PARTY.md).
