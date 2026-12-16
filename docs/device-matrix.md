# ChatGPT X hardware test matrix

Inventory snapshot · 2026-12-16. The iPhone 4s and iPhone 4 were checked over USB in sequence.
A saved USB profile identifies a previous configuration. Recheck it before
installing anything. [Device tests](device-tests.md) records results by build.

## Inventory

| Device | Product type | Last known iOS and build | Evidence | Baseline and constraints |
|---|---|---|---|---|
| iPhone 4 | iPhone3,1 · N90AP | 6.1.3 (10B329) | USB | 432 passed sign-in and a temporary chat. 435 retained the session. |
| iPhone 4s | iPhone4,1 · N94AP | 9.3.6 (13G37) | USB after restore | Activated and paired. Local 431 passed sign-in and temporary chat. Build 429 was tested on 8.4.1 before the erase. |
| iPhone 5 | iPhone5,2 | 6.1.4 (10B350) | Saved profile | **Keep OS and data.** Phone reference for upgrades, keyboard, media and voice. |
| iPad 1 | iPad1,1 | 5.1.1 (9B206) | USB audit on Dec 14 | Below the release minimum of 6.0. Separate port research only. No launch result. |
| iPad mini 1 | iPad2,5 | 6.1.3 (10B329) | Saved profile | **Keep OS and data.** Tablet reference for rotation, navigation and draft preservation. |
| iPad 4 | iPad3,6 | 6.1.3 (10B329) | Saved profile | Previous live chat and voice checks. Preserve this baseline before considering 10.3.4. |

## Coverage by OS

Each cell gives a representative firmware target. **Base** means last known,
**keep** excludes resets and OS changes, **prior** is a previous configuration, **next** is a proposed test
on a different OS, and **later** is optional. A dash excludes the combination
from this plan. Targets indicate firmware availability for the model, without
any guarantee of installation, jailbreak, activation or rollback.

| Device | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|
| iPhone 4 | — | Base 6.1.3 | Next 7.1.2 | — | — | — |
| iPhone 4s | — | Later 6.1.3 | Later 7.1.2 | Prior 8.4.1 | Base 9.3.6 | — |
| iPhone 5 | — | Keep 6.1.4 | — | — | — | — |
| iPad 1 | Research 5.1.1 | — | — | — | — | — |
| iPad mini 1 | — | Keep 6.1.3 | — | — | — | — |
| iPad 4 | — | Base 6.1.3 | Later 7.1.2 | Later 8.4.1 | Later 9.3.5 | Next 10.3.4 |

Firmware references for [iPhone 4 GSM](https://ipsw.me/iPhone3,1),
[iPhone 4s](https://ipsw.me/iPhone4,1) and [iPad 4 Global](https://ipsw.me/iPad3,6).
Reconfirm the tablet profile over USB. The
[Wi-Fi iPad 4](https://ipsw.me/iPad3,4) stops at 10.3.3.

## Run order

1. Continue with iPhone 4 after the 4s run on 9.3.6. Use the same
   candidate IPA across the five eligible devices. Follow with both
   protected references and the iPad 4.
   Mark a missing installer as blocked. Keep the existing app and draft.
2. Before any OS change, verify the exact variant, backup and recovery of
   data, current firmware tickets and a usable return path for that exact
   device and build. Record verification separately from backup creation.
   Check activation and app installation options on the destination.
   Leave the device as is if rollback remains uncertain.
3. Prioritize 4s on 9.3.6 for the startup complaint, iPad 4 on 10.3.4
   for the splash-screen exit, then iPhone 4 on 7.1.2 for the coverage gap.
   Repeat the same IPA and scenarios. Add the optional cells when they
   help separate hardware, OS and tweak effects.

An iPad run cannot close the iPhone 5 / H3lix report. The iPod touch 4
login exit, iPhone 3GS WP05 on 6.1.6 and iPhone 5s startup report need
external confirmation. The release minimum 6.0 also lacks a baseline.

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
| 4s · 8.4.1 | pending | pending | pending | pending | pending | pending | pending |
| 4 · 6.1.3 | pending | pending | pending | pending | pending | pending | pending |
| 5 · 6.1.4 | pending | pending | pending | pending | pending | pending | pending |
| mini · 6.1.3 | pending | pending | pending | pending | pending | pending | pending |
| iPad 4 · 6.1.3 | pending | pending | pending | pending | pending | pending | pending |
| 4s · 9.3.6 | pending | pending | pending | pending | pending | pending | pending |
| iPad 4 · 10.3.4 | pending | pending | pending | pending | pending | pending | pending |
| 4 · 7.1.2 | pending | pending | pending | pending | pending | pending | pending |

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
