#import "CGXWebPortPreflight.h"

BOOL CGXWebPortCanStartSystemEngine(CGXWebPortStart plan, BOOL requireBundled, BOOL modernUIKit) {
    return !requireBundled && !modernUIKit && (plan == CGXWebPortCold || plan == CGXWebPortReuseBridge);
}

static NSString *CGXPreloadLabel(NSString *name) {
    if ([name isEqual:@"WK26.dylib"]) return @"WK26";
    if ([name isEqual:@"STBridge.dylib"]) return @"STBridge";
    if ([name isEqual:@"libssl.3.dylib"]) return @"SSL";
    if ([name isEqual:@"libcrypto.3.dylib"]) return @"Crypto";
    if ([name isEqual:@"libvlc.dylib"]) return @"VLC";
    if ([name isEqual:@"libicu-wk26.dylib"]) return @"ICU";
    if ([name isEqual:@"WebKitLegacy"]) return @"WebKit";
    if ([name isEqual:@"JavaScriptCore"]) return @"JSC";
    if ([name isEqual:@"WebCore"]) return @"WebCore";
    if ([name hasPrefix:@"libWK26"]) return @"WKLib";
    return @"Other";
}

NSString *CGXWebPortComponents(NSArray *images) {
    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *image in images) {
        if (![image isKindOfClass:NSDictionary.class] || ![image[@"name"] isKindOfClass:NSString.class]) continue;
        NSString *label = CGXPreloadLabel(image[@"name"]);
        if (![names containsObject:label]) [names addObject:label];
    }
    return [names componentsJoinedByString:@", "];
}

static BOOL CGXWebPortAuxiliary(NSDictionary *image) {
    NSString *path = image[@"resolved"];
    if (!path.isAbsolutePath || [path rangeOfString:@"/var/wkd/"].location != NSNotFound ||
        [path rangeOfString:@"/WebKit/"].location != NSNotFound ||
        [path rangeOfString:@"/WebPort/"].location != NSNotFound) return NO;
    return [@[@"libssl.3.dylib", @"libcrypto.3.dylib", @"libvlc.dylib"] containsObject:image[@"name"]];
}

NSArray *CGXWebPortDormant(NSArray *images, NSString *identifier,
                           BOOL (^verified)(NSDictionary *), BOOL (^absent)(NSString *)) {
    // Only the pinned constructors and this opt-in bundle ID have known defaults.
    if (![identifier isEqual:@"io.ozio.chatgptx"]) return @[];
    NSDictionary *wk = nil, *bridge = nil;
    BOOL engine = NO, tls = NO;
    for (NSDictionary *image in images) {
        NSString *name = image[@"name"];
        if ([name isEqual:@"WK26.dylib"]) {
            if (wk) return @[];
            wk = image;
        } else if ([name isEqual:@"STBridge.dylib"]) {
            if (bridge) return @[];
            bridge = image;
        } else if (CGXWebPortAuxiliary(image)) {
            if (![name isEqual:@"libvlc.dylib"]) tls = YES;
        } else {
            engine = YES;
        }
    }
    NSMutableArray *idle = [NSMutableArray array];
    if (wk && !engine && verified(wk) &&
        absent([@"/Library/WK26/Overrides" stringByAppendingPathComponent:identifier]))
        [idle addObject:wk];
    if (bridge && !tls && verified(bridge) &&
        absent(@"/Library/CFBridge/Enabled/ChatGPTX") &&
        absent(@"/Library/CFBridge/Overrides/ChatGPTX") &&
        absent([@"/Library/CFBridge/Enabled" stringByAppendingPathComponent:identifier]) &&
        absent([@"/Library/CFBridge/Overrides" stringByAppendingPathComponent:identifier]))
        [idle addObject:bridge];
    return idle;
}

// Consume each previously verified mapping at most once. Never exempt a new
// image just because it has the same basename as an idle system loader.
NSArray *CGXWebPortWithoutDormant(NSArray *images, NSArray *idle) {
    if (!idle.count) return images;
    NSMutableArray *remaining = [NSMutableArray arrayWithArray:images];
    for (NSDictionary *image in idle) {
        NSUInteger i = [remaining indexOfObject:image];
        if (i != NSNotFound) [remaining removeObjectAtIndex:i];
    }
    return remaining;
}

CGXWebPortStart CGXWebPortPlan(NSArray *images, BOOL requireBundled,
                               BOOL (^verifiedSystemImage)(NSDictionary *image)) {
    NSMutableSet *names = [NSMutableSet set];
    BOOL duplicate = NO, onlyHelpers = YES;
    for (NSDictionary *image in images) {
        if (CGXWebPortAuxiliary(image) && [image[@"name"] isEqual:@"libvlc.dylib"]) continue;
        if (!CGXWebPortAuxiliary(image)) onlyHelpers = NO;
        if ([names containsObject:image[@"name"]]) duplicate = YES;
        [names addObject:image[@"name"]];
    }
    if (onlyHelpers) return CGXWebPortCold;
    NSSet *core = [NSSet setWithArray:@[@"JavaScriptCore", @"WebCore", @"WebKitLegacy"]];
    BOOL browser = [core intersectsSet:names];
    CGXWebPortStart blocked = browser ? CGXWebPortIncompatible : CGXWebPortPartial;
    if (requireBundled) return browser ? CGXWebPortRequiresCleanProcess : blocked;
    if (duplicate || (browser && ![core isSubsetOfSet:names])) return blocked;
    BOOL bridge = [names containsObject:@"STBridge.dylib"];
    BOOL tls = [names containsObject:@"libssl.3.dylib"] && [names containsObject:@"libcrypto.3.dylib"];
    // Any remaining loader needs its complete runtime.
    if (!browser && !(bridge && tls && names.count == 3)) return blocked;
    if (bridge && !tls) return blocked;
    for (NSDictionary *image in images) {
        if (CGXWebPortAuxiliary(image) && [image[@"name"] isEqual:@"libvlc.dylib"]) continue;
        if (!verifiedSystemImage(image)) return blocked;
    }
    if (!browser) return CGXWebPortReuseBridge;
    return bridge ? CGXWebPortActive : CGXWebPortAddBridge;
}

NSString *CGXWebPortCheckImages(NSArray *images, NSArray *before, NSString *bundleRoot,
                                 BOOL systemTLS, BOOL needTLS, NSString *origin, NSMutableDictionary *metrics) {
    NSString *web=nil,*jsc=nil; NSUInteger engine=0;
    NSMutableSet *tlsNames=[NSMutableSet set];
    BOOL system = bundleRoot == nil;
    NSMutableSet *engineNames = [NSMutableSet set];
    for(NSDictionary *image in images){
        NSString *p=image[@"resolved"],*name=image[@"name"];
        BOOL isEngine=[p rangeOfString:@"/WebKit/"].location!=NSNotFound||[p hasPrefix:@"/var/wkd/"]||[p hasPrefix:@"/private/var/wkd/"];
        BOOL isTLS=[@[@"libssl.3.dylib",@"libcrypto.3.dylib"]containsObject:name];
        BOOL oldHelper=CGXWebPortAuxiliary(image)&&[before containsObject:image];
        if(oldHelper && [name isEqual:@"libvlc.dylib"])continue;
        if(isTLS){
            NSString *root=systemTLS?@"/usr/lib":[bundleRoot stringByAppendingPathComponent:@"LibSSL"];
            if(![p isEqual:[root stringByAppendingPathComponent:name]]){
                // An unrelated helper already in memory cannot satisfy our TLS check.
                if(oldHelper)continue;
                return nil;
            }
            if([tlsNames containsObject:name])return nil;
            [tlsNames addObject:name];
            continue;
        }
        if(systemTLS && [name isEqual:@"STBridge.dylib"] && [before containsObject:image])continue;
        if(!system&&![p hasPrefix:[bundleRoot stringByAppendingString:@"/"]])return nil;
        if(isEngine){
            BOOL expected=system?([p hasPrefix:@"/var/wkd/"]||[p hasPrefix:@"/private/var/wkd/"]):[p hasPrefix:[bundleRoot stringByAppendingString:@"/WebKit/"]];
            if(!expected)return nil;
            if ([engineNames containsObject:name]) return nil;
            [engineNames addObject:name];
            engine++;
        }
        if([name isEqual:@"WebKitLegacy"])web=p;
        if([name isEqual:@"JavaScriptCore"])jsc=p;
    }
    metrics[@"engineImages"]=@(engine);
    metrics[@"tlsImages"]=@(tlsNames.count);
    if(engine<8 || (needTLS && tlsNames.count!=2) || ![engineNames containsObject:@"WebCore"] ||
       ![engineNames containsObject:@"WebKitLegacy"] || ![engineNames containsObject:@"JavaScriptCore"] ||
       ![origin isEqual:web]) return nil;
    return jsc;
}
