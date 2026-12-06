#import "CGXSubscriptionPlans.h"
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXRequestOutcome.h"
#import "../attachments/CGXFilePresentation.h"
#import "CGXAccountFeatureNavigation.h"
#import "../../localization/CGXLocalization.h"
#import "../../chat/CGXChatUIState.h"
#import "../../chat/CGXChatScreens.h"
#import "CGXChecklistViewController.h"
#import "CGXTheme.h"
#import "CGXHUD.h"

@interface CGXSubscriptionPlansController : CGXSettingsFormController { NSString *_country; }
@end
@implementation CGXSubscriptionPlansController
- (void)load {
    NSString *c = [[[NSLocale currentLocale] objectForKey:NSLocaleCountryCode] uppercaseString];
    [_country release]; _country = (c.length == 2 && [c rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZ"] invertedSet]].location == NSNotFound) ? [c copy] : nil;
    if (_country) [_read perform:@"subscription.plans" parameters:@{@"countryCode": _country}];
}
- (NSString *)amount:(id)v currency:(NSString *)cur { return [v isKindOfClass:NSNumber.class] ? [NSString stringWithFormat:@"%@ %@", v, cur] : @"—"; }
- (void)render {
    NSMutableArray *sections = [NSMutableArray array]; CGXFormSection *issue = [self issueSection]; if (issue) [sections addObject:issue];
    NSDictionary *r = _read.result;
    if (!_country) [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[[self note:CGXL(@"Region is not set.")]]]];
    if (r) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSDictionary *i in r[@"items"]) { CGXFormRow *row = [self row:CGXFormRowValue title:[i[@"plan"] capitalizedString] value:[self amount:i[@"monthlyAmount"] currency:r[@"currencyCode"]] identifier:[@"chat.plans." stringByAppendingString:i[@"plan"]]];
            row.subtitle = [NSString stringWithFormat:CGXL(@"Month: %@ · year: %@"), [self amount:i[@"monthlyAmount"] currency:r[@"currencyCode"]], [self amount:i[@"yearlyAmount"] currency:r[@"currencyCode"]]]; [rows addObject:row]; }
        CGXFormSection *s = [CGXFormSection sectionWithTitle:[NSString stringWithFormat:CGXL(@"Catalogue for %@"), r[@"countryCode"]] rows:rows];
        s.footer = CGXL(@"Buying is on the web page."); [sections addObject:s];
    }
    if (CGXCanPerformOperation(_core, @"subscription.openPlans")) [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[[self handoff:CGXL(@"Compare plans in Safari") op:@"subscription.openPlans" identifier:@"chat.plans.open"]]]];
    self.sections = sections;
}
- (void)dealloc { [_country release]; [super dealloc]; }
@end

UIViewController *CGXCreateSubscriptionPlans(CGXAPICore *core) {
    return [[[CGXSubscriptionPlansController alloc] initWithCore:core title:CGXL(@"Plans")] autorelease];
}
