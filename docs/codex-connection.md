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

## Device key

Pairing registers a device key (ECDSA P-256) with OpenAI. The service expects a
key the app can sign with but cannot read or export
(`os_protected_nonextractable`). The official app keeps it in the Secure
Enclave. iOS 6 devices have no Secure Enclave, and iOS 6 has no API for
hardware-protected keys, so ChatGPT X uses process separation instead:

- The app starts its own `ssh-agent` from the Cydia package OpenSSH (socket in
  `Library/CodexDeviceKey`). `ssh-keygen` creates the key, `ssh-add` loads it
  into the agent and the key file is deleted at once.
- The app only asks the agent for signatures. The agent protocol has no way to
  export a key, and the app never sees the private key.
- The key exists only in the agent's memory. After the device restarts it is
  gone: the app reports the lost key, and the person forgets the local setup and
  pairs again.

Without OpenSSH the app does not offer pairing. The SSH connection is separate:
its own key lives in the Keychain and survives a restart.
[Agent](../ios/api/codex/pair/CGXCodexPairAgent.h) · [Pairing provider](../ios/api/codex/pair/CGXCodexPair.m)

## RPC and reconciliation

Transport owns the connection. The session coordinates requests, approvals,
transcript data and admission against the Codex contracts. Account or connection
changes invalidate earlier callbacks. Mutating operations keep a pending
record. If the result is ambiguous, carry its uncertainty forward instead of
repeating the claim or treating a refreshed list as confirmation.
[Relay](../ios/api/codex/pair/CGXCodexPairRelay.m) · [Session](../ios/api/codex/CGXCodexSession.m) · [Contracts](../contracts/codex/contracts.json)

## Regression checks

- Run the [offline Codex checks](../tests/codex-pair/run.sh) with the listed
  local dependencies. The script exercises OAuth, enrollment, the agent, pairing
  and session paths with synthetic inputs. Check the individual suite markers.
- Use an existing pairing for an on-phone read check. Open the environment and
  the task list or a task history. Verify that a context change drops old results.
- For a pairing change, test QR recognition, authorization, enrollment,
  connection and first task read as separate observations. Prefer fixtures for
  mutations and uncertain results. Preserve the existing pairing for upgrades.
