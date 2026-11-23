# Codex connection and pairing

ChatGPT X can connect to Codex App Server on a paired computer through the relay.
It also has a separate SSH connection path. The UI presents tasks,
connection state and approvals through the same kit used elsewhere in the app.
[Codex screens](codex-ui.md) · [Codex runtime](../ios/chat/codex/CGXChatCodexRuntime.m)

## Pairing and ownership

The pairing screen takes a QR payload or a typed code. The app validates input
and uses the pairing provider for authorization, enrollment and selecting a
paired environment. Pairing state belongs to the validated account and
workspace context. The pairing Keychain service and stored record carry that
binding across updates. Local forgetting of a host and server revocation are
separate actions. [Pairing UI](../ios/chat/codex/CGXChatCodexPairForm.m) · [Pairing provider](../ios/api/codex/pair/CGXCodexPair.m)

The scanner supports both image polarities. Use synthetic fixtures to test
ordinary, inverted and degraded images, malformed payloads and a camera
capture on the target phone. Diagnostics should carry only the state needed to
locate the failure. Keep actual frames, claim codes and pairing credentials
private. [Scanner](../ios/chat/codex/CGXChatCodexPairScanner.m) · [QR fixtures](../tests/codex-pair/phone-qr-fixtures.json)

## RPC and reconciliation

Transport owns the connection. The session coordinates requests, approvals,
transcript data and admission against the Codex contracts. Account or connection
changes invalidate earlier callbacks. Mutating operations keep a pending
record. If the result is ambiguous, carry its uncertainty forward instead of
repeating the claim or treating a refreshed list as confirmation.
[Relay](../ios/api/codex/pair/CGXCodexPairRelay.m) · [Session](../ios/api/codex/CGXCodexSession.m) · [Contracts](../support/codex/contracts.json)

## Regression checks

- Run the [offline Codex checks](../tests/codex-pair/run.sh) with the listed
  local dependencies. The script exercises OAuth, enrollment, the agent, pairing
  and session paths with synthetic inputs. Check the individual suite markers.
- Use an existing pairing for an on-phone read check. Open the environment and
  the task list or a task history. Verify that a context change drops old results.
- For a pairing change, test QR recognition, authorization, enrollment,
  connection and first task read as separate observations. Prefer fixtures for
  mutations and uncertain results. Preserve the existing pairing for upgrades.
