#ifndef CGX_VOICE_PACKET_H
#define CGX_VOICE_PACKET_H
#include <stdint.h>
#include <stddef.h>
typedef struct {
    const uint8_t *payload;
    size_t bytes;
    uint16_t sequence;
    uint32_t timestamp, ssrc;
    uint8_t payloadType, marker;
} CGXVoiceRTP;
/* Authenticated plaintext only. Handles CSRCs, extensions and RTP padding. */
int CGXVoiceParseRTP(const uint8_t *packet, size_t bytes, CGXVoiceRTP *result);
/* Bound every attribute before handing a datagram to the vendor STUN parser. */
int CGXVoiceValidateSTUN(const uint8_t *packet, size_t bytes);
#endif
