#import "../webport/OR6WebPortBootstrap.h"
#import "OR6YozoraRuntime.h"
#include "yozora_core.h"
#include <mach-o/dyld.h>

BOOL OR6YozoraHasWebPort(void) {
    for (uint32_t index = 0; index < _dyld_image_count(); ++index) {
        const char *name = _dyld_get_image_name(index);
        if (name && (strstr(name, "/var/wkd/") || strstr(name, "/WK26.dylib") ||
                     strstr(name, "/STBridge.dylib"))) return YES;
    }
    return NO;
}

static BOOL Ready;
BOOL OR6WebPortBootstrap(BOOL requireBundled) {
    (void)requireBundled;
    yozora_set_jit_requested(0);
    yozora_initialize_javascript();
    Ready = YES;
    return YES;
}

NSDictionary *OR6WebPortDiagnostics(void) {
    return @{@"ready": @(Ready), @"source": @"yozora-static", @"injectedWebPort": @(OR6YozoraHasWebPort())};
}

NSDictionary *OR6WebPortResourceAudit(void) {
    return @{@"systemWebPortImagesPresent": @(OR6YozoraHasWebPort())};
}

@interface OR6WebPortRuntime : NSObject
+ (NSDictionary *)diagnostics;
@end

@implementation OR6WebPortRuntime
+ (NSDictionary *)diagnostics { return OR6WebPortDiagnostics(); }
@end

NSString *OR6YozoraFontPath(void) {
    return [NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"YozoraFonts"];
}

NSString *OR6YozoraTrustPath(void) {
    return [NSBundle.mainBundle pathForResource:@"yozora-roots" ofType:@"pem"];
}
