#import "CGXSkillDetailsController.h"
#import "../common/CGXAccountFeatureForm.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXJournaledMutation.h"
#import "../common/CGXUnresolvedIntents.h"

static NSString *Text(id v) { return [v isKindOfClass:NSString.class] ? v : @""; }

@interface CGXSkillDetailsController : CGXAccountFeatureForm {
    NSString *_skillId, *_seenReceipt, *_recoveryId; CGXScopedOperation *_pending; BOOL _pendingReady; CGXJournaledMutation *_write; NSUInteger _generation; BOOL _visible;
}
- (id)initWithCore:(CGXAPICore *)core skill:(NSDictionary *)skill;
@end
@implementation CGXSkillDetailsController
- (id)initWithCore:(CGXAPICore *)core skill:(NSDictionary *)skill {
    if ((self = [super initWithCore:core navigator:nil title:Text(skill[@"name"])])) { _skillId = [skill[@"id"] copy]; _generation = CGXOperationContextGeneration(core); _write = [[CGXJournaledMutation alloc] initWithCore:core reconcile:@"skills.reconcile"]; _write.delegate = self; _pending = [self call]; } return self;
}
- (void)viewWillAppear:(BOOL)a { _visible = YES; [super viewWillAppear:a]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; _visible = NO; if (self.isMovingFromParentViewController) { [_read cancel]; [_write cancel]; } }
- (void)load { if (_generation == CGXOperationContextGeneration(_core)) { _pendingReady = NO; [_read perform:@"skills.get" parameters:@{@"skillId":_skillId}]; [_pending perform:@"skills.pending" parameters:@{@"skillId":_skillId}]; } }
- (void)render {
    NSMutableArray *rows = [NSMutableArray array]; NSDictionary *item = _read.result;
    if (_generation != CGXOperationContextGeneration(_core)) { item = nil; [rows addObject:[self note:CGXL(@"The session changed. Open this screen again.")]]; }
    if (item) {
        self.title = Text(item[@"displayName"]).length ? item[@"displayName"] : Text(item[@"name"]);
        [rows addObject:[self note:Text(item[@"description"])]];
        [rows addObject:[self value:CGXL(@"Status") value:[item[@"enabled"] boolValue] ? CGXL(@"Installed") : CGXL(@"Not installed") info:nil identifier:@"chat.skills.status"]];
        for (NSString *file in item[@"files"]) [rows addObject:[self note:file]];
        BOOL busy = [_write.phase isEqual:@"running"] || [_write.phase isEqual:@"reconciling"] || _pending.busy;
        BOOL unresolved = _recoveryId.length || [_write.phase isEqual:@"uncertain"] || ([_write.phase isEqual:@"done"] && !_write.verified);
        BOOL blocked = [_write.phase isEqual:@"blocked"] || CGXIntentIsUnresolved([@"skill:" stringByAppendingString:_skillId]);
        if (!busy && unresolved && CGXCanPerformOperation(_core, @"skills.reconcile")) [rows addObject:[self button:CGXL(@"Check result") info:@"check" identifier:@"chat.skills.check"]];
        else if (_pendingReady && !_pending.error && !busy && !unresolved && !blocked && !_read.busy && !_read.error && ![item[@"system"] boolValue] && [item[@"canRead"] boolValue]) {
            BOOL enabled = [item[@"enabled"] boolValue]; NSString *op = enabled ? @"skills.remove" : @"skills.install";
            if (CGXCanPerformOperation(_core, op) && (enabled || [item[@"safety"] isEqual:@"allowed"])) [rows addObject:[self button:enabled ? CGXL(@"Remove skill") : CGXL(@"Install skill") info:op identifier:enabled ? @"chat.skills.remove" : @"chat.skills.install"]];
        }
        if (!busy && ![item[@"enabled"] boolValue] && ![item[@"safety"] isEqual:@"allowed"]) [rows addObject:[self note:CGXL(@"This skill is not approved for installation.")]];
        if (busy) [rows addObject:[self note:CGXL(@"Checking…")]];
        if (_write.error) [rows addObject:[self note:CGXOperationErrorText(_write.error)]];
        if (_pending.error) [rows addObject:[self note:CGXOperationErrorText(_pending.error)]];
    }
    [self addStateOf:_read to:rows empty:nil hasItems:item != nil identifier:@"chat.skills.detail"]; self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]];
}
- (void)chatModelDidChange:(id)m {
    if (m == _pending && !_pending.busy && _generation == CGXOperationContextGeneration(_core)) {
        if ([_pending.operation isEqual:@"skills.pending"] && !_pending.error) {
            _pendingReady = YES; [_recoveryId release]; _recoveryId = [Text(_pending.result[@"operationId"]) copy];
        } else if ([_pending.operation isEqual:@"skills.reconcile"] && !_pending.error && [_pending.result[@"verified"] isEqual:@YES]) {
            CGXForgetUnresolvedIntent([@"skill:" stringByAppendingString:_skillId]); [_recoveryId release]; _recoveryId = nil; [self load];
        }
    }
    if (m == _write && [_write.phase isEqual:@"done"] && _write.verified && ![_seenReceipt isEqual:_write.operationId] && _visible && _generation == CGXOperationContextGeneration(_core)) {
        [_seenReceipt release]; _seenReceipt = [_write.operationId copy]; [self load];
    } [self render];
}
- (void)form:(CGXFormViewController *)form didSelectRow:(CGXFormRow *)row {
    NSString *op = [row.userInfo isKindOfClass:NSString.class] ? row.userInfo : nil;
    if ([op isEqual:@"check"]) { if (_write.operationId) [_write reconcile]; else if (_recoveryId.length) [_pending perform:@"skills.reconcile" parameters:@{@"operationId":_recoveryId}]; return; }
    if (![@[@"skills.install", @"skills.remove"] containsObject:op ?: @""]) { [super form:form didSelectRow:row]; return; }
    BOOL remove = [op isEqual:@"skills.remove"]; NSUInteger gen = _generation;
    CGXConfirm(self.view.window ?: self.view, self.title, remove ? CGXL(@"Remove skill") : CGXL(@"Install skill"), remove, ^{
        if (!_visible || gen != CGXOperationContextGeneration(_core)) return;
        [_write perform:op parameters:@{@"skillId":_skillId} intent:[@"skill:" stringByAppendingString:_skillId]];
    });
}
- (void)dealloc { _write.delegate = nil; [_write cancel]; [_write release]; [_skillId release]; [_seenReceipt release]; [_recoveryId release]; [super dealloc]; }
@end

UIViewController *CGXSkillDetailsScreen(CGXAPICore *core, NSDictionary *skill) {
    return [[[CGXSkillDetailsController alloc] initWithCore:core skill:skill] autorelease];
}
