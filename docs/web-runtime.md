# WebPort and message preparation

The embedded web engine serves interactive sign-in and web features. The
native transport handles session restore, history and message I/O. Message
preparation has its own interface so that the installed web engine and the
request lifecycle can be checked separately.
[Session lifecycle](session-and-recovery.md) · [Message streaming](streaming.md)

## Runtime selection

On the WebPort build, bootstrap runs before `UIApplicationMain`. It identifies
any already-loaded engine, verifies the compatible system WebPort when
available, and can select the verified bundled engine on a clean start.
An incompatible preloaded or partial engine produces a bootstrap failure.
The bundled runtime is part of the IPA. Preserve the pinned inputs, manifest
and integrity checks when changing packaging. The app needs the jailbreak's
hooking support to load that runtime.
[Bootstrap](../ios/webport/CGXWebPortBootstrap.m) · [Build inputs](building.md) · [Runtime pin](../third-party/webport/runtime.json)

A successful load includes checks of image origin and JavaScript capability.
The verification cache accelerates launch while the recorded files and
fingerprints match. Review the engine source and readiness before diagnosing an
interactive login or other web-only screen. [Bootstrap diagnostics](../ios/webport/CGXWebPortBootstrap.m)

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
