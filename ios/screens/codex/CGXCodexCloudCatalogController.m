#import "CGXCodexCloudCatalogController.h"
#import "../common/CGXAccountFeatureForm.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXChatModelDelegate.h"
#import "../common/CGXRequestOutcome.h"

static NSString *Text(id v) { return [v isKindOfClass:NSString.class] ? v : @""; }

@interface CGXCodexCloudDetailController : CGXAccountFeatureForm { NSString *_identifier; BOOL _environment; }
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav identifier:(NSString *)identifier environment:(BOOL)environment;
@end
@implementation CGXCodexCloudDetailController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav identifier:(NSString *)identifier environment:(BOOL)environment {
    if ((self = [super initWithCore:core navigator:nav title:environment ? CGXL(@"Environment") : CGXL(@"Codex task")])) { _identifier = [identifier copy]; _environment = environment; } return self;
}
- (void)load { [_read perform:_environment ? @"codex.environment.get" : @"codex.task.get" parameters:@{_environment ? @"environmentId" : @"taskId":_identifier}]; }
- (void)render {
    NSMutableArray *rows = [NSMutableArray array]; NSDictionary *r = _read.result;
    if (r) {
        NSString *title = Text(r[_environment ? @"label" : @"title"]); if (title.length) { self.title = title; [rows addObject:[self note:title]]; }
        if (Text(r[@"status"]).length) [rows addObject:[self value:CGXL(@"Status") value:r[@"status"] info:nil identifier:@"chat.codex.status"]];
        NSString *summary = Text(r[_environment ? @"description" : @"summary"]); if (summary.length) [rows addObject:[self note:summary]];
        if (!_environment && Text(r[@"environmentId"]).length && CGXCanPerformOperation(_core, @"codex.environment.get")) [rows addObject:[self button:CGXL(@"Environment") info:r[@"environmentId"] identifier:@"chat.codex.environment"]];
    }
    [self addStateOf:_read to:rows empty:nil hasItems:r != nil identifier:@"chat.codex.detail"];
    self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]];
}
- (void)form:(CGXFormViewController *)form didSelectRow:(CGXFormRow *)row {
    if ([row.identifier isEqual:@"chat.codex.environment"]) [self.navigationController pushViewController:[[[CGXCodexCloudDetailController alloc] initWithCore:_core navigator:_nav identifier:row.userInfo environment:YES] autorelease] animated:YES];
    else [super form:form didSelectRow:row];
}
- (void)dealloc { [_identifier release]; [super dealloc]; }
@end
@interface CGXCodexCloudCatalogController : CGXAccountFeatureForm { CGXOperationPager *_tasks; }
@end
@implementation CGXCodexCloudCatalogController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title {
    if ((self = [super initWithCore:core navigator:nav title:title])) _tasks = [self pager:@"codex.home" parameters:@{} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"]; return self;
}
- (void)load { [_tasks reload]; }
- (void)render {
    NSMutableArray *tasks = [NSMutableArray array], *envs = [NSMutableArray array];
    for (NSDictionary *t in _tasks.items) { CGXFormRow *r = [self value:Text(t[@"title"]) value:Text(t[@"status"]) info:@{@"task":t[@"id"]} identifier:@"chat.codex.task"]; r.enabled = CGXCanPerformOperation(_core, @"codex.task.get"); [tasks addObject:r]; }
    [self addStateOfPager:_tasks to:tasks empty:CGXL(@"No Codex tasks yet.") identifier:@"chat.codex.home"];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *page in _tasks.pageResults) for (NSDictionary *e in page[@"environments"]) {
        if ([seen containsObject:e[@"id"]]) continue; [seen addObject:e[@"id"]];
        CGXFormRow *r = [self value:Text(e[@"label"]) value:nil info:@{@"environment":e[@"id"]} identifier:@"chat.codex.environment_row"]; r.enabled = CGXCanPerformOperation(_core, @"codex.environment.get"); [envs addObject:r];
    }
    NSMutableArray *sections = [NSMutableArray arrayWithObject:[CGXFormSection sectionWithTitle:CGXL(@"Cloud tasks") rows:tasks]];
    if (envs.count) [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Environments") rows:envs]]; self.sections = sections;
}
- (void)form:(CGXFormViewController *)form didSelectRow:(CGXFormRow *)row {
    NSDictionary *info = [row.userInfo isKindOfClass:NSDictionary.class] ? row.userInfo : nil;
    if (info[@"task"] || info[@"environment"]) [self.navigationController pushViewController:[[[CGXCodexCloudDetailController alloc] initWithCore:_core navigator:_nav identifier:info[@"task"] ?: info[@"environment"] environment:info[@"environment"] != nil] autorelease] animated:YES];
    else [super form:form didSelectRow:row];
}
@end

UIViewController *CGXCodexCloudCatalogScreen(CGXAPICore *core, id<CGXChatNavigator> navigator) {
    return [[[CGXCodexCloudCatalogController alloc] initWithCore:core navigator:navigator title:CGXL(@"Codex")] autorelease];
}
