#import <Foundation/Foundation.h>
/* Loudness of the latest microphone and playback buffers of the running
 * CGXVoiceAudio, 0…1 (-50…-10 dBFS), for the voice orb; 0 while muted. NO and
 * zeros while no audio is running. Any thread: the audio callbacks only store
 * two integers. Kept out of CGXVoiceAudio.h, which the voice runtime build pins. */
BOOL CGXVoiceAudioLevels(float*microphone,float*output);
