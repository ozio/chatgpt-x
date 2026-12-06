#import "CGXAccountControlPresentation.h"
#import "../../localization/CGXLocalization.h"

NSString *const CGXDeleteConfirmationWord = @"DELETE";

static NSString *Str(id v, NSUInteger max) { return [v isKindOfClass:NSString.class] && [v length] && [v length] <= max ? v : nil; }
static NSNumber *Count(id v) { return [v isKindOfClass:NSNumber.class] && strcmp([v objCType], @encode(BOOL)) != 0 && [v longLongValue] >= 0 ? v : nil; }
static NSString *Trim(NSString *s) { return [s isKindOfClass:NSString.class] ? [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : nil; }

#pragma mark - Memories and settings

NSDictionary *CGXMemoryDeleteRequest(NSDictionary *m) {
    if (![m isKindOfClass:NSDictionary.class]) return nil;
    NSString *rev = Str(m[@"revision"], 64), *ident = Str(m[@"id"], 128);
    return rev && ident ? @{@"expectedRevision": rev, @"memoryId": ident, @"confirmed": @YES} : nil;
}
BOOL CGXMemoryIsPriority(NSDictionary *m) { return [m isKindOfClass:NSDictionary.class] && [m[@"status"] isEqual:@"warm"]; }
NSDictionary *CGXMemoryPrioritizeRequest(NSDictionary *m) {
    if (![m isKindOfClass:NSDictionary.class] || CGXMemoryIsPriority(m)) return nil;
    NSString *rev = Str(m[@"revision"], 64), *ident = Str(m[@"id"], 128);
    return rev && ident ? @{@"expectedRevision": rev, @"memoryId": ident} : nil;
}
NSDictionary *CGXMemoryDeleteAllRequest(NSDictionary *list) {
    if (![list isKindOfClass:NSDictionary.class] || ![list[@"items"] isKindOfClass:NSArray.class] || ![list[@"items"] count]) return nil;
    if ([list[@"query"] isKindOfClass:NSString.class] && [list[@"query"] length]) return nil; // a search result is not the whole list
    NSString *rev = Str(list[@"revision"], 64);
    return rev ? @{@"expectedRevision": rev, @"confirmed": @YES} : nil;
}
NSDictionary *CGXSettingRequest(NSDictionary *state, BOOL enabled) {
    NSString *rev = [state isKindOfClass:NSDictionary.class] ? Str(state[@"revision"], 64) : nil;
    return rev ? @{@"expectedRevision": rev, @"enabled": @(enabled)} : nil;
}
NSString *CGXMemorySearchQuery(NSString *typed) {
    NSString *q = Trim(typed);
    if (!q.length) return nil;
    if (q.length > 1000) q = Trim([q substringToIndex:[q rangeOfComposedCharacterSequenceAtIndex:1000].location]);
    return q.length ? q : nil;
}
NSArray *CGXMemoryFilter(NSArray *items, NSString *query) {
    NSString *q = CGXMemorySearchQuery(query); NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *m in [items isKindOfClass:NSArray.class] ? items : @[]) {
        if (![m isKindOfClass:NSDictionary.class] || ![m[@"content"] isKindOfClass:NSString.class]) continue;
        if (!q || [m[@"content"] rangeOfString:q options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound) [out addObject:m];
    }
    return out;
}
static NSString *Grouped(NSNumber *n) {
    NSNumberFormatter *f = [[[NSNumberFormatter alloc] init] autorelease]; f.numberStyle = NSNumberFormatterDecimalStyle;
    return [f stringFromNumber:n];
}
NSString *CGXMemoryCapacityText(NSDictionary *c) {
    if (![c isKindOfClass:NSDictionary.class]) return nil;
    NSNumber *pct = Count(c[@"percentUsed"]), *used = Count(c[@"usedTokens"]), *max = Count(c[@"maxTokens"]);
    if (pct && pct.intValue <= 100) return [NSString stringWithFormat:CGXL(@"Memory is %d%% full"), pct.intValue];
    if (used && max && max.longLongValue > 0) return [NSString stringWithFormat:CGXL(@"%@ of %@ tokens used"), Grouped(used), Grouped(max)];
    return nil;
}
BOOL CGXMemoryAlmostFull(NSDictionary *c) {
    if (![c isKindOfClass:NSDictionary.class]) return NO;
    NSNumber *pct = Count(c[@"percentUsed"]), *used = Count(c[@"usedTokens"]), *max = Count(c[@"maxTokens"]);
    if (pct) return pct.intValue >= 80;
    return used && max && max.longLongValue > 0 && used.doubleValue >= 0.8 * max.doubleValue;
}

#pragma mark - Account requests

BOOL CGXDeleteConfirmationValid(NSString *typed) { return [Trim(typed) isEqualToString:CGXDeleteConfirmationWord]; }
NSDictionary *CGXDeleteAccountRequest(NSString *typed) {
    return CGXDeleteConfirmationValid(typed) ? @{@"confirmed": @YES, @"confirmation": CGXDeleteConfirmationWord} : nil;
}
NSDictionary *CGXExportRequest(void) { return @{@"confirmed": @YES}; }

NSString *CGXAccountActionText(id a) {
    if ([a isEqual:@"reauthenticate"]) return CGXL(@"The service asks you to sign in again first. Sign in on the web, then make the request again.");
    if ([a isEqual:@"verify_phone"]) return CGXL(@"The service asks you to verify your phone number first. Continue on the web.");
    if ([a isEqual:@"add_email"]) return CGXL(@"Your account needs an e-mail address first. Continue on the web.");
    if ([a isEqual:@"wait_for_export"]) return CGXL(@"An export is already being prepared. Wait for its e-mail before you request another one.");
    if ([a isEqual:@"contact_organization"]) return CGXL(@"Your organization manages this account. Ask its administrator.");
    if ([a isEqual:@"transfer_workspace_ownership"]) return CGXL(@"You own a workspace. Transfer its ownership on the web before you delete the account.");
    return nil;
}
NSString *CGXAccountReceiptText(NSDictionary *r, NSString *command) {
    if (![r isKindOfClass:NSDictionary.class]) return nil;
    BOOL del = [command isEqual:@"privacy.deleteAccount"];
    NSString *action = CGXAccountActionText(r[@"actionRequired"]), *state = r[@"state"];
    if (action) return action;
    if ([state isEqual:@"rejected"]) return CGXL(@"The service did not accept the request.");
    if ([state isEqual:@"verified"] && [r[@"verified"] isEqual:@YES])
        return del ? CGXL(@"Your account is deleted. ChatGPT X will sign out.") : CGXL(@"The service confirmed your export request. The download link will arrive by e-mail.");
    if (([state isEqual:@"acknowledged"] || [state isEqual:@"verified"]) && [r[@"serverAcknowledged"] isEqual:@YES])
        return del ? CGXL(@"The service accepted the request to delete your account. ChatGPT X will sign out.")
                   : ([r[@"delivery"] isEqual:@"email"] ? CGXL(@"The service accepted your export request. The download link will arrive by e-mail when the export is ready.")
                                                         : CGXL(@"The service accepted your export request."));
    return CGXL(@"The result of the request is not known yet.");
}
NSString *CGXAccountStatusText(NSDictionary *s) {
    if (![s isKindOfClass:NSDictionary.class] || ![s[@"state"] isKindOfClass:NSString.class]) return nil;
    NSDictionary *r = [s[@"receipt"] isKindOfClass:NSDictionary.class] ? s[@"receipt"] : nil; NSString *state = s[@"state"];
    if ([state isEqual:@"completed"]) return r ? CGXAccountReceiptText(r, s[@"command"]) : CGXL(@"The service finished the request.");
    if ([state isEqual:@"rejected"]) return CGXAccountActionText(r[@"actionRequired"]) ?: CGXL(@"The service did not accept the request.");
    if ([state isEqual:@"reserved"]) return CGXL(@"The request was started, but its result is not known yet.");
    if ([state isEqual:@"uncertain"]) return CGXL(@"The result of the request is not known yet.");
    return nil;
}
BOOL CGXAccountStatusSettled(NSDictionary *s, NSString *operationId) {
    return [s isKindOfClass:NSDictionary.class] && operationId && [s[@"operationId"] isEqual:operationId] && ([s[@"state"] isEqual:@"completed"] || [s[@"state"] isEqual:@"rejected"]);
}
