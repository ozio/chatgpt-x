#import <Foundation/Foundation.h>
#import "../../ios/api/account-features/CGXAccountFeatureAdmission.h"
#import "../../ios/api/account-features/CGXAccountFeatureCore.h"
#import "../../ios/api/attachments/CGXAttachmentPolicy.h"
#import "../../ios/chat/CGXInstalledState.h"

static NSUInteger checks;
#define Check(condition) do { \
    checks++; \
    if (!(condition)) { fprintf(stderr, "account feature admission failed at line %d\n", __LINE__); exit(1); } \
} while (0)

static void CheckExtendedJournalCompatibility(void) {
    NSDictionary *installed = @{@"group-conversations":@"5a", @"shared-library":@"5b",
        @"study-tools":@"5c", @"account-governance":@"5d", @"family-safety":@"5e"};
    for (NSString *name in installed) {
        Check([CGXJournalDirectoryForExtendedFeature(name) isEqual:installed[name]]);
    }
}
static NSDictionary *ReadJSON(NSString *path) {
    NSData *data = [NSData dataWithContentsOfFile:path];
    return data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
}

static NSMutableDictionary *MutableManifest(NSDictionary *manifest) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:manifest options:0 error:NULL];
    return [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:NULL];
}

static void CheckRejection(NSDictionary *manifest, NSDictionary *extensions) {
    NSError *error = nil;
    Check(CGXAccountFeatureAdmission(manifest, extensions, &error) == nil);
    Check([error.userInfo[@"code"] isEqual:@"invalid_request"]);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        CheckExtendedJournalCompatibility();
        Check(argc == 5);
        NSDictionary *base = CGXAttachmentRegistry(ReadJSON(@(argv[1])));
        NSDictionary *manifest = ReadJSON(@(argv[2]));
        NSString *support = @(argv[4]);
        NSArray *modules = CGXAccountFeatureModuleIDs();
        NSArray *installedNames = @[@"6a", @"6b", @"6c", @"6d", @"6e", @"6f"];
        Check(modules.count == installedNames.count);
        NSMutableDictionary *extensions = [NSMutableDictionary dictionary];
        for (NSUInteger index = 0; index < modules.count; index++) {
            NSString *module = modules[index];
            NSString *path = [[support stringByAppendingPathComponent:module] stringByAppendingPathComponent:@"contracts.json"];
            NSDictionary *extension = ReadJSON(path);
            Check(extension != nil);
            Check([CGXJournalDirectoryForAccountFeature(module) isEqual:installedNames[index]]);
            extensions[module] = extension;
        }

        NSError *error = nil;
        NSDictionary *accepted = CGXAccountFeatureAdmission(manifest, extensions, &error);
        Check(accepted != nil && error == nil);
        Check([accepted[@"tiers"] count] == 150);
        Check([accepted[@"granted"] count] == modules.count);
        Check([accepted[@"tiers"][@"locked.pin.verify"] isEqual:@"candidate_read"]);
        Check([accepted[@"tiers"][@"conversations.branch"] isEqual:@"user_action"]);
        Check([accepted[@"granted"][@"conversation-access"] containsObject:@"conversations.branch"]);

        NSDictionary *registry = CGXAccountFeatureRegistry(base, extensions, &error);
        Check(registry != nil && error == nil);
        Check([registry[@"operations"] count] == 297);
        NSMutableDictionary *operations = [NSMutableDictionary dictionary];
        for (NSDictionary *operation in registry[@"operations"]) operations[operation[@"id"]] = operation;
        Check(operations.count == 297);
        for (NSString *module in modules) {
            NSSet *granted = accepted[@"granted"][module];
            for (NSDictionary *operation in extensions[module][@"operations"]) {
                NSString *identifier = operation[@"id"];
                NSDictionary *entry = manifest[@"operations"][identifier];
                Check([entry[@"module"] isEqual:module]);
                Check([operations[identifier] isEqual:operation]);
                Check([granted containsObject:identifier] == ![entry[@"tier"] isEqual:@"denied"]);
            }
        }

        for (NSString *kind in @[@"missing", @"extra", @"owner", @"confirmation", @"source", @"evidence", @"readTier", @"localTier"]) {
            NSMutableDictionary *invalid = MutableManifest(manifest);
            NSMutableDictionary *branch = invalid[@"operations"][@"conversations.branch"];
            if ([kind isEqual:@"missing"]) [invalid[@"operations"] removeObjectForKey:@"locked.status"];
            if ([kind isEqual:@"extra"]) invalid[@"operations"][@"synthetic.extra"] = @{@"tier": @"local", @"module": @"conversation-access"};
            if ([kind isEqual:@"owner"]) branch[@"module"] = @"workspace-integrations";
            if ([kind isEqual:@"confirmation"]) branch[@"requiresConfirmation"] = @NO;
            if ([kind isEqual:@"source"]) branch[@"source"] = @"untrusted.json";
            if ([kind isEqual:@"evidence"]) {
                branch[@"tier"] = @"live_verified";
                branch[@"evidence"] = @{};
            }
            if ([kind isEqual:@"readTier"]) branch[@"tier"] = @"candidate_read";
            if ([kind isEqual:@"localTier"]) invalid[@"operations"][@"locked.status"][@"tier"] = @"local";
            CheckRejection(invalid, extensions);
        }

        NSMutableDictionary *denied = MutableManifest(manifest);
        denied[@"operations"][@"conversations.branch"][@"tier"] = @"denied";
        NSDictionary *withDenial = CGXAccountFeatureAdmission(denied, extensions, NULL);
        Check(withDenial != nil && ![withDenial[@"granted"][@"conversation-access"] containsObject:@"conversations.branch"]);

        [extensions removeObjectForKey:@"account-sessions"];
        CheckRejection(manifest, extensions);
        Check(CGXAccountFeatureRegistry(base, extensions, NULL) == nil);
        CheckRejection((id)@[], extensions);

        printf("ACCOUNT_FEATURE_ADMISSION_REPLAY_OK checks=%lu operations=%lu\n", (unsigned long)checks, (unsigned long)operations.count);
    }
    return 0;
}
