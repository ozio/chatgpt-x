#import "CGXChatDrawerExtensions.h"
#import "CGXOperationAccess.h"
#import "../images/CGXGeneratedImageLibraryController.h"
#import "../codex/CGXCodexCloudCatalogController.h"
#import "../../localization/CGXLocalization.h"

NSArray *CGXChatDrawerExtensionEntries(CGXAPICore *core) {
    NSMutableArray *entries = [NSMutableArray array];
    if (CGXCanPerformOperation(core, @"images.library")) [entries addObject:@{@"key":@"images", @"title":CGXL(@"Images"), @"glyph":@"images", @"identifier":@"chat.drawer.images"}];
    if (CGXCanPerformOperation(core, @"codex.home")) [entries addObject:@{@"key":@"codex", @"title":CGXL(@"Codex"), @"glyph":@"cloud", @"identifier":@"chat.drawer.codex"}];
    return entries;
}

UIViewController *CGXChatDrawerExtensionScreen(CGXAPICore *core, NSString *key, id<CGXChatNavigator> navigator) {
    if ([key isEqual:@"images"] && CGXCanPerformOperation(core, @"images.library")) return CGXGeneratedImageLibraryScreen(core, navigator);
    if ([key isEqual:@"codex"] && CGXCanPerformOperation(core, @"codex.home")) return CGXCodexCloudCatalogScreen(core, navigator);
    return nil;
}
