#import "CGXSessionPresentation.h"
#import "../common/CGXModelValidation.h"
#import "../../localization/CGXLocalization.h"

static NSString *Str(id value, NSUInteger maximum) {
    return CGXModelStringWithinLimit(value, maximum) ? value : nil;
}

NSString *CGXSessionRefusal(NSDictionary *d) {
    if (![d isKindOfClass:NSDictionary.class] || !Str(d[@"targetId"], 36)) return @"invalid";
    if ([d[@"isCurrent"] isEqual:@YES]) return @"current";
    if (![d[@"kind"] isEqual:@"session"] && ![d[@"kind"] isEqual:@"signed_out_trusted"]) return @"unavailable";
    if (![d[@"canRevoke"] isEqual:@YES]) return @"not_allowed";
    return nil;
}
BOOL CGXSessionCatalogFresh(NSDate *readAt, NSDate *now) {
    if (![readAt isKindOfClass:NSDate.class] || ![now isKindOfClass:NSDate.class]) return NO;
    NSTimeInterval age = [now timeIntervalSinceDate:readAt];
    return age >= 0 && age < 270; // the service expires the IDs after 300 s; keep a margin for the confirmation
}
NSDictionary *CGXSessionRevokeRequest(NSDictionary *sessions, NSDictionary *d, NSDate *readAt, NSDate *now) {
    NSString *catalog = [sessions isKindOfClass:NSDictionary.class] ? Str(sessions[@"catalogId"], 36) : nil;
    if (!catalog || CGXSessionRefusal(d) || !CGXSessionCatalogFresh(readAt, now)) return nil;
    BOOL listed = NO; for (id i in [sessions[@"items"] isKindOfClass:NSArray.class] ? sessions[@"items"] : @[]) if ([i isKindOfClass:NSDictionary.class] && [i[@"targetId"] isEqual:d[@"targetId"]]) listed = YES;
    return listed ? @{@"catalogId": catalog, @"targetId": d[@"targetId"], @"confirm": @YES} : nil;
}
NSDictionary *CGXSessionRevokeAllRequest(void) { return @{@"confirmRevokeAllSessions": @YES}; }
NSString *CGXSessionKindText(NSDictionary *d) {
    if (![d isKindOfClass:NSDictionary.class]) return nil;
    if ([d[@"kind"] isEqual:@"signed_out_trusted"]) return CGXL(@"Signed out · trusted device");
    if ([d[@"kind"] isEqual:@"unavailable"]) return CGXL(@"Details unavailable");
    return nil;
}
