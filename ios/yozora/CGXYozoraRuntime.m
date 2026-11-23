#import "../webport/CGXWebPortBootstrap.h"
#import "CGXYozoraRuntime.h"
#include "yozora_core.h"
#include <mach-o/dyld.h>

BOOL CGXYozoraHasWebPort(void) {
    for (uint32_t index = 0; index < _dyld_image_count(); ++index) {
        const char *name = _dyld_get_image_name(index);
        if (name && (strstr(name, "/var/wkd/") || strstr(name, "/WK26.dylib") ||
                     strstr(name, "/STBridge.dylib"))) return YES;
    }
    return NO;
}

static BOOL Ready;
BOOL CGXWebPortBootstrap(BOOL requireBundled) {
    (void)requireBundled;
    yozora_set_jit_requested(0);
    yozora_initialize_javascript();
    Ready = YES;
    return YES;
}

NSDictionary *CGXWebPortDiagnostics(void) {
    return @{@"ready": @(Ready), @"source": @"yozora-static", @"injectedWebPort": @(CGXYozoraHasWebPort())};
}

NSDictionary *CGXWebPortResourceAudit(void) {
    return @{@"systemWebPortImagesPresent": @(CGXYozoraHasWebPort())};
}

NSString *CGXYozoraFontPath(void) {
    return [NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"YozoraFonts"];
}

NSString *CGXYozoraTrustPath(void) {
    return [NSBundle.mainBundle pathForResource:@"yozora-roots" ofType:@"pem"];
}
