# Third-party components

The code in this repository is MIT-licensed (see [LICENSE](LICENSE)). The
components below are not stored here, except quirc and the root certificates.
`make deps` fetches and builds them from the sources pinned in
`third-party/pins.json` and component-specific lockfiles (see [docs/building.md](docs/building.md)), and a built
IPA includes their licence texts under `Licenses/`.

| Component | Version | Licence | Used for |
|---|---|---|---|
| [MD4C](https://github.com/mity/md4c) | 0.5.2 | MIT | Markdown parsing in answers |
| [iosMath](https://github.com/kostub/iosMath) | 0.9.4 | MIT | Formula typesetting |
| Latin Modern Math | bundled with iosMath 0.9.4 | GUST Font License | Math font |
| [Merman](https://github.com/Latias94/merman) | 0.12.1 | MIT or Apache-2.0 | Mermaid diagram layout and rendering. Dependency notices are in `Licenses/Merman/` in the IPA. |
| Mbed TLS | 3.6.7 | Apache-2.0 | TLS for native HTTPS and realtime voice |
| libssh2 | 1.11.1 | BSD-3-Clause | Codex over SSH |
| PocketSphinx + en-US model | 5.0.4 | BSD-2-Clause | Offline dictation fallback |
| Opus | 1.5.2 | BSD-3-Clause | Voice codec |
| libsrtp, usrsctp | pinned commits | BSD-3-Clause | Realtime voice transport |
| libpeer | pinned commit | MIT | WebRTC peer connection |
| Public root certificates | macOS system roots, `third-party/mbedtls/system-public-roots.pem` | Public CA certificates | TLS trust store for native HTTPS |
| quirc | vendored in `ios/chat/codex/qr/` | ISC | QR code reading for Codex pairing |
| core-js | 3.51.0 | MIT | JavaScript polyfills for the iOS 6 web view |
| Babel | 8.x (build time only) | MIT | JavaScript preparation |
| [Web Port](https://lululab.net/) by lululab | pinned packages in `third-party/webport/inputs.json` | Belongs to lululab; its WebKit and LibVLC parts are LGPL/BSD | Embedded modern web engine |

## Not included

- No SDK, official ChatGPT IPA, executable, image, sound or localization
  resource from the official app.
- No account data, session tokens, keys or device identifiers.
- The Sentinel JavaScript modules are OpenAI's code. They are read from
  chatgpt.com at build time and are not part of this repository (see
  [docs/building.md](docs/building.md)). The release IPA contains them, as
  every browser that opens chatgpt.com does.

"ChatGPT", "OpenAI" and the OpenAI logo are trademarks of OpenAI. This project
is not affiliated with OpenAI.
