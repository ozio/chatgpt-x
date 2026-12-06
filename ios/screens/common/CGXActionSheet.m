#import "CGXActionSheet.h"
#import "../../ui/CGXTheme.h"
#import "../../localization/CGXLocalization.h"

// The choice is delivered once, AFTER the sheet is gone (-didDismissWithButtonIndex:). On iOS 6
// a modal presented from -clickedButtonAtIndex: starts while the sheet's own temporary window
// is still key; on the iPhone the presented sheet was lost with that window (an empty jade bar
// over the window's hidden web view). Every delegate stays alive until its own sheet is
// dismissed (UIActionSheet does not retain it), so a second sheet never frees the first one's.
// A sheet dismissed by the system (background) reports its cancel index: no choice.
static NSMutableSet *gPresentedActionSheets;
@interface CGXActionSheetDelegate : NSObject <UIActionSheetDelegate> { @public void (^chosen)(NSInteger, NSString *); NSInteger first; BOOL delivered; }
@end
@implementation CGXActionSheetDelegate
- (void)actionSheet:(UIActionSheet *)s didDismissWithButtonIndex:(NSInteger)i {
    if (delivered) return; // exactly once
    delivered = YES; [[self retain] autorelease]; [gPresentedActionSheets removeObject:self];
    void (^c)(NSInteger, NSString *) = [[chosen copy] autorelease]; [chosen release]; chosen = nil;
    NSInteger index = (i == s.cancelButtonIndex || i < 0 || i >= s.numberOfButtons) ? -1 : (i == s.destructiveButtonIndex ? -2 : i - first);
    NSString *title = index != -1 ? [s buttonTitleAtIndex:i] : nil;
    s.delegate = nil;
    if (c) c(index, title);
}
- (void)dealloc { [chosen release]; [super dealloc]; }
@end

static UIActionSheet *CGXBuildActionSheet(NSString *title, NSArray *buttons, NSString *destructive, void (^chosen)(NSInteger, NSString *)) {
    if (!gPresentedActionSheets) gPresentedActionSheets = [NSMutableSet new];
    CGXActionSheetDelegate *current = [[[CGXActionSheetDelegate alloc] init] autorelease];
    current->chosen = [chosen copy];
    [gPresentedActionSheets addObject:current]; // kept until its sheet is dismissed
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:title delegate:current cancelButtonTitle:nil destructiveButtonTitle:destructive otherButtonTitles:nil] autorelease];
    current->first = destructive ? 1 : 0;
    for (NSString *b in buttons) [s addButtonWithTitle:b];
    if (!CGXIsPad()) {
        s.cancelButtonIndex = [s addButtonWithTitle:CGXL(@"Cancel")];
    }
    return s;
}

void CGXShowActionSheet(UIView *view, NSString *title, NSArray *buttons, NSString *destructive, void (^chosen)(NSInteger index, NSString *title)) {
    if (!view) return;
    UIActionSheet *s = CGXBuildActionSheet(title, buttons, destructive, chosen);
    [s showInView:view];
}

void CGXShowActionSheetFromBarButtonItem(UIBarButtonItem *item, UIView *fallbackView, NSString *title, NSArray *buttons, NSString *destructive, void (^chosen)(NSInteger index, NSString *title)) {
    if (!item && !fallbackView) return;
    UIActionSheet *s = CGXBuildActionSheet(title, buttons, destructive, chosen);
    if (CGXIsPad() && item) [s showFromBarButtonItem:item animated:YES];
    else [s showInView:fallbackView];
}

void CGXShowActionSheetFromRect(CGRect rect, UIView *view, NSString *title, NSArray *buttons, NSString *destructive, void (^chosen)(NSInteger index, NSString *title)) {
    if (!view) return;
    UIActionSheet *s = CGXBuildActionSheet(title, buttons, destructive, chosen);
    if (CGXIsPad() && !CGRectIsEmpty(rect)) [s showFromRect:rect inView:view animated:YES];
    else [s showInView:view];
}
