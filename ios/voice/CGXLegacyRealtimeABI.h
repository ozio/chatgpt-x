#ifndef CGX_LEGACY_REALTIME_ABI_H
#define CGX_LEGACY_REALTIME_ABI_H

/*
 * Link the verified, pre-renaming RTC archive. Its C entry points use the old
 * prefix. The declarations and layouts still come from the current headers.
 * The build applies this mapping only after checking the original archive and
 * that its sources and headers differ by naming alone.
 */
#define CGXVoicePCMFlush          OR6VoicePCMFlush
#define CGXVoicePCMInit           OR6VoicePCMInit
#define CGXVoicePCMOverruns       OR6VoicePCMOverruns
#define CGXVoicePCMRead           OR6VoicePCMRead
#define CGXVoicePCMWrite          OR6VoicePCMWrite
#define CGXVoiceParseRTP          OR6VoiceParseRTP
#define CGXVoicePeerAnswer        OR6VoicePeerAnswer
#define CGXVoicePeerCancel        OR6VoicePeerCancel
#define CGXVoicePeerConsent       OR6VoicePeerConsent
#define CGXVoicePeerCreate        OR6VoicePeerCreate
#define CGXVoicePeerCreateService OR6VoicePeerCreateService
#define CGXVoicePeerDestroy       OR6VoicePeerDestroy
#define CGXVoicePeerGetStats      OR6VoicePeerGetStats
#define CGXVoicePeerMute          OR6VoicePeerMute
#define CGXVoicePeerOffer         OR6VoicePeerOffer
#define CGXVoicePeerSendEvent     OR6VoicePeerSendEvent
#define CGXVoicePeerSendPCM       OR6VoicePeerSendPCM
#define CGXVoicePeerTick          OR6VoicePeerTick
#define CGXVoiceValidateAnswer    OR6VoiceValidateAnswer
#define CGXVoiceValidateSTUN      OR6VoiceValidateSTUN

#endif
