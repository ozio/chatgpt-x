# Realtime voice and dictation

Realtime Voice uses WebRTC with Opus. Dictation is the separate path that records
speech and returns text to the composer. A change to either needs a check that
its audio lifecycle releases the microphone and playback resources.
[Realtime provider](../ios/api/voice-realtime/CGXRealtimeVoiceProvider.m) · [Dictation recorder](../ios/api/dictation/CGXLocalDictationRecorder.m)

## Realtime Voice

- The app composes the realtime provider with its own operation registry.
  The turn-by-turn prototype remains available in the kit gallery. Production
  Voice uses the realtime transport. [Realtime operation registry](../ios/api/voice-realtime/CGXRealtimeVoiceRegistry.m)
- The provider owns voice operations and session state. It binds the call to the
  current account and conversation. Its generation checks keep late transport
  and audio callbacks from updating a stopped session.
- The realtime runtime owns the peer and handles capture and playback through
  the iOS audio unit. Microphone and output gates can change independently.
  Test local audio cut-off separately from the service beginning a new reply.
- Backgrounding and supported audio interruption or route changes can pause
  the session. Resume is an explicit operation. It waits for the old runtime to
  be quiescent and checks the conversation before starting again.

[Runtime](../ios/voice/CGXRealtimeRuntime.m) · [Audio unit](../ios/voice/CGXVoiceAudio.m) · [Voice UI adapter](../ios/chat/voice/CGXVoiceConversationController.m)

Stop streaming audio on terminal service errors. Keep connection, audible
playback, transcript, and canonically stored history as separate acceptance
observations. The feature map records the app's current scope.
[Voice feature status](feature-matrix.md#voice-conversations)

## Dictation

Dictation has distinct recording, stop, cancel, recognition and recovery
states. The conversation controller also restores supported saved recording
state. The app includes an offline recognizer fallback. A recording's local
availability and an uncertain transcription result call for different UI.
[Dictation model](../ios/screens/dictation/CGXDictationModel.m) · [Offline recognizer](../ios/api/offline-transcription/CGXOfflineTranscriptionProvider.m)

[Streaming dictation](../ios/api/dictation/CGXStreamingDictationProvider.m) · [Offline dictation replay](../tests/dictation-streaming/run.py)

## Regression checks

- Run `sh tests/voice-realtime/run.sh` for offline start, end, mute,
  interruption, resume and stale callback checks in regular and sanitized mode.
  [Lifecycle fixture](../tests/voice-realtime/provider.m)
- Use synthetic callbacks to cover late events, rejected capability and audio
  cleanup after start, pause, end or failed connection. Check muted capture
  and playback independently.
- On the iPhone, verify speech and playback, interruption, route change,
  background and explicit resume. Earlier iPhone work exercised duplex audio
  and explicit continuation in specific runs. Record the exact scenarios for the build
  under test.
- For dictation, verify that cancel clears the active capture, a recoverable
  recording survives the intended interruption, and accepted text returns
  to the same draft. [Device guide](device.md)
