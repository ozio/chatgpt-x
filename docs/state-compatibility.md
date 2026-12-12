# Installed state compatibility

Source names and the values stored on an installed iPhone have separate
lifetimes. During the naming refactor, retain the current storage value behind
a name that describes its purpose. The shared names and drawer aliases are in
[CGXInstalledState](../ios/chat/CGXInstalledState.m). A storage migration needs its own upgrade,
restart and rollback checks. [Testing](testing.md) · [Device updates](device.md)

## App preferences

| Installed value | What it stores | Reader and writer |
| --- | --- | --- |
| `CGXAppUpdateLastAttempt`, `CGXAppUpdateLatest`, `CGXAppUpdateSkippedVersion` | Last check time, public version/build/size, and the version explicitly skipped | [App updates](../ios/chat/CGXAppUpdates.m). Independent of sign-in. |
| `RCTextSize`, `RCAppearance` | App text size and explicit appearance | [Chat screens](../ios/chat/CGXChatScreens.m) load and save them. The [coordinator](../ios/chat/CGXChatCoordinator.m) passes the explicit appearance into the preference migration. |
| `OR6ChatDrawerVisibility` | Visibility of optional drawer entries on this iPhone, including the historical entry IDs `images20` and `codex20` | [Session controller](../ios/chat/CGXChatSessionController.m) reads and updates the local dictionary. |
| `OR6ChatCodexLastConnection`, `OR6ChatCodexLastProject` | Last selected Codex connection and workspace | [Codex screens](../ios/chat/codex/CGXChatCodexSection.m) use the installed keys through the shared names. |
| `RCGalleryScenario`, legacy `RCFeatureStage` | Gallery scenario | The [gallery](../ios/ui/gallery/CGXGalleryScenario.m) reads the named scenario first and maps an older stage when needed. It writes the named value. |
| `rc-preset`, `rc-codex-preset` | Prototype chat and Codex presets | The [prototype](../design/uxui/js/model.js) reads legacy `rc-stage` and `rc-codex` when needed. Named presets take precedence in URLs and storage. |
| `ChatGPTXUI9RecordingID` | ID of a recording the composer can recover | The [coordinator](../ios/chat/CGXChatCoordinator.m) restores it from the recorder and clears it on sign-out. The [conversation controller](../ios/chat/CGXChatConversationController.m) reads it and reports recording changes. |
| `Rev5.DeviceConsent.*`, `Rev67LocalNotifications.*` | Local device consent and notification preferences scoped to an account context | [Device consent](../ios/api/device-integrations/CGXDeviceIntegrationDevice.m) and [notification preferences](../ios/api/device-conversation-media/CGXDeviceConversationMediaDevice.m). |

The acceptance fixtures also save and restore the app preference values they
touch. Keep them bound to the same storage keys as the ordinary build.

## Files and operation journals

| Installed value | What it stores or controls |
| --- | --- |
| `ChatGPTXRecovery-v1` | Snapshots of eligible interrupted turns, read together with the corresponding operation records. [Recovery](streaming.md) |
| `ChatGPTXOperations-v1`, `ChatGPTXControls-v1` | Operation and control journals. Keep the scope, operation ID and terminal or uncertain outcome together. |
| `ChatGPTXDictation-v1` | Recorder state and files for recovery or transcription. |
| `MediaFiles-v1`, `ChatGPTXAPI8Media-v1` | The asset vault and its media operation journal. The vault owner validates the stored binding before the preview reads its bytes. [Media](media.md) |
| `ChatGPTXAPI5Host-v1`, `ChatGPTXAPI5-v1`, `ChatGPTXAPI5Content-v1`, `ChatGPTXAPI5System-v1`, `ChatGPTXAPI5Local-v1` | Host, composition and separate content, system and local-provider state. |
| `ChatGPTXAPI6-v1`, `ChatGPTXAPI7-v1` | Composition state for admitted operations, including the local preferences store. |
| `ChatGPTXAPI5-v1/5a` to `ChatGPTXAPI5-v1/5e` | Journals for chat interactions, shared library, study, account governance and family safety. The chat interactions journal keeps the installed `5a` path. |
| `ChatGPTXAPI6-v1/6a` to `ChatGPTXAPI6-v1/6f` | The six account feature journals. The composition maps each named owner to its installed directory. |
| `ChatGPTXAPI7-v1/Mutations-7` | Conversation catalog and shared link mutation journal. The catalog provider keeps the installed directory. |
| `ChatGPTXAPI7-v1/Mutations-7B`, `ChatGPTXAPI7-v1/Mutations-7E` | Personalization and account privacy mutation journals. Each keeps its original directory and records. |
| `ChatGPTXAPI7-v1/Mutations-7D` | Project conversation mutation journal. The named project provider keeps this installed directory and its original operation records. |
| `ChatGPTXAPI7-v1/Mutations-7F`, `ChatGPTXAPI7-v1/Interaction-7G` | Conversation tool journal and local conversation state. The named modules continue to read their installed locations. |
| `ChatGPTXSelected20-v1`, `ChatGPTXAPI67-v1` | Journals for chat feature extensions and conversation content actions. |
| `ChatGPTXCodex-v1` | Codex session state and operation records. Keychain records are stored separately. |

The [coordinator](../ios/chat/CGXChatCoordinator.m) provides these locations.
[Operation journal](../ios/api/CGXAPIOperations.m)

## Keychain and app identity

- The app bundle identifier determines the app container and the prefix used
  by the web session store. The current service ends in `.web-session.v3` and
  the legacy service ends in `.account-session.v1`. Retain the migration
  and signed-out barrier. [Web session store](../ios/auth/CGXWebStore.m)
- Codex credentials and pairing records use separate service names that include
  a digest of their account scope. Keep the scope calculation, service names
  and access to the existing records together.
  [Codex runtime](../ios/chat/codex/CGXChatCodexRuntime.m) · [Pairing account](../ios/chat/codex/CGXChatCodexAccount.m)

## Checks when moving an owner

Use synthetic stored values from the old format and exercise reading, changing,
reloading and rolling back. For an interrupted operation, compare the journal
state and ID before and after the move. Preserve the account scope on both reads
and writes. Verify a real update over the existing iPhone container with the
current session and draft. Exercise sign-out and account switching using
fixtures. [Session lifecycle](session-and-recovery.md)
