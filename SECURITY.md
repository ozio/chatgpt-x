# Security

ChatGPT X signs in to a real ChatGPT account and keeps its session on the
device, so problems that could expose a session, a password, conversation
content or a paired Codex computer matter.

## Reporting a problem

Report it privately through GitHub:
[**Security → Report a vulnerability**](https://github.com/ozio/chatgpt-x/security/advisories/new).
Please don't open a public issue for it.

Include the version or commit, the device and iOS version, and the steps.
Never send real tokens, cookies, passwords or conversation content; describe
where they leak instead.

This is a hobby project with no support guarantees (see the [README](README.md)),
but security reports are read first.

## In scope

- the session, cookies and keychain items the app stores, and the sign-in page;
- TLS: certificate checks in the native HTTPS stack and the bundled roots;
- Codex pairing: the device key, the ssh-agent, relay sessions and SSH host keys;
- the development tooling in `scripts/` (device setup, SSH keys, touch input).

## Out of scope

- the ChatGPT service itself: report those to OpenAI;
- iOS 6, jailbreaks and tweaks the device runs (AppSync, OpenSSH): the app
  cannot fix the platform it runs on;
- the default `alpine` root password of a jailbroken device: change it with
  `passwd` (see [docs/device.md](docs/device.md)).
