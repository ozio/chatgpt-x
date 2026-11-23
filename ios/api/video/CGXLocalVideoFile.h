#import "../CGXAPICore.h"
// Native codec probe. An extensionless vault file is copied into a private,
// bounded .mov decoder file; no user source is mutated. No player or permission
// request is created and external media references are forbidden.
NSDictionary *CGXDeviceIntegrationInspectVideo(NSURL *URL,NSError **error);
// Native adapters only; caller releases this private decoder copy explicitly.
NSURL *CGXDeviceIntegrationMovieCopy(NSURL *URL,NSError **error);
void CGXDeviceIntegrationReleaseMovieCopy(NSURL *URL);
