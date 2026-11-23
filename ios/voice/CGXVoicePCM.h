#ifndef CGX_VOICE_PCM_H
#define CGX_VOICE_PCM_H
#include <stddef.h>
#include <stdint.h>
#define CGX_VOICE_PCM_CAPACITY 16384
/* One producer and one consumer. Flush is requested by any thread, performed
 * only by the consumer. No allocations, locks, logging or callbacks in I/O. */
typedef struct {
    uint32_t read, write, flush, overruns;
    int16_t samples[CGX_VOICE_PCM_CAPACITY];
} CGXVoicePCM;
void CGXVoicePCMInit(CGXVoicePCM *queue);
size_t CGXVoicePCMWrite(CGXVoicePCM *queue,const int16_t *samples,size_t frames);
size_t CGXVoicePCMRead(CGXVoicePCM *queue,int16_t *samples,size_t frames);
void CGXVoicePCMFlush(CGXVoicePCM *queue);
uint32_t CGXVoicePCMOverruns(CGXVoicePCM *queue);
#endif
