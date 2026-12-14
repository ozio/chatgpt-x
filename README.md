<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="ChatGPT X icon">
</p>

<h1 align="center">ChatGPT X</h1>

<p align="center">
  A native ChatGPT client for iPhone and iPad on <b>iOS 6</b>.
</p>

<p align="center">
  <a href="https://revivr.sh/chatgpt-x/"><b>Install on iOS 6</b></a>
  &nbsp;·&nbsp; <a href="https://github.com/ozio/chatgpt-x/releases/latest">Download the .ipa</a>
  &nbsp;·&nbsp; version 1.1.9
</p>

<!-- English interface. iPhone 5 on iOS 6.1.4 -->
<p align="center">
  <img src="docs/images/screenshots/chat.png" width="200" alt="Chat on iPhone">
  <img src="docs/images/screenshots/menu.png" width="200" alt="Side menu on iPhone">
  <img src="docs/images/screenshots/voice.png" width="200" alt="Voice conversation on iPhone">
</p>

## Features

Use your ChatGPT account and chat history without an API key. Talk by voice,
search the web, generate images, work with files or connect to Codex.
[Full feature list](docs/feature-matrix.md)

## Installing

On a jailbroken device with **AppSync Unified**, open
[revivr.sh/chatgpt-x](https://revivr.sh/chatgpt-x/) in Safari and tap **Install**.
Cydia Substrate is optional since 1.1.9: the app uses it when it is installed
and its own hooking library otherwise.

If the app cannot start, tap **Send error report…** to review what will be
sent. After confirmation, revivr.sh stores the error code and displayed
technical details privately for 30 days. You can share the report ID in
[Issues](https://github.com/ozio/chatgpt-x/issues). Reports exclude chats
and account data. [Details](docs/web-runtime.md#reading-an-error-report)

**Login can take a minute or longer.** After you tap **Log in**, the screen may
stay blank while the browser starts. Leave it open until the page loads.

Tested on iPhone 5, iPad mini (1st gen) and iPad (4th gen). On iPhone 4,
we only checked installation and launch.
[Device tests](docs/device-tests.md) · [Manual installation and updates](docs/updates.md)

## Limitations

- Sign in with Apple and passkeys are unavailable on iOS 6.
- [Codex pairing](docs/codex-connection.md#device-key) requires OpenSSH and
  must be repeated after a restart. Direct SSH connections are unaffected.

## About

ChatGPT X is a free, unofficial project with no affiliation with OpenAI.
It uses internal APIs that may change without notice. Using it may violate
[OpenAI’s terms](https://openai.com/policies/row-terms-of-use/) and put your account at risk.

I’ll take this repository down at the first verified request from OpenAI.

[Documentation](docs/README.md) · [Building](docs/development.md) ·
[Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) ·
[MIT license](LICENSE) · [Third-party licenses](THIRD_PARTY.md)
