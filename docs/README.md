# ChatGPT X documentation

[Installation and updates](updates.md) · [Device tests](device-tests.md) · [Hardware matrix](device-matrix.md) · [Features](feature-matrix.md)

Start with [Development](development.md) for the everyday build and device workflow.
Use the implementation guides below to trace a change and choose regression checks.

See [Testing](testing.md) for the offline, device and live checks.

## Implementation guides

| Guide | Use it when changing |
| --- | --- |
| [Architecture and operation contracts](architecture.md) | API routing, provider composition, capability policy, or schemas |
| [Sign-in and session lifecycle](session-and-recovery.md) | Sign-in, session restoration, renewal, logout, or saved account state |
| [Installed state compatibility](state-compatibility.md) | Persisted keys, directories, and upgrade compatibility |
| [Message streaming and recovery](streaming.md) | Send, SSE parsing, interrupted answers, history readback, or draft recovery |
| [Attachments, previews, and local files](media.md) | File import, upload, preview, or asset cleanup |
| [WebPort and message preparation](web-runtime.md) | The embedded web engine, its packaging, or the preparation boundary |
| [Codex connection and pairing](codex-connection.md) | Pairing, SSH or relay connections, RPC, or session admission |
| [Realtime voice and dictation](voice.md) | Voice lifecycle, audio routing, or recording and transcription |

## Development references

- [Build inputs](building.md) and [USB installation](device.md)
- [UI kit](ui-kit.md), [kit rules](ui-kit-brief.md), and [Codex screens](codex-ui.md)
- [Feature matrix](feature-matrix.md) and [verification workflow](development.md#6-checking-your-work)
- [Official iOS message rendering map](message-rendering-map.md)
- [Contribution rules](../CONTRIBUTING.md)
