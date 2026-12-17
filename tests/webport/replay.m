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
        for (int plan = CGXWebPortCold; plan <= CGXWebPortRequiresCleanProcess; plan++) {
            assert(!CGXWebPortCanStartSystemEngine(plan, NO, YES));
            assert(!CGXWebPortCanStartSystemEngine(plan, YES, NO));
            assert(CGXWebPortCanStartSystemEngine(plan, NO, NO) ==
                   (plan == CGXWebPortCold || plan == CGXWebPortReuseBridge));
        }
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
        NSString *identifier = @"io.ozio.chatgptx";
        BOOL (^absent)(NSString *) = ^BOOL(NSString *path) { return [path hasSuffix:@"/io.ozio.chatgptx"] || [path hasSuffix:@"/ChatGPTX"]; };
        BOOL (^unknown)(NSString *) = ^BOOL(NSString *path) { (void)path; return NO; };
        NSArray *both = @[loader, bridge];
        for (NSArray *initial in @[@[loader], @[bridge], both, @[loader, bridge, vlc]]) {
            NSArray *idle = CGXWebPortDormant(initial, identifier, verified, absent);
            assert(idle.count == MIN(initial.count, 2U));
            NSArray *filtered = CGXWebPortWithoutDormant(initial, idle);
            assert(CGXWebPortPlan(filtered, NO, verified) == CGXWebPortCold);
            assert(CGXWebPortPlan(filtered, YES, verified) == CGXWebPortCold);
            assert(!CGXWebPortDormant(initial, identifier, changed, absent).count);
            assert(!CGXWebPortDormant(initial, identifier, verified, unknown).count);
            assert(!CGXWebPortDormant(initial, @"com.apple.mobilesafari", verified, absent).count);
        }
        for (NSString *key in @[identifier, @"ChatGPTX"])
        for (NSString *dir in @[@"WK26/Overrides", @"CFBridge/Enabled", @"CFBridge/Overrides"]) {
            if ([dir hasPrefix:@"WK26"] && ![key isEqual:identifier]) continue;
            NSString *marker = [NSString stringWithFormat:@"/Library/%@/%@", dir, key];
            NSArray *idle = CGXWebPortDormant(both, identifier, verified, ^BOOL(NSString *path) {
                return ![path isEqual:marker];
            });
            assert(idle.count == 1);
            assert(CGXWebPortPlan(CGXWebPortWithoutDormant(both, idle), NO, verified) == CGXWebPortPartial);
        }
        assert(!CGXWebPortDormant(@[loader, loader], identifier, verified, absent).count);
        assert(!CGXWebPortDormant(@[bridge, bridge], identifier, verified, absent).count);
        assert(!CGXWebPortDormant(@[bridge, ssl[0]], identifier, verified, absent).count);
        assert(!CGXWebPortDormant(@[loader, browser[3]], identifier, verified, absent).count);
        assert(!CGXWebPortDormant(active, identifier, verified, absent).count);
        NSArray *withWK = [bridgeOnly arrayByAddingObject:loader];
        NSArray *withBridge = [browser arrayByAddingObject:bridge];
        assert(CGXWebPortPlan(CGXWebPortWithoutDormant(withWK,
            CGXWebPortDormant(withWK, identifier, verified, absent)), NO, verified) == CGXWebPortReuseBridge);
        assert(CGXWebPortPlan(CGXWebPortWithoutDormant(withBridge,
            CGXWebPortDormant(withBridge, identifier, verified, absent)), NO, verified) == CGXWebPortAddBridge);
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
        NSArray *copies = @[Image(@"/fixture/WebPort/Loaders/bundled/WK26.dylib"),
                            Image(@"/fixture/WebPort/Loaders/bundled/STBridge.dylib")];
        NSArray *loaded = [[local arrayByAddingObjectsFromArray:copies] arrayByAddingObjectsFromArray:both];
        NSArray *cleaned = CGXWebPortWithoutDormant(loaded, both);
        assert([cleaned isEqual:[local arrayByAddingObjectsFromArray:copies]]);
        assert(CGXWebPortCheckImages(cleaned, @[], root, NO, YES, localOrigin, nil));
        assert(!CGXWebPortCheckImages(CGXWebPortWithoutDormant([loaded arrayByAddingObject:loader], both),
                                      @[], root, NO, YES, localOrigin, nil));
        assert(!CGXWebPortCheckImages(CGXWebPortWithoutDormant([loaded arrayByAddingObject:Image(@"/other/WK26.dylib")], both),
                                      @[], root, NO, YES, localOrigin, nil));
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
