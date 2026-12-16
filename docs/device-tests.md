# Device tests

See the [hardware matrix](device-matrix.md) for planned coverage and the per-build checklist.

These results cover specific builds. A device listed here may not have been
retested on the [latest release](https://github.com/ozio/chatgpt-x/releases/latest).

## iPhone 4 · iOS 6.1.3 (10B329)

**iPhone3,1, 2026-12-16.** Updated 365 in place to local build 431 with
AppSync Unified 116.1 and Cydia Substrate 0.9.6301. WebPort reported ready
using system hooks. iOS terminated launch after about 20 seconds
(`0x8badf00d`, failed to launch in time). The symbolicated main thread
was in WebCore and CoreText while creating the composer's UITextView
from CGXChatConversationController.loadView. This sample identifies the
work in progress at termination, not the cost of each startup stage.

**Local build 432.** After the in-place update, the app displayed the
existing launch image until activation and then attached the chat window.
The first launch reached the sign-in screen and was still in the foreground
after the previous timeout. This run did not reset system font caches.
The sign-in page was initially blank and loaded without a retry. Sign-in
completed. One temporary message with an emoji received a reply. The
composer cleared and the app returned to a new chat on request.
The same launch path targets iPod touch 4, which remains untested.

**Local build 433.** After sign-in, the upgrade hit another launch
watchdog timeout, this time in schema validation during coordinator
initialization. On the next launch the app displayed CR02 with the
previous version and OS. No report was uploaded. An isolated armv7 tool
ran six times with its own cache directory. It verified interrupted
launch, interrupted foreground login, background suppression, signal
precedence and one-time consumption without terminating the user app.

**Local build 434.** Deferring coordinator initialization until after
activation let the upgraded app reach a new chat with the session intact.
The USB installer had stopped 433 with the report screen active. This
produced CR03 for 433, a known planned stop. Pressing Home on 434 cleared
the foreground flag in the local record. No report was sent.

**Local build 435.** After Home and an in-place upgrade, the installed
files matched the IPA. The app was active, authenticated and showing an
empty new chat without another incident prompt. The login content check
was exercised with offline fixtures only. No second login or send.

## iPhone 4s · iOS 9.3.6 (13G37)

**1.1.13, local build 431.** Clean installation after an erase, with Cydia
and OpenSSH. AppSync Unified 116.0, Substrate and Safe Mode were removed
before launch. Opening the app from its icon reached the sign-in screen.
The running process reported WebPort ready with the bundled hooking library.
The reported launch crash did not reproduce on this configuration.

After interactive sign-in, the model picker opened and scrolled, with
Instant and Instant (Auto) listed separately. Back preserved the selection.
The development driver enabled Temporary chat and entered a sample with
an emoji. The blinking caret changed the captured frame and several actions
were rejected before dispatch. One Send tap produced one visible reply.
The draft cleared, with sending and uncertain both false. The window
capture excludes the system keyboard. With the composer focused, the
outgoing bubble was partly above the visible area.

Separate armv7 probes on this phone used synthetic data. The SM01 cleanup
and CR01 read checks passed without uploading reports. Three runs processed
700 patches each (170.3–177.2 ms CPU) and batched 151 snapshots into 10
updates each. These measurements exclude the app UI and network.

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
| iPhone 4 | 6.1.3 | Updated from build 31 to 1.1.0 (build 365) and reached the sign-in screen. See build 432 above for the later live test. |
| iPad (4th generation) | 6.1.3 | Signed in and received a live reply in landscape (build 365). In portrait on test build 369, verified live replies with code, tables, photos, Mermaid diagrams and math, image generation, a PNG download and a voice conversation with transcript. Release build 370 kept the session, reopened a saved chat and loaded Answers and Devices and sessions. |
| iPad (1st generation) | 5.1.1 | Unsupported. ChatGPT X requires iOS 6.0 or later. |
| Other armv7 iPhones, iPads and iPod touch | 6.0–6.1.6 | Untested |
