# ChatGPT X hardware test matrix

**Next check · A4 · iPad mini 1 on 6.1.3.** Verify landscape on 444 before switching to iPad 4.
[Queue](#run-order) · [Firmware and return paths](device-rollback.md) · [Run sheet](#per-build-worksheet)

Inventory snapshot · 2026-12-16. The iPhone 4s and iPhone 4 were checked over USB in sequence.
A saved USB profile identifies a previous configuration. Recheck it before
installing anything. [Device tests](device-tests.md) records results by build.

## Inventory

| Device | Product type | Last known iOS and build | Evidence | Baseline and constraints |
|---|---|---|---|---|
| iPhone 4 | iPhone3,1 · N90AP | 6.1.3 (10B329) | USB | 442 retained the session across upgrade, Home, resume and a controlled cold restart. |
| iPhone 4s | iPhone4,1 · N94AP | 9.3.6 (13G37) | USB after restore | Activated and paired. Local 431 passed sign-in and temporary chat. Build 429 was tested on 8.4.1 before the erase. |
| iPhone 5 | iPhone5,2 | 6.1.4 (10B350) | USB · 2026-12-18 | **Keep OS and data.** 413 offered 436. Local 442 retained the session and passed one temporary send. |
| iPad 1 | iPad1,1 | 5.1.1 (9B206) | USB audit on Dec 14 | Below the release minimum of 6.0. Separate port research only. No launch result. |
| iPad mini 1 | iPad2,5 | 6.1.3 (10B329) | USB · 2026-12-18 | **Keep OS and data.** 365 → 442 retained the session. Rotation preserved the temporary draft. |
| iPad 4 | iPad3,6 | 6.1.3 (10B329) | Saved profile | Previous live chat and voice checks. Preserve this baseline before considering 10.3.4. |

## Run order

Plan reviewed 2026-12-17. One device at a time. The first pass needs no
firmware changes. Keep the 4s on 9 until the launch investigation is either
resolved or explicitly parked with evidence. The last device of pass A
stays connected for B1 only if its [return checks](device-rollback.md) pass.

**Baseline** is public 1.1.14 (436). **A1–A4 baseline candidate** was local 1.1.14 (442),
SHA-256 `d4148f4b48cb5409a0e34c521e82f48e3eb049ea4b888f4cbc8c60959484ebdc`.
**Tablet layout candidate** is local 1.1.14 (444), SHA-256 `287d8532e72caca9af166bbab37fdf95e8469cc52614a00b614204126678e14d`.
Use that exact IPA until a fix changes it. Record the actual installed
build first. Never install 436 over a newer build. Where a safe in-place
comparison is unavailable, record the missing baseline. A development
launch alone cannot validate the public IPA.

### Pass A · current firmware

| Stop | Connect | Problem to reproduce | Test and exit condition |
|---|---|---|---|
| A1 | iPhone 4s · 9.3.6 | [#4](https://github.com/ozio/chatgpt-x/issues/4), [Reddit](https://www.reddit.com/r/LegacyJailbreak/comments/1yjzqi3/comment/19u7kl1r7vbgj/), CR01 SIGSEGV at launch | Follow the launch comparison below. Require a usable screen, retained session if present, and successful second cold launch. Check emoji focus, picker dismissal and outgoing bubble visibility. |
| A2 | iPhone 4 · 6.1.3 | Prior watchdog in WebCore/UITextView and registry startup, false CR03 after Home | Time first frame and usable composer separately. Verify typing, Home, resume, then a planned stop and relaunch without a spurious prompt. If already signed out, observe the login indicator until page content appears. |
| A3 | iPhone 5 · 6.1.4 **keep** | Narrow-screen control for [unknown_wire_shape](https://www.reddit.com/r/LegacyJailbreak/comments/1yjzqi3/comment/19u38yyeftw3m/) and [#2](https://github.com/ozio/chatgpt-x/issues/2) update detection | Check the feed before upgrading. Compare the offered build with live metadata. Cancel the installer. Verify in-place session retention, keyboard and one text send with the default model. A completed reply clears the draft once. |
| A4 | iPad mini 1 · 6.1.3 **keep** | [Tablet format error](https://www.reddit.com/r/LegacyJailbreak/comments/1yjzqi3/comment/19u2rameeez0h/), A5 comparison for [#2](https://github.com/ozio/chatgpt-x/issues/2) and [#3](https://github.com/ozio/chatgpt-x/issues/3) | Record WK26 and TLS state as found. Require launch without WP05, rotate with a synthetic draft and focused keyboard, check sidebar and selection, send once in a new temporary chat. Preserve existing drafts. |
| A5 | iPad 4 · 6.1.3 | A6X control for A4 and B1, update and runtime selection | Repeat A4 with the same model and layout. Record engine, cold launch time, tablet rotation and peak memory on the same offline long reply. Check a local image and audio. Archive the baseline and verify the return ticket before B1. |
| A6 | iPad 1 · 5.1.1 | Below deployment minimum | Skip for app acceptance. Optional inventory only. No supported iOS 6 upgrade or installation of this IPA. |

### Pass B · separate erase decisions

Each row is conditional. A blocked restore never blocks testing another
device on its current OS. Return to the starting OS after each trip unless
another destination has independently passed its checks.

| Priority | Device and trip | Target symptom and pass condition |
|---|---|---|
| B1 | iPad 4 · 6.1.3 → 10.3.4 → 6.1.3 | CR01 on iOS 10, [iPhone 5 splash exit](https://www.reddit.com/r/LegacyJailbreak/comments/1yjzqi3/comment/19u570jyx3mpw/). Repeat A1 launch comparison and A5 rotation. Capture the first 5–15 seconds. Compare with A5 on the same tablet. |
| B2 | iPhone 4s · 9.3.6 → 8.4.1 → 9.3.6 | [#1](https://github.com/ozio/chatgpt-x/issues/1) and the separate CR02 in webport. Time verification and first frame. Confirm the selected engine, login indicator, retained session after relaunch and one reply. Distinguish a signal from an incomplete launch. |
| B3 | iPhone 4 · 6.1.3 → 7.1.2 → 6.1.3 | [Unsupported format on send](https://www.reddit.com/r/LegacyJailbreak/comments/1yjzqi3/comment/19u2vek20po78/). Repeat A3 text-only test. Check Home/resume and memory with the A5 offline fixture. 7.0.3 CR03 is a separate report. |
| B4 | iPhone 4s · 9.3.6 → 6.1.3 → 9.3.6 | [S1 on keyboard send](https://www.reddit.com/r/LegacyJailbreak/comments/1yjzqi3/comment/19u6p6bvo8nuo/) and [WP05](https://www.reddit.com/r/LegacyJailbreak/comments/1yjzqi3/comment/19u3do9krs0xv/). Check WK26 first, then one new temporary chat. Only after confirmed success, one follow-up in that test chat. No voice call needed. |
| B5 | 4s · 9.3.5 or iPad 4 · 10.3.3 | Optional only if A1 or B1 leaves an OS-specific question. Repeat launch comparison, then return. Neither substitutes for testing affected Wi-Fi iPads or 64-bit phones. |

### Launch comparison and handoff

1. **Connect.** Verify one USB device, model, OS build and matching profile
   using [device workflow](device.md). Capture existing crash and low-memory
   logs before relaunch. Check session, draft, active generation and installer.
   Pause on unknown draft state. Preserve the existing app container.
2. **Reproduce.** On A1 and B1 use the public build first where safe.
   Launch from the icon once. Record install method, jailbreak, AppSync,
   Substrate, WebPort/TLS injection, engine origin and hook provider. On
   failure save the matching OS log and binary UUID privately, symbolicate
   against that exact build, inspect the next-launch report once and cancel.
   The recovery screen does not count as a successful cold start.
3. **Fix here.** Replay the failure offline where possible. Change one
   variable at a time. Compare the candidate under the same configuration
   before any optional change to tweaks. Do not remove shared dependencies
   as part of a normal run. If needed, isolate a configuration change on
   the 4s only with a rollback plan and approval. A non-reproduction stays
   open. A fixed launch needs two clean starts including one after Home
   and a controlled stop. Verify actual process exit before timing.
4. **Limit live work.** Per stop, at most one interactive sign-in when
   already signed out and one temporary text send (two total for B4).
   No test send over a draft, automatic resubmission, repeated login or
   live voice generation. Stop on challenges, unusual activity or rate
   limits. On uncertain delivery check history once if safe, record the
   stage and SM01 fields without content, and stop sending.
5. **Hand off.** Update the queue below and [device tests](device-tests.md)
   with build, evidence, remaining blocker, restored state and next device.
   If a fix changes the IPA, rerun the failed step here and flag previous
   affected passes for a final retest on the same candidate. Return the
   device idle, with no pending installation or data transfer. Tell the
   operator which device can be unplugged and which to connect next.

### Queue state

| Stop | State | Next action |
|---|---|---|
| A1 | Startup passed · local 442 | Two cold launches with system hooks and one with the bundled provider. Original package configuration restored. Retest release IPA before closure. |
| A2 | passed · 442 | No watchdog or false CR03. Chat visible by 33.1 s after update and 30.7 s after restart. Investigate startup latency separately. |
| A3 | passed · 442 | Correct automatic offer on 413. In-place USB upgrade and temporary emoji send passed. |
| A4 | 442 send passed · 444 installed | Verify landscape clipping fix with keyboard up. |
| A5 | pending | iPad 4 on 6.1.3. Verify the return ticket before any firmware decision. |
| A6 | skipped | Outside the current release target. |
| B1–B4 | blocked | Complete the per-device return checks and obtain erase approval. |
| B5 | optional | Revisit only after A1 and B1. |

**Candidate retest.** Check the compact empty state with the keyboard on phones on the final IPA. A1–A3 results above are for 442.

**External confirmation needed.** A mini is not the iPad 2 in #2/#3.
A 4 on 6.1.3 does not reproduce 256 MB conditions on iPod touch 4 or
3GS on 6.1.6. The 3GS launch deferral, iPod login exit, iPhone 5/H3lix
on 10.3.4, iPhone 5s on 8 and iPhone 6 on 10.3.3 remain separate.
Do not close reports on the strength of a substitute alone.

## OS transition · 4s · 9.3.6 · 2026-12-16

Erased and restored from 8.4.1 after a fresh backup. USB confirmed 13G37,
baseband 1.0.14 with BBInfoAvailable, Apple activation and successful pairing.
Setup Assistant completed. Cydia and OpenSSH are present. Installed the
development build 431 of 1.1.13 with AppSync Unified 116.0 and verified
59 files against the IPA. Removed AppSync, Safe Mode and Substrate.
The first uiopen request did not produce a running process or a crash
report. Launching from the icon reached the sign-in screen with the
bundled hooks and WebPort ready. No application data was restored.

## Recorded run · iPhone 4 · 6.1.3 · 2026-12-16

| Local build | Launch | Session | Send | Recovery | Layout | Media | Reports |
|---|---|---|---|---|---|---|---|
| 431 · system hook | failed (launch watchdog) | blocked | blocked | pending | blocked | pending | pending |
| 432 · system hook | passed | signed in | temporary chat passed | pending | focus, emoji, reply | pending | pending |
| 433 · system hook | launch timeout during registry setup | blocked | blocked | pending | CR02 screen | pending | actual CR02, isolated CR01–03 |
| 434 · system hook | passed | retained | skipped | pending | new chat | pending | CR03 after planned stop |
| 435 · system hook | passed | retained | skipped | pending | new chat | pending | no prompt after Home |

## Recorded run · 4s · 9.3.6 · 2026-12-16

| Local build | Launch | Session | Send | Recovery | Layout | Media | Reports |
|---|---|---|---|---|---|---|---|
| 431 · bundled hook | icon launch passed | signed in | temporary chat passed | offline parser only | picker, focus, emoji, reply | pending | isolated SM01 and CR01 only |

## Recorded run · 4s · 8.4.1 · 2026-12-16

| Local build | Launch | Session | Send | Recovery | Layout | Media | Reports |
|---|---|---|---|---|---|---|---|
| 425 · system hook | pass | retained | pending | pending | capture blocked | pending | pending |
| 426 · bundled hook | pass | retained | pending | pending | new chat verified | pending | pending |
| 427–428 · bundled hook | pass | retained | pending | pending | picker, scrolling, Back on 428 | pending | pending |
| 429 · bundled hook | pass | retained | temporary chat passed | offline parser only | focus, emoji, reply | pending | isolated SM01 and CR01 only |

[Run details](device-tests.md). All builds reused the existing account. Only 429 sent a live message.

## Per-build worksheet

Copy this table for each candidate. Record date, version, build, IPA digest,
product type, OS build, jailbreak and version, installer, Substrate and
WebPort/TLS injection state, install method and previous app build.
Use pending, pass, fail, blocked or skipped with a reason. Keep unique
identifiers, logs, screenshots and account details out of this document.

| Target | Launch | Session | Send | Recovery | Layout | Media | Reports |
|---|---|---|---|---|---|---|---|
| A1 · 4s · 9.3.6 · 442 | 3 passes | retained | skipped | pending | picker and keyboard passed, emoji and bubble pending | pending | CR01 on 436/440, WP13 on 441 |
| A2 · 4 · 6.1.3 · 442 | 2 passes | retained | skipped | pending | typing and clearing passed | pending | no false CR02/CR03 |
| A3 · 5 · 6.1.4 · 442 | passed | retained | one temporary reply | skipped | keyboard and both bubbles visible | skipped | no new OS logs |
| A4 · mini · 6.1.3 · 442 | passed | retained | one temporary reply | skipped | draft intact, landscape hint clipped | skipped | no WP05 |
| A4 · mini · 6.1.3 · 444 | passed | retained | skipped | skipped | portrait passed, landscape pending | skipped | no new OS logs |
| A5 · iPad 4 · 6.1.3 | pending | pending | pending | pending | pending | pending | pending |
| B1 · iPad 4 · 10.3.4 | pending | pending | pending | pending | pending | pending | pending |
| B2 · 4s · 8.4.1 | pending | pending | pending | pending | pending | pending | pending |
| B3 · 4 · 7.1.2 | pending | pending | pending | pending | pending | pending | pending |
| B4 · 4s · 6.1.3 | pending | pending | pending | pending | pending | pending | pending |

- **Launch** — cold start, time to usable UI, WebPort readiness, background
  and resume. Note the last visible screen and elapsed time on exit.
- **Session** — upgrade in place, reopen history, verify draft and session.
  Check interactive login only on an already signed-out device.
- **Send** — model picker, one temporary text request, streamed reply and
  final state. Record a failure stage without recording conversation text.
- **Recovery** — offline interrupted stream fixture, one history recovery,
  no duplicate sends. Compare long-answer CPU time and peak memory using
  identical fixtures and the same device on both builds.
- **Layout** — keyboard, emoji, long code and tables. Rotate tablets with
  the composer focused and check the sidebar and selection.
- **Media** — saved image, diagram, audio playback and microphone controls.
  Schedule any live voice or generation separately.
- **Reports** — isolated fixtures for SM01, CR01, CR02 and CR03, consent, cancellation,
  one prompt on relaunch and no unsolicited upload. Never crash a daily
  installation deliberately.

Use the [device workflow](device.md) and [testing guide](testing.md).
Set a small live budget per run before starting. Use one device at a time,
reuse existing sessions and stop on account challenges or rate limits.
Keep offline, command-line device probes and full app results separate.
