# Device tests

These results cover specific builds. A device listed here may not have been
retested on the [latest release](https://github.com/ozio/chatgpt-x/releases/latest).

## iPhone 5 · iOS 6.1.4

- **1.1.2, local build 379.** The app kept the signed-in session after the
  upgrade from build 378. Storage showed a cached file. Switching from the
  system language to English, Russian and back persisted across restarts.
  The final revision of build 379 was installed and launched again after
  two schedule display fixes.
- **Update from preview 377 to 1.1.2 (378).** Checked Later, Skip This
  Version and manual installation of the skipped update over Wi-Fi.
  Forcing the preview to quit immediately could lose the skip preference.
  After the upgrade, the executable and Info.plist matched the IPA.
  The existing session and a saved chat opened without signing in again.
- **Safari installation.** Installing build 373 over 372 preserved the
  signed-in session.

## Earlier builds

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
