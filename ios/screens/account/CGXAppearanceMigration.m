#import "CGXAppearanceMigration.h"
#import "../common/CGXOperationAccess.h"
#include <sys/stat.h>
#include <errno.h>

BOOL CGXMigrateChatAppearance(CGXAPICore *core, NSString *path, id choice) {
    if (![path isKindOfClass:NSString.class] || !path.isAbsolutePath || ![choice isKindOfClass:NSNumber.class] || !CGXCanPerformOperation(core, @"clientPreferences.theme")) return NO;
    int v = [choice intValue]; if ((v != 0 && v != 1) || [choice doubleValue] != v) return NO;
    struct stat st; if (!lstat(path.fileSystemRepresentation, &st) || errno != ENOENT) return NO; // an established (or unreadable) preferences store stays as it is
    [core perform:@"clientPreferences.theme" parameters:@{@"theme": v ? @"dark" : @"light"} event:nil completion:^(NSDictionary *r, NSError *e) { (void)r; (void)e; }];
    return YES;
}
