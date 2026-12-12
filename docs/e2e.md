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
| `login-layout` | offline login controller | full-screen web view, centered loading message and wait notice, without starting sign-in |
| `chat-models` | `tests/chat-models-device` | composer, send, answer; pending and refused generation reach a local backend |
| `conversation-media` | `tests/conversation-media-device` | code and image display, verified local WAV download, advancing device playback and stop |
| `operation-controls` | `tests/operation-controls-device` | finished, refused and pending sends, history readback and inline code rendering |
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

## Repeat the core checks on another device

Use a configured USB profile with touch input. Verify the current device, session
and empty composer first. Keep private captures under `.artifacts/`. For the
offline scenarios without Codex, run the following when authorized.

```sh
make e2e DEVICE=ipad4 ONLY="launch login-layout chat-models conversation-media operation-controls voice long-chat"
```

### Optional live pass

Use the existing signed-in session. Agree on a small budget before starting.
An example is four text sends, one image generation and one short voice turn,
in sequence, with no retries. Stop on a service challenge, authentication
failure or rate limit. Skip anything already covered on this account if the
budget is shared across devices.

```sh
python3 scripts/preview-chat-draft.py --device ipad4 code
```

Replace `ipad4` with the connected profile. The script stages one draft in
the deployment handoff file. It cannot send. Open New chat from the menu,
read the draft and check the selected model before tapping Send. Never
replace a user's draft. Wait for the reply actions and check the final
render after history refresh. Use a fresh device screenshot before every
gesture. Coordinates vary by orientation, screen size and Retina scale.

- `code` checks a C block and a table. Reopen the conversation from history.
- `music` checks Japanese text, tables and any returned photos or sources.
- `image` checks progress, the generated image and its viewer.
- `diagram` requests Mermaid and a timing table.
- `plot` requests Python, math, an inline plot and a file link.

Check Voice in a blank chat. Wait for listening, speak a short question,
verify the reply and end the session. For Account, check Chat, Personalization
→ Answers and Security → Devices and sessions without changing settings.
Record the device, OS, build, orientation, observed results and missing
coverage. For README images, inspect the entire frame at native resolution
for names, addresses, chat history and notifications before publishing.
