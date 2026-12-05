# End-to-end checks on the device

`make e2e` drives ChatGPT X on a set-up iOS 6 device (see [device.md](device.md))
through its main flows with offline fixtures, and checks the app's state after
each step.

```bash
make e2e                                 # every scenario
make e2e ONLY=chat-models                # one scenario
make e2e ONLY="codex voice"              # several
python3 scripts/e2e.py --list            # scenario names
```

## What a run does

1. **Builds an acceptance package**: the app plus the fixtures in `tests/`
   (`scripts/build-chat.py --acceptance`). Ordinary builds contain none of them;
   the build checks that.
2. **Installs it** over the current app with the usual deploy safeguards: the
   session and the data stay, and the data is backed up to the run folder
   first. If the app holds an unsent draft, the run stops before installing:
   keep the text somewhere and clear the draft first. The install writes a
   one-time key that turns on the in-app acceptance actor
   ([CGXChatAcceptance.m](../ios/chat/CGXChatAcceptance.m)).
3. **Runs the scenarios.** The driver writes a command to
   `Documents/ChatUIAcceptanceCommand.json`, the actor answers in
   `ChatUIAcceptanceResult.json`. Every action needs a fresh observation of the
   screen, so the driver acts only on controls that are visible. Each step
   takes a screenshot.
4. **Puts the conversation back.** Scenarios leave a fixture or a synthetic
   conversation in front, and an install reopens whatever is in front, so the
   driver opens the conversation that was in front before the run (or a new
   empty one).
5. **Installs the ordinary app again**, which removes the key, and checks that
   the app comes back signed in.

Output goes to `.artifacts/e2e/<time>/`: `report.json` with every scenario's
state and errors, the screenshots, and the deploy checkpoints.

## Account safety

Every conversation step runs inside a fixture with a local backend. The driver
refuses to type into or tap the composer unless a fixture is open. Nothing is
sent to the service. The only account traffic is what any launch does with the
existing session (restoring it, listing history, reading the open
conversation), twice per run, plus one read of that conversation when it is
put back. A rate limit,
security challenge or sign-in prompt ends the run.

The run never signs in or out: the `launch` scenario's sign-out is a UI-only
rehearsal that keeps the session. Sign in by hand before the first run.

## Scenarios

| Scenario | Fixture | Checks |
|---|---|---|
| `launch` | none (the signed-in app) | conversation screen, side menu, the welcome screen in a UI-only sign-out rehearsal, the session summary restored |
| `chat-models` | `tests/chat-models-device` | composer, send, answer; pending and refused generation reach a local backend |
| `conversation-media` | `tests/conversation-media-device` | the production conversation with code, image, file and playback parts, scrolled into view |
| `operation-controls` | `tests/operation-controls-device` | send with a finished, refused and thinking generation; inline code rendering |
| `codex` | `tests/codex-ui` | task, plan, approval, files, goals, policy, subagents, history and pairing screens on a fixture backend |
| `voice` | `tests/voice-realtime-device` | the voice screen on a synthetic runtime: speaking, interrupt, mute, paused, sound, end; no microphone |
| `long-chat` | a synthetic local conversation | 400 messages open and render |

## Adding a scenario

1. If the flow needs a backend, add a fixture under `tests/<area>-device/` and
   list its files in `scripts/build-chat.py` (acceptance sources) and its marker
   strings in the ordinary-build check there. Expose `Open`, `State`, `Close`
   and the actions it needs, and route them in `CGXChatAcceptance.m`.
2. Give the controls the scenario taps an `accessibilityIdentifier` starting
   with `chat.`; the actor only acts on those.
3. Add a `scenario_<name>(actor, log)` to `scripts/e2e.py` and register it in
   `SCENARIOS`. Use `actor.act()` for every action, record what you check in
   `log`, raise `Failed` on a wrong state, and close the fixture in `finally`.
4. Run it alone (`make e2e ONLY=<name>`) on the device and look at the
   screenshots.
