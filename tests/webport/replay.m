#import "CGXWebPortPreflight.h"
#include <assert.h>

static NSDictionary *Image(NSString *path) {
    return @{@"resolved":path, @"name":path.lastPathComponent};
}
static NSArray *Browser(NSString *root) {
    NSMutableArray *images = [NSMutableArray array];
    for (NSString *name in @[@"WebKitLegacy.framework/WebKitLegacy", @"JavaScriptCore.framework/JavaScriptCore",
             @"WebCore.framework/WebCore", @"libWK26Fix.dylib", @"libWK26Compat.dylib", @"libicu-wk26.dylib",
             @"libWK26Stubs.dylib", @"libWK26Interpose.dylib"]) {
        [images addObject:Image([root stringByAppendingPathComponent:name])];
    }
    return images;
}
int main(void) {
    @autoreleasepool {
        BOOL (^verified)(NSDictionary *) = ^BOOL(NSDictionary *image) { return !!image; };
        BOOL (^changed)(NSDictionary *) = ^BOOL(NSDictionary *image) { return !image; };
        NSArray *ssl = @[Image(@"/usr/lib/libssl.3.dylib"), Image(@"/usr/lib/libcrypto.3.dylib")];
        NSDictionary *vlc = Image(@"/usr/lib/libvlc.dylib");
        NSDictionary *loader = Image(@"/Library/MobileSubstrate/DynamicLibraries/WK26.dylib");
        NSDictionary *bridge = Image(@"/Library/MobileSubstrate/DynamicLibraries/STBridge.dylib");
        NSArray *bridgeOnly = [ssl arrayByAddingObject:bridge];
        NSArray *browser = [Browser(@"/private/var/wkd") arrayByAddingObject:loader];
        NSArray *active = [browser arrayByAddingObjectsFromArray:bridgeOnly];
        assert(CGXWebPortPlan(@[], NO, changed) == CGXWebPortCold);
        assert(CGXWebPortPlan(@[vlc], NO, changed) == CGXWebPortCold);
        assert(CGXWebPortPlan(ssl, YES, changed) == CGXWebPortCold);
        assert(CGXWebPortPlan(@[ssl[0]], NO, changed) == CGXWebPortCold);
        assert(CGXWebPortPlan(@[loader], NO, verified) == CGXWebPortPartial);
        assert(CGXWebPortPlan(@[bridge], NO, verified) == CGXWebPortPartial);
        assert(CGXWebPortPlan(@[Image(@"/var/wkd/libssl.3.dylib")], NO, verified) == CGXWebPortPartial);
        assert(CGXWebPortPlan(bridgeOnly, NO, verified) == CGXWebPortReuseBridge);
        assert(CGXWebPortPlan(bridgeOnly, YES, verified) == CGXWebPortPartial);
        assert(CGXWebPortPlan(bridgeOnly, NO, changed) == CGXWebPortPartial);
        assert(CGXWebPortPlan([bridgeOnly arrayByAddingObject:loader], NO, verified) == CGXWebPortPartial);
        assert(CGXWebPortPlan(active, NO, verified) == CGXWebPortActive);
        assert(CGXWebPortPlan(browser, NO, verified) == CGXWebPortAddBridge);
        assert(CGXWebPortPlan([browser arrayByAddingObject:bridge], NO, verified) == CGXWebPortIncompatible);
        assert(CGXWebPortPlan(active, YES, verified) == CGXWebPortRequiresCleanProcess);
        assert(CGXWebPortPlan(active, NO, changed) == CGXWebPortIncompatible);
        assert(CGXWebPortPlan(@[active[0]], NO, verified) == CGXWebPortIncompatible);
        assert(CGXWebPortPlan([active arrayByAddingObject:loader], NO, verified) == CGXWebPortIncompatible);
        NSString *origin = browser[0][@"resolved"];
        assert(CGXWebPortCheckImages(active, active, nil, YES, YES, origin, nil));
        assert(CGXWebPortCheckImages(browser, browser, nil, YES, NO, origin, nil));
        assert(!CGXWebPortCheckImages(browser, browser, nil, YES, YES, origin, nil));
        assert(!CGXWebPortCheckImages(active, active, nil, YES, YES, @"wrong", nil));
        NSString *root = @"/fixture/WebPort";
        NSArray *embedded = Browser(@"/fixture/WebPort/WebKit");
        NSString *localOrigin = embedded[0][@"resolved"];
        NSArray *local = [embedded arrayByAddingObjectsFromArray:@[
            Image(@"/fixture/WebPort/LibSSL/libssl.3.dylib"), Image(@"/fixture/WebPort/LibSSL/libcrypto.3.dylib")]];
        assert(CGXWebPortCheckImages(local, @[], root, NO, YES, localOrigin, nil));
        NSArray *mixed = [local arrayByAddingObjectsFromArray:ssl];
        assert(CGXWebPortCheckImages(mixed, ssl, root, NO, YES, localOrigin, nil));
        assert(!CGXWebPortCheckImages(mixed, @[], root, NO, YES, localOrigin, nil));
        assert(!CGXWebPortCheckImages([embedded arrayByAddingObjectsFromArray:ssl], ssl, root, NO, YES, localOrigin, nil));
        assert(CGXWebPortCheckImages([embedded arrayByAddingObjectsFromArray:bridgeOnly], bridgeOnly, root, YES, YES, localOrigin, nil));
        assert(!CGXWebPortCheckImages([local arrayByAddingObject:browser[1]], @[], root, NO, YES, localOrigin, nil));
        assert(!CGXWebPortCheckImages([local arrayByAddingObject:local[0]], @[], root, NO, YES, localOrigin, nil));
        puts("WEBPORT_PREFLIGHT_OK");
    }
}
