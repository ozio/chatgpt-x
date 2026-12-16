#import <Foundation/Foundation.h>

// No paths or user-provided names are accepted in startup reports.
static inline NSDictionary *CGXIntegrityComponents(void) {
    return @{@"WK26.dylib":@"WK26", @"STBridge.dylib":@"STBridge",
             @"libcrypto.3.dylib":@"Crypto", @"libssl.3.dylib":@"SSL",
             @"libvlc.dylib":@"VLC", @"libicu-wk26.dylib":@"ICU",
             @"JavaScriptCore":@"JSC", @"WebCore":@"WebCore", @"WebKitLegacy":@"WebKit",
             @"libWK26Compat.dylib":@"Compat", @"libWK26Fix.dylib":@"Fix",
             @"libWK26Interpose.dylib":@"Interpose", @"libWK26Media.dylib":@"Media",
             @"libWK26Movie.dylib":@"Movie", @"libWK26Stubs.dylib":@"Stubs"};
}

static inline BOOL CGXValidIntegrityCheck(id component, id failure) {
    if ([failure isEqual:@"previous"] && ![component isEqual:@"WK26"] && ![component isEqual:@"STBridge"]) return NO;
    return [component isKindOfClass:NSString.class] && [failure isKindOfClass:NSString.class] &&
        [[CGXIntegrityComponents() allValues] containsObject:component] &&
        [@[@"missing", @"unreadable", @"changed", @"signature", @"checksum", @"previous", @"short"] containsObject:failure];
}
