#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"

// Feature keys from features.json (voice R&D features are deliberately absent).
extern NSString *const CGXChatFeatureTemporary, *const CGXChatFeatureEdit, *const CGXChatFeatureSources, *const CGXChatFeatureRegenerate,
 *const CGXChatFeatureModels, *const CGXChatFeatureStatus, *const CGXChatFeatureTranslate, *const CGXChatFeatureHistorySearch,
 *const CGXChatFeatureWebSearch, *const CGXChatFeatureDictationCancel, *const CGXChatFeatureDictationRetry, *const CGXChatFeatureCamera,
 *const CGXChatFeaturePhotos, *const CGXChatFeatureFiles, *const CGXChatFeatureAttachmentEdit, *const CGXChatFeatureLimits,
 *const CGXChatFeatureExpiry, *const CGXChatFeatureDownload, *const CGXChatFeatureLargeText, *const CGXChatFeatureLoginEmail,
 *const CGXChatFeatureLoginGoogle, *const CGXChatFeatureMFA, *const CGXChatFeatureLoginRetry;
NSArray *CGXChatFeatureKeys(void);
// Optional explicit admission from the composition owner (nil: every feature
// whose operations the composed Core registry really has).
void CGXSetAdmittedChatFeatures(NSSet *features);
// The registry describes all supported operations, even when an optional
// local service failed to open for this launch.
void CGXChatSetLocalServices(CGXAPICore *core, BOOL files, BOOL dictation);
BOOL CGXChatCanRecord(CGXAPICore *core);
// The composed registry includes assets.attach. Every operation required by a
// feature must also be registered and admitted.
BOOL CGXChatSupportsFeature(CGXAPICore *core, NSString *feature);
NSArray *CGXOperationsForChatFeature(NSString *feature);
