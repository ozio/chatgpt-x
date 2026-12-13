#import "CGXClientPreferences.h"
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXRequestOutcome.h"
#import "../attachments/CGXFilePresentation.h"
#import "../account/CGXAccountFeatureNavigation.h"
#import "../../localization/CGXLocalization.h"
#import "../../chat/CGXChatUIState.h"
#import "../../chat/CGXChatScreens.h"
#import "CGXChecklistViewController.h"
#import "CGXTheme.h"
#import "CGXHUD.h"

@interface CGXClientPreferencesController : CGXSettingsFormController { NSString *_kind; }
- (id)initWithCore:(CGXAPICore *)core kind:(NSString *)kind;
@end
@implementation CGXClientPreferencesController
- (id)initWithCore:(CGXAPICore *)core kind:(NSString *)kind {
    NSString *t = [kind isEqual:@"language"] ? CGXL(@"App language") : [kind isEqual:@"storage"] ? CGXL(@"Storage") : CGXL(@"Appearance");
    if ((self = [super initWithCore:core title:t])) _kind = [kind copy];
    return self;
}
- (void)load { [_read perform:([_kind isEqual:@"storage"] ? @"cache.status" : @"clientPreferences.get") parameters:@{}]; }
- (CGXFormRow *)check:(NSString *)t value:(NSString *)v current:(NSString *)cur { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowCheck title:t]; r.checked = [cur isEqual:v]; r.userInfo = v; r.identifier = [NSString stringWithFormat:@"chat.%@.%@", _kind, v]; return r; }
- (void)render {
    NSMutableArray *sections = [NSMutableArray array]; CGXFormSection *issue = [self issueSection]; if (issue) [sections addObject:issue];
    NSDictionary *r = _read.result;
    if ([_kind isEqual:@"storage"]) {
        if (r) { CGXFormSection *s = [CGXFormSection sectionWithTitle:CGXL(@"Temporary files") rows:@[[self row:CGXFormRowValue title:CGXL(@"Size") value:CGXFormatByteCount([r[@"bytes"] unsignedLongLongValue]) identifier:@"chat.storage.bytes"], [self row:CGXFormRowValue title:CGXL(@"Files") value:[r[@"files"] description] identifier:@"chat.storage.files"]]];
            s.footer = CGXL(@"Chats, recordings and downloads stay."); [sections addObject:s];
            CGXFormRow *b = [self button:CGXL(@"Clear temporary files") identifier:@"chat.storage.clear" info:@"clear"]; b.destructive = YES; b.enabled = [r[@"files"] unsignedIntegerValue] > 0;
            [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[b]]]; }
    } else if (r) {
        BOOL lang = [_kind isEqual:@"language"];
        NSString *cur = lang ? r[@"language"] : r[@"theme"];
        // A stored "system" theme is light on iOS 6. The screen only offers light and dark.
        if (!lang && ![cur isEqual:@"dark"]) cur = @"light";
        NSArray *rows = lang ? @[[self check:CGXL(@"As on the iPhone") value:@"system" current:cur], [self check:CGXL(@"Language name: English") value:@"en" current:cur], [self check:CGXL(@"Language name: Russian") value:@"ru" current:cur]]
                             : @[[self check:CGXL(@"Light") value:@"light" current:cur], [self check:CGXL(@"Dark") value:@"dark" current:cur]];
        CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
        if (lang) s.footer = CGXL(@"Applies after a restart. Chats are not translated.");
        [sections addObject:s];
    }
    self.sections = sections;
}
- (void)selected:(CGXFormRow *)row {
    if ([row.userInfo isEqual:@"clear"]) {
        UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXL(@"Remove ChatGPT X's temporary files from this iPhone?") delegate:(id<UIActionSheetDelegate>)self cancelButtonTitle:CGXL(@"Cancel") destructiveButtonTitle:CGXL(@"Clear") otherButtonTitles:nil] autorelease];
        [s showInView:self.view.window ?: self.view]; return;
    }
    if (![row.userInfo isKindOfClass:NSString.class]) return;
    BOOL lang = [_kind isEqual:@"language"]; NSString *v = row.userInfo;
    [_read perform:(lang ? @"clientPreferences.language" : @"clientPreferences.theme") parameters:@{(lang ? @"language" : @"theme"): v}];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i { if (i == s.destructiveButtonIndex) [_read perform:@"cache.clear" parameters:@{}]; }
// Apply what the local preference store returned (not the tapped value).
- (void)chatModelDidChange:(id)model {
    NSDictionary *r = _read.result;
    if (model == _read && !_read.busy && !_read.error && r) {
        if ([_read.operation isEqual:@"clientPreferences.theme"]) CGXChatSetAppearance([r[@"effectiveTheme"] isEqual:@"dark"]);
        if ([_read.operation isEqual:@"clientPreferences.language"]) {
            NSString *l = r[@"language"];
            if ([l isEqual:@"system"]) [NSUserDefaults.standardUserDefaults removeObjectForKey:@"AppleLanguages"]; // app domain only
            else if ([@[@"en", @"ru"] containsObject:l ?: @""]) [NSUserDefaults.standardUserDefaults setObject:@[l] forKey:@"AppleLanguages"];
            [NSUserDefaults.standardUserDefaults synchronize];
            [CGXHUD showText:CGXL(@"The language changes after a restart.") kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];
        }
        if ([_read.operation isEqual:@"cache.clear"]) [CGXHUD showText:CGXL(@"Temporary files removed.") kind:CGXHUDDone inView:self.view.window seconds:0];
    }
    [super chatModelDidChange:model];
}
- (void)dealloc { [_kind release]; [super dealloc]; }
@end

UIViewController *CGXCreateClientPreferences(CGXAPICore *core, NSString *kind) {
    return [[[CGXClientPreferencesController alloc] initWithCore:core kind:kind] autorelease];
}
