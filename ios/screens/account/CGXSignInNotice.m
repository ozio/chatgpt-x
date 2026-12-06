#import "CGXSignInNotice.h"
#import "../../localization/CGXLocalization.h"

NSDictionary *CGXSignInNotice(NSDictionary *interaction) {
    NSString *state = [interaction isKindOfClass:[NSDictionary class]] ? interaction[@"state"] : nil;
    if (![state isKindOfClass:[NSString class]] || ![@[@"idle", @"interactive", @"complete", @"cancelled", @"failed"] containsObject:state]) state = @"idle";
    NSString *text = @"";
    if ([state isEqual:@"interactive"]) text = [interaction[@"provider"] isEqual:@"google"] ? CGXL(@"Continue with Google on the service page. A code from your authenticator app is entered there too.") : CGXL(@"Enter your e-mail and password on the service page. A code from your authenticator app is entered there too.");
    // cancelled: no text. The person closed the page themselves; the screen simply
    // returns to «Log in», and saying so again only reads as an error.
    else if ([state isEqual:@"failed"]) text = CGXL(@"Login did not complete. Try again.");
    return @{@"phase": state, @"text": text};
}
