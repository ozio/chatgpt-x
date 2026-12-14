#import "CGXChatCapabilities.h"
#import <objc/runtime.h>

NSString *const CGXChatFeatureTemporary = @"chat.temporary", *const CGXChatFeatureEdit = @"chat.edit_message",
 *const CGXChatFeatureSources = @"chat.sources", *const CGXChatFeatureRegenerate = @"chat.regenerate",
 *const CGXChatFeatureModels = @"tools.model_picker", *const CGXChatFeatureStatus = @"tools.reasoning_status",
 *const CGXChatFeatureTranslate = @"tools.translate", *const CGXChatFeatureHistorySearch = @"search.history",
 *const CGXChatFeatureWebSearch = @"search.web", *const CGXChatFeatureDictationCancel = @"audio.dictation_cancel",
 *const CGXChatFeatureDictationRetry = @"audio.dictation_retry", *const CGXChatFeatureCamera = @"media.camera_photo",
 *const CGXChatFeaturePhotos = @"media.photo_picker", *const CGXChatFeatureFiles = @"media.file_upload",
 *const CGXChatFeatureAttachmentEdit = @"media.attachment_remove_replace", *const CGXChatFeatureLimits = @"media.attachment_constraints",
 *const CGXChatFeatureExpiry = @"media.file_expiry", *const CGXChatFeatureDownload = @"media.download_file",
 *const CGXChatFeatureLargeText = @"accessibility.large_text", *const CGXChatFeatureLoginEmail = @"account.login.email_password",
 *const CGXChatFeatureLoginGoogle = @"account.login.google", *const CGXChatFeatureMFA = @"account.mfa.authenticator",
 *const CGXChatFeatureLoginRetry = @"account.login.cancel_retry";

static NSDictionary *CGXChatFeatureOperationMap(void) {
    static NSDictionary *map;
    if (!map) {
        NSArray *media = @[@"assets.acquire", @"assets.upload", @"assets.attach"], *login = @[@"auth.begin", @"auth.status"];
        map = [@{CGXChatFeatureTemporary: @[@"messages.newDraft", @"messages.send"], CGXChatFeatureEdit: @[@"messages.edit"],
                 CGXChatFeatureSources: @[@"content.sources"], CGXChatFeatureRegenerate: @[@"messages.regenerate"],
                 CGXChatFeatureModels: @[@"models.list", @"models.select"], CGXChatFeatureStatus: @[@"generation.status"],
                 CGXChatFeatureTranslate: @[@"translation.translate"], CGXChatFeatureHistorySearch: @[@"history.search", @"history.get"],
                 CGXChatFeatureWebSearch: @[@"search.web", @"content.sources"], CGXChatFeatureDictationCancel: @[@"dictation.stop", @"dictation.cancel"],
                 CGXChatFeatureDictationRetry: @[@"dictation.retry"], CGXChatFeatureCamera: media, CGXChatFeaturePhotos: media, CGXChatFeatureFiles: media,
                 CGXChatFeatureAttachmentEdit: @[@"assets.detach", @"assets.attach", @"assets.acquire", @"assets.upload"],
                 CGXChatFeatureLimits: @[@"assets.limits"], CGXChatFeatureExpiry: @[@"assets.status"], CGXChatFeatureDownload: @[@"assets.download"],
                 CGXChatFeatureLargeText: @[@"content.scale"], CGXChatFeatureLoginEmail: login, CGXChatFeatureLoginGoogle: login, CGXChatFeatureMFA: login,
                 CGXChatFeatureLoginRetry: @[@"auth.begin", @"auth.cancel", @"auth.status"]} retain];
    }
    return map;
}
NSArray *CGXChatFeatureKeys(void) { return [CGXChatFeatureOperationMap().allKeys sortedArrayUsingSelector:@selector(compare:)]; }
NSArray *CGXOperationsForChatFeature(NSString *feature) { return CGXChatFeatureOperationMap()[feature]; }

static NSSet *gAdmitted;
static char filesUnavailable, recorderUnavailable;
void CGXChatSetLocalServices(CGXAPICore *core, BOOL files, BOOL dictation) {
    objc_setAssociatedObject(core, &filesUnavailable, files ? nil : @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(core, &recorderUnavailable, dictation ? nil : @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
BOOL CGXChatCanRecord(CGXAPICore *core) {
    return core && !objc_getAssociatedObject(core, &recorderUnavailable);
}
void CGXSetAdmittedChatFeatures(NSSet *features) { [gAdmitted release]; gAdmitted = [features copy]; }

// The registry's operation table is protected Core state; a category reads it
// without a new public Core API or any change to the composition.
@interface CGXAPICore (CGXChatFeatureRegistry)
- (BOOL)cgx_hasRegisteredOperation:(NSString *)operation;
@end
@implementation CGXAPICore (CGXChatFeatureRegistry)
- (BOOL)cgx_hasRegisteredOperation:(NSString *)operation { return [_operations[operation] isKindOfClass:[NSDictionary class]]; }
@end

BOOL CGXChatSupportsFeature(CGXAPICore *core, NSString *feature) {
    NSArray *ops = CGXOperationsForChatFeature(feature);
    if (!core || !ops || ![core cgx_hasRegisteredOperation:@"assets.attach"]) return NO;
    if (gAdmitted && ![gAdmitted containsObject:feature]) return NO;
    for (NSString *op in ops) {
        if (![core cgx_hasRegisteredOperation:op]) return NO;
        if ([op hasPrefix:@"assets."] && objc_getAssociatedObject(core, &filesUnavailable)) return NO;
        if ([op hasPrefix:@"dictation."] && !CGXChatCanRecord(core)) return NO;
    }
    return YES;
}
