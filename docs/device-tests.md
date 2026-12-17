# Device tests

See the [hardware matrix](device-matrix.md) for planned coverage and the per-build checklist.

These results cover specific builds. A device listed here may not have been
retested on the [latest release](https://github.com/ozio/chatgpt-x/releases/latest).

## iPhone 4 · iOS 6.1.3 (10B329)

**A2 · 2026-12-18, public 436.** The connected iPhone3,1 still ran
6.1.3 (10B329). Its installed executable matched the published 1.1.14 IPA.
Before launch, seven distinct historic watchdog reports were available,
the latest dated Dec 16. None of six low-memory logs named ChatGPT X.
Archived Documents and Library before the run. With AppSync Unified 116.1
and Substrate installed, the first foreground sample was at 1.6 seconds.
At 26.6 seconds the app was restoring the session. At 35.7 seconds it
showed a new chat and empty composer. These are USB screenshot samples
relative to the launch request, not precise transition timestamps.

**A2 · local 442.** After Home the 436 marker was disarmed in the app
phase. Upgraded in place and verified 59 files against the IPA. The
first foreground sample was at 1.6 seconds. At 33.1 seconds the new chat
was visible with no incident prompt. WebPort and the JavaScript probe
passed with system hooks. The receipt matched the active process and
showed the retained session, empty composer and no active send.

The operator typed and cleared a short draft and pressed Home. The app
disarmed its marker. An initial receipt still showed two characters, so
the tool stopped before terminating the app. On the next read the length
was zero. Resuming the same process confirmed the empty composer in both
the receipt and screenshot. The USB helper then archived the matching
foreground marker during a controlled stop. A different process reached
the new chat by the 30.7-second sample with the session intact. Neither
launch showed CR02 or CR03. The seven app reports and six low-memory
logs were unchanged by content hash. No test message or sign-in attempt.
The long wait for chat remains a performance issue. The two sampled runs
do not establish a speedup.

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

**A1 · 2026-12-18, preflight.** USB confirmed 13G37 and installed
1.1.13 (431). Before opening the app, the USB crash service returned no
ChatGPTX or LowMemory files. None of the three JetsamEvent reports named
ChatGPT X. This does not establish a clean launch. The public 436 IPA
matched the live feed SHA-256 and candidate 438 matched the source snapshot.
Both ZIP integrity checks passed. The first USB SSH check failed before
installation. No app launch or account request in this preflight.

**A1 · public 1.1.14 (436).** Archived Documents and Library before
installing over 431. AppSync Unified 116.0, Substrate 0.9.6301 and Safe
Mode 0.9.6006 were present. Verified 59 installed files against the
published IPA. Two launch failures produced CR01 on subsequent launches.
The second icon launch produced an iOS crash report with EXC_BAD_ACCESS
(SIGSEGV) on thread 0, UIKit and libdispatch below the signal handler.
The engine had reported ready with bundled WebPort and system hooks.
The two launch checkpoints read 13 and 9 seconds without a memory
warning. Neither value measures the exact crash time. Opening the CR01
screen is a recovery check only. A URL launch did not start the app.

**A1 · experimental 440.** Kept the same three packages installed.
The app selected the bundled provider for a cold engine. WebPort reached
ready. The icon launch failed at the same invalid address with the same
UIKit and dispatch frames as 436. CR01 appeared at the next launch. This
rules out changing only the selected hook provider as a sufficient fix.
The provider change was removed.

**A1 · experimental 441.** Waiting until the application delegate to start
the entire engine produced WP13. The bootstrap log showed two TLS images,
both loaders, zero engine images and no WebView origin. The JavaScript
probe never ran. Keep engine loading before UIApplicationMain.

**A1 · local 442.** Restored pre-main engine loading and moved only the
WebCore bridge to the beginning of the launch delegate on iOS 9+. All
59 checked files matched the candidate IPA. With the same three packages
as 436 the first icon launch reached chat. The receipt matched the running
process, with authentication retained, an empty draft and no active send.
WebPort reported 10 engine images, both TLS libraries, modern JavaScript
support and 24 bridge entries using the system provider. After Home and
termination from the app switcher, a second icon launch reached chat.
A different process ID and its current receipt confirmed a cold launch.
Both runs used the retained account without sending a test message.
AppSync, Safe Mode and Substrate were then removed. The system library
was absent and the package list matched the original configuration.

A third cold start reached chat with the bundled provider. The receipt
matched the new process, with authentication retained, no active work and
an empty draft. The same 10 engine images, two TLS libraries, JavaScript
probe and 24 bridge entries were confirmed. The operator opened and
dismissed the model picker and focused the composer with the keyboard
visible. No 442 crash log was present. Emoji entry, sending and outgoing
bubble placement were not retested. Repeat with a release IPA before
closing the public issue. No iOS 10 hardware result yet.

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

**A3 · 2026-12-18, iPhone5,2 (10B350).** The installed executable
matched public 1.1.10 (413). Archived Documents and Library before
launch. The automatic update prompt offered 1.1.14 (436), matching the
live feed. Selected Later. The original manual check on 1.1.8 remains
unverified. Installed local 442 over 413 via USB with AppSync 116.0
and Substrate 0.9.6301. Verified 59 files and the retained session.
WebPort passed its JavaScript check with system hooks.

Enabled Temporary chat using native touch on Latest · Instant (Auto).
Focused the composer with the system keyboard visible and inserted the
fixed emoji sample through the development window driver. One native
Send tap produced one visible request and one completed reply. Both
bubbles fit above the keyboard. No format error appeared. The draft
cleared and sending and uncertain were false. Returned to an empty
ordinary chat. All eight existing app logs and eight low-memory logs
were unchanged by hash. No firmware or system package changes.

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

## iPad mini 1 · iOS 6.1.3 (10B329)

**2026-12-18 · iPad2,5 · 365 → local 442.** Verified the private
archive before updating in place. The signed-in session and saved chat
survived. Substrate and AppSync stayed installed. No system WK26 or
STBridge dylibs were found. The bundled engine reported ready with
system hooks and modern syntax. No WP05 in this configuration.

In a new temporary chat on Latest · Instant (Auto), the emoji draft
matched its SHA-256 before rotation, in landscape with the Chats pane
visible, and again in portrait. Focus and temporary mode survived.
One Send tap in portrait produced two visible bubbles and a completed
reply. No format error or uncertain send. Returned to an empty ordinary
chat. In landscape the docked keyboard left 305 pt above the composer.
The full empty state clipped the explanation and obscured the switch.

**Local 444.** Switched to the existing compact view when the full
tablet layout exceeds the room above the composer with the keyboard up.
The Empty gallery sweep passed in light and dark. The in-place upgrade
retained the session. In portrait the switch remained visible with the
keyboard up. No additional message sent. Eight existing app logs were
unchanged by hash, with no low-memory or jetsam reports.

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

## Field reports to reproduce · 1.1.14 (436)

These are reports, not unique devices or passes on lab hardware. At 08:37
JST on 2026-12-17 the collector had 14 CR01 reports with SIGSEGV in
`launch` (six on 9.3.5, four on 9.3.6, one on 10.3.3 and three on 10.3.4).
The [4s report](https://www.reddit.com/r/LegacyJailbreak/comments/1yjzqi3/comment/19u7kl1r7vbgj/)
matches an entry in this group. The phase starts after the bootstrap
attempt and covers the first coordinator start. It does not identify a
stack frame. Compare cold launches with and without an installed but
inactive system WebPort and record the selected engine and system crash
stack. The older iPhone 5 crash log from build 380 predates this group.

The [3GS screenshot](https://www.reddit.com/r/LegacyJailbreak/comments/1yjzqi3/comment/19u7lyjyjkwxx/)
shows CR02 in `launch` on 6.1.6. Check that the first frame appears before
database and composer setup, then check activation and a pending chat URL.
CR02 alone cannot distinguish a watchdog kill from manual termination.
The collector's 8.4.1 CR02 occurred earlier, in `webport`. A separate
7.0.3 CR03 followed a memory warning. Neither establishes a launch crash.

The [iOS 6 text send complaint](https://www.reddit.com/r/LegacyJailbreak/comments/1yjzqi3/comment/19u6p6bvo8nuo/)
describes S1 in both new and existing chats. There was no SM01 for build
436 in this sample. Replay mixed error statuses offline first. Never
resubmit a message to resolve an uncertain delivery.

### GitHub follow-up · 2026-12-17

- [#1](https://github.com/ozio/chatgpt-x/issues/1) reports a 4s launch
  crash on 8.4.1 with 1.1.8. No stack or report ID ties it to the later CR02.
- [#2](https://github.com/ozio/chatgpt-x/issues/2) and
  [#3](https://github.com/ozio/chatgpt-x/issues/3) are the same reporter's
  iPad 2 on 6.1.3. Both reports show only WK26 preloaded on builds 411
  and 413. Retest with the dormant loader checks introduced in 416 before
  changing WebPort settings. No successful retry is confirmed. For the
  separate update complaint, the offline check accepts 401 → 411 → 413.
- [#4](https://github.com/ozio/chatgpt-x/issues/4) matches an existing
  4s SIGSEGV report above. The user installed build 436 with 3uTools.
  The last checkpoint was 11 seconds into startup. Compare with a native
  crash stack from that build before attributing the crash to installation.
