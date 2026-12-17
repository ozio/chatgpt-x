# WebPort and message preparation

The embedded web engine serves interactive sign-in and web features. The
native transport handles session restore, history and message I/O. Message
preparation has its own interface so that the installed web engine and the
request lifecycle can be checked separately.
[Session lifecycle](session-and-recovery.md) · [Message streaming](streaming.md)

## Runtime selection

WebPort loads and verifies the engine before `UIApplicationMain`. On iOS 9
and later only the bundled WebCore bridge waits until the app delegate
starts, before app views are created. Recovery launches skip both steps.
Bootstrap identifies
any already-loaded engine first. On iOS 8 and later a new engine always
uses the verified bundled WebPort so the modern WebCore adapter runs even
when a compatible system copy is installed. On iOS 6 and 7 a verified
system copy still takes precedence over the bundled engine.
An unrelated VLC or OpenSSL library by itself does not block startup. A
pre-existing helper outside the selected runtime cannot satisfy its TLS
checks. A verified active system bridge with both TLS libraries can be
reused. With an already running system engine, the loader verifies the
mapped originals, WebView origin and JavaScript support. It can add the
verified bridge alone if missing.

A system tweak can map WK26 or STBridge into ChatGPT X even when the
user has left it disabled. For the standard ChatGPT X process and bundle ID,
bootstrap recognizes a dormant loader only after verifying its original
path and SHA-256, checking for duplicate mappings and checking that the
corresponding runtime is absent. The WK26 override must be absent. For
STBridge both Enabled and Overrides must be absent for both the bundle ID
and the process name. A permission error cannot prove absence. Only the
exact mappings identified at startup are excluded from subsequent checks.
Partial engines and bridges with incomplete TLS still block startup.

The IPA carries separate copies of the loaders with private Objective-C
class names. Both STBridge variants resolve the hooking library through the
same app-local alias. This keeps the selected system library or bundled shim
consistent with the bootstrap decision. Preserve the pinned inputs, manifest
and integrity checks when changing packaging.
[Bootstrap](../ios/webport/CGXWebPortBootstrap.m) · [Build inputs](building.md) · [Runtime pin](../third-party/webport/runtime.json)

A successful load includes checks of image origin and JavaScript capability.
The manifest must describe both loader pairs and all 13 shared native
images. Incomplete or malformed lists produce WP02. The verification cache
must cover the exact 15 paths selected for the current runtime. A cache miss
runs the full verification in a fixed order, starting with WK26 and STBridge. A failed bundled verification is retried on the next
launch. The local bootstrap record includes the failed native file name and
failure category. The filename stays on the device. Starting in 1.1.12,
WP06 can show a fixed component label and a reason. The original reasons are
missing, unreadable, changed during verification, signature region differs,
and checksum mismatch. Newer builds also distinguish a known earlier copy of
WK26 or STBridge (`previous`) and a file shorter than the packaged signature
offset (`short`). A size difference alone cannot identify a particular
installer. The `bytes` field in the manifest describes the input before signing.
Deploy the matching revivr.sh report parser before shipping these two labels. The signature category means that the bytes outside the trailing
signature and its size fields match the packaged image. It cannot identify the
installer or prove who signed the file. Every full hash mismatch still stops
loading. If a check fails before a component is known, WP06 has no detail. Review the engine source and readiness before diagnosing an
interactive login or other web-only screen. [Bootstrap diagnostics](../ios/webport/CGXWebPortBootstrap.m)

## Sending a report after a message failure or crash

**SM01** is available from **Chat actions → Send error report…** after
a failed or uncertain send, even in a new chat without a server ID.
You can also use the report button in the retry or check menu on a failed
message. Review the preview and tap **Send report**. The report action
never sends the message again. The last failure stays in memory for that
chat until a new attempt, a successful check or closing the controller.

The preview shows the stage and last transport step, normalized error,
HTTP status (0 if unavailable), content type category, progress (none,
events or text), stream failure category and dispatch certainty. A history
check can fail after a successful HTTP response to the send. The HTTP
status belongs to the named step. Status 200 alone does not prove delivery.
An interrupted ordinary send with a known conversation and answer ID can
check history once before any text appears. Only a matching, completed
answer can confirm success. Explicit authentication, access, challenge
and rate-limit errors prevent this recovery.

**CR01** is offered on the next launch after a recorded fatal signal.
If the crash happened during startup, the app skips WebPort for that launch
and shows **Send error report…** and **Check for updates**. Fully close
and reopen the app to try the normal startup path. Other recorded crashes
show a confirmation when the app becomes active.

**CR02** means the last launch did not finish. Like an early CR01 it
pauses startup once so a second timeout cannot hide the report screen.
**CR03** means a foreground session ended without a recorded transition
to inactive or background. It offers a report after activation. These
codes indicate interruptions. Neither proves a watchdog timeout, memory
pressure or a crash. A forced stop while active can look the same.

The app keeps a small local record in Caches. It stores the previous
build, iOS version, model, phase and memory-warning flag. The time shown
is seconds since startup at the last checkpoint, capped at 65535. Phase
changes, memory warnings and a 15-second active timer update the record.
A blocked main thread can leave an older value. A recorded fatal signal
takes priority even in the background. Older CR01 records have no time.
The app records no stack, exception text, address or conversation data.
Normal deactivation, background and termination disarm inferred reports.
Missing or corrupt records can leave no report. Each launch consumes the
previous record. Dismissing the prompt sends nothing.

All report types use the same private endpoint and retention as the
startup reports below. Deploy the matching revivr.sh parser before release.

## Reading an error report

If the app cannot open, **Check for updates** under **What to do** lets you
[install a newer build](updates.md#checking-from-chatgpt-x) from the error screen.
To report the error, tap **Send error report…** and review the confirmation.
Only **Send** submits the report. Share the returned report ID in a
[GitHub issue](https://github.com/ozio/chatgpt-x/issues). If the connection fails,
you can retry manually or photograph the screen with another device.

The app sends a single HTTPS POST to `https://revivr.sh/chatgpt-x/reports`
using its native transport and bundled CA roots, independent of WebPort.
Only the error code and the device and app facts listed below are included.
No account data, messages, device name, serial number, cookies, raw error
text or file paths are included. Network intermediaries can see the IP address.
The server stores the report privately for 30 days. It returns a random
reference after saving. Only the server operator can retrieve reports.
On the release Mac, use `~/Projects/revivr.sh/ops/report.sh ABCD-2345`,
substituting the ID supplied by the user.

The screen shows the code and cause first, then what to do. Scroll if needed
to see the rows for the app version and build, the
iOS version, the hardware model, the WebPort source and, when recognized, the
loader error category. WP04 and WP05 can also show the preloaded component
labels after excluding verified dormant loaders. WP06 can include the component and reason. AP05 shows which storage check failed. The same fixed labels are
included in the confirmed report, with no arbitrary library names or paths.
You can attach the photo to a
[public GitHub issue](https://github.com/ozio/chatgpt-x/issues). Check the
photo for personal information first. The app sends nothing automatically.
Keep the full local bootstrap file private because it can contain device paths.

| Code | Where to look |
| --- | --- |
| WP01, WP02, WP06 | Bundled files, manifest or integrity check |
| WP03 | A bundled-only run already has a browser in memory |
| WP04 | Preloaded system engine failed compatibility, origin, TLS or integrity checks |
| WP05 | Incomplete loader, bridge or browser components. Check the preloaded labels |
| WP07 | Private runtime directories and links |
| WP08 | The bundled hooking library loaded without the required function |
| WP09, WP11 | Secure connection library or WebPort loader |
| WP10, WP12 | Library path adapter setup or activation |
| WP13, WP14 | Engine verification or initialization |
| WP15 | No Cydia Substrate and no bundled hooking library (only builds without the shim) |
| WP16 | The bundled hooking library failed to load, or no shim and Cydia Substrate is unusable |
| AP01–AP10 | App services, local storage, session binding or the chat screen |
| AP00 | Unrecognized startup failure |

When recording storage fails (AP04), the chat opens with recording disabled.
The app retains the previous recording reference. When the attachment service
cannot start (AP06), or the Inbox, lock or capacity check fails (AP05), chat
opens automatically without files. A short notice identifies the unavailable
service. Other AP05 failures, including damaged metadata, orphaned files or
incomplete recovery, show the diagnostics screen with **Continue without files**.

In either path, auth, history and text use the existing session and operation journals.
Attachment operations fail before dispatch. A draft with a file cannot be
sent as text alone. File-dependent tools are unavailable. Normal launch
tries the original vault again. Keep the existing app and files installed.

WebPort first tries the device's Cydia Substrate and falls back to the
bundled `CGXSubstrateShim.dylib` when the system library is missing, fails
to load or lacks `MSHookFunction`. With the shim in place, WP08 and WP16 point
to a damaged installation; reinstall the IPA. Installing Cydia Substrate is
another way out, because the app then uses it instead of the shim.

For WP08, WP15 and WP16, **Open package in Cydia** opens the package page
for `mobilesubstrate`. The user reviews and confirms any changes in Cydia.
If the link fails, search for Cydia Substrate manually. Fully quit ChatGPT X
and open it again to rerun the checks. The app never retries a partially
loaded engine in the same process.

For device testing, a developer build with a working engine consumes the
empty file `Library/Caches/CGXPreviewSubstrate.once` in its own container
on the next cold launch. It previews WP15 once before starting the chat.
Release builds omit this fixture. Keep the device's installed libraries intact.

[Startup messages and stable codes](../ios/chat/CGXStartupDiagnostics.m)
map each issue to a suggested action. Keep old codes stable across releases.

During use, shared chat errors show the API error code in brackets. A stage
may precede it, as in `[S1/timeout]`. M1 identifies the model catalog, M2 the
default choice, P1 preparation, S1 streaming, H1 conversation loading or
readback, H2 the chat list and H3 history search. For a support report send
the code and app version. Crop out messages and account details from screenshots.

The chat catalog omits malformed or duplicate model entries. If the default
is missing from the admitted choices, a single admitted Auto model can take
its place. Otherwise, when a choice is required, Send opens the model picker
and leaves the draft in the composer. A model error arriving after Send
but before dispatch also leaves that draft editable. No automatic resend
occurs. An uncertain send still needs reconciliation.

## Preparation boundary

`CGXChatPreparation` is a main-thread, pull-based interface bound to the active
context and attempt. The caller can warm a document and reuse it when allowed.
Each Send consumes its own preparation result. Cancellation, expiry, and
context change invalidate the attempt. The factory selects the implementation
for the detected engine and build target. Stock WebView compatibility is scoped
to its preparation implementation. Interactive sign-in has its own engine
availability check.
[Preparation interface](../ios/chat/CGXChatPreparation.h) · [Factory](../ios/chat/CGXChatPreparationFactory.m) · [Stock compatibility](../third-party/stock-compat/README.md)

## Regression checks

- Check that the IPA contains the runtime resources from the build manifest.
  Compare bootstrap diagnostics for a known engine and a bundled acceptance
  build on a compatible test setup. Confirm engine source and ready state
  before running an interactive scenario.
- Use offline fixtures for stale context, attempt cancellation, invalid output
  and expiry. Check that a warm document cannot supply an expired attempt result.
- Treat runtime verification, the interactive sign-in screen, and native restore
  as separate observations. Test the affected path with the current USB workflow.
  [Device guide](device.md)
