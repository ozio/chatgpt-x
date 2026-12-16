# Device tests

See the [hardware matrix](device-matrix.md) for planned coverage and the per-build checklist.

These results cover specific builds. A device listed here may not have been
retested on the [latest release](https://github.com/ozio/chatgpt-x/releases/latest).

## iPhone 4s · iOS 8.4.1 (12H321)

**Local build 429, 2026-12-16.** The upgrade retained the active account.
After removal of the three installer packages, WebPort started with bundled
hooks. On the handset, the development window driver enabled Temporary chat,
focused the composer, inserted a fixed sample with an emoji and verified that
the composer contained ten UTF-16 units. Two changed frames were rejected
before dispatch. One tap on Send submitted one message. A reply was visible,
the draft cleared and both sending and uncertain were false. The keyboard
itself was outside the captured window. No fresh sign-in was attempted.

Separate armv7 processes passed the synthetic SM01 check, read a synthetic
CR01 marker once and confirmed it was absent on the next run. Three parser
runs delivered 151 snapshots in 10 batches each. These checks do not cover
the upload UI, live network interruption or a crash in the running app.

**Local builds 427–428, 2026-12-16.** Cold launch and session restoration
passed after removing AppSync, Safe Mode and Substrate. The development
window driver opened the model picker and scrolled the list on both builds.
On 427 the list contained two identical Instant labels. On 428 the same
account showed Instant and Instant (Auto) with the latter checked, and
the Back button returned to the chat. The temporary chat toggle and composer
focus worked. Programmatic insertText on 428 changed the visible text but
left the composer state empty. No request was submitted on these builds.

**Local build 426, 2026-12-16.** Updated 425 in place, verified 59 files,
then removed AppSync, Substrate and Safe Mode before cold launch. The bundled
hooking library loaded, WebPort reached ready and the authenticated session
returned to idle. The development window capture showed New chat, Latest ·
Instant and an empty composer at 640×960. No new ChatGPT X crash file appeared
during observation. System capture, app switcher appearance, touch automation,
a fresh login and live send remain unverified on this build.

**Local build 425, 2026-12-16.** Updated 411 in place with AppSync
Unified 116.0 and Cydia Substrate 0.9.6301. The installer changed the data
container path. The build and 59 installed files matched the IPA. WebPort
reached ready with the system hooking library. The running process reported
an authenticated, idle session. No message was sent. The system screenshot
was a solid black frame even after removing the app's inactive-window cover.

A separate armv7 replay on this phone delivered all 151 snapshots in 10
batches in three runs. The 700-append fixture took 174.6–177.0 ms of CPU
time. These are offline parser results, independent of network and UI time.

**1.1.9 (build 411).** We installed the release IPA using AppSync Unified.
WebPort reached the ready state with Cydia Substrate installed. After
removing AppSync Unified and Cydia Substrate, we cold-launched the same
binary and verified that WebPort loaded its bundled hooking library.
The tester signed in and sent a message. We could not reproduce the
reported startup crash on this phone.

AppSync Unified is still required to install or update the IPA. On this
device, iOS rejected the initial installation without it (0xe800801c).

## iPhone 5c · iOS 10.3.4

The [1.1.9 release notes](releases/1.1.9.md) record successful checks of
sign-in, chat history, the keyboard, emoji and temporary chats.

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
