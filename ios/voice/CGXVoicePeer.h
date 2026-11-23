#ifndef CGX_VOICE_PEER_H
#define CGX_VOICE_PEER_H
#include <stddef.h>
#include <stdint.h>

typedef struct CGXVoicePeer CGXVoicePeer;
typedef void (*CGXVoiceAudioCallback)(const int16_t *mono, size_t frames, void *user);
typedef void (*CGXVoiceEventCallback)(const char *utf8, size_t bytes, void *user);
typedef struct {
    uint64_t sentFrames, receivedFrames, receivedPackets, sentEvents, receivedEvents;
    int transportConnected, channelOpen, cancelled, failed;
} CGXVoicePeerStats;

/* Research transport: one peer/process, one serial worker; callbacks run there.
 * No microphone, playback, account, HTTP or credential access. PCM is mono48k.
 * Callbacks may request cancel/mute, but must not destroy/reenter the worker.
 * Only Cancel/Mute may be called from another thread. Cancel is a request;
 * worker quiescence precedes Destroy. There is no automatic reconnect. */
CGXVoicePeer *CGXVoicePeerCreate(CGXVoiceAudioCallback audio, CGXVoiceEventCallback event, void *user);
/* ChatGPT transceiver uses an externally negotiated channel, empty label, SID0. */
CGXVoicePeer *CGXVoicePeerCreateService(CGXVoiceAudioCallback audio, CGXVoiceEventCallback event, void *user);
int CGXVoicePeerOffer(CGXVoicePeer *peer, char *output, size_t capacity);
int CGXVoicePeerAnswer(CGXVoicePeer *peer, const char *sdp, size_t bytes);
int CGXVoicePeerTick(CGXVoicePeer *peer);
int CGXVoicePeerSendPCM(CGXVoicePeer *peer, const int16_t *mono, size_t frames);
int CGXVoicePeerSendEvent(CGXVoicePeer *peer, const char *utf8, size_t bytes);
void CGXVoicePeerMute(CGXVoicePeer *peer, int microphone, int output);
void CGXVoicePeerCancel(CGXVoicePeer *peer);
CGXVoicePeerStats CGXVoicePeerGetStats(CGXVoicePeer *peer);
void CGXVoicePeerDestroy(CGXVoicePeer *peer);
/* Serial worker only. Authenticated STUN responses renew consent; expiry is30s. */
void CGXVoicePeerConsent(CGXVoicePeer *peer,uint32_t *requests,uint32_t *responses,uint32_t *ageMS);
int CGXVoiceValidateAnswer(const char *sdp, size_t bytes);
#endif
