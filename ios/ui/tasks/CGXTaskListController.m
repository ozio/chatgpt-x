// «Задачи»: the paged list (tasks.list with the
// opaque nextCursor sent back unchanged and a «Show» filter: all / scheduled / paused / finished),
// «New task…» (tasks.create), and the task card (tasks.get): request, schedule, next runs, time
// zone, timing, model. The card's writes — «Active» (tasks.setEnabled), «Edit…» (tasks.update),
// «Change schedule…» (tasks.setSchedule), «Run now» (tasks.runNow), «Delete task» (tasks.delete)
// — are bound to the task's freshly read revision, appear only for a task the account can manage
// and only when the operation is granted, and run after an explicit tap (confirmation for run and
// delete). The editors read the task again (tasks.get) before they offer anything. The schedule is
// edited with form rows and choice lists only (the kit has no date picker); a schedule this editor
// cannot represent is shown read-only and sent back unchanged. An unknown outcome offers only the
// read-only tasks.reconcile, never a resend.
#import "../common/CGXJournaledMutation.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXUnresolvedIntents.h"
#import "../common/CGXChatModelDelegate.h"
#import "../common/CGXAccountFeatureForm.h"
#import "../common/CGXFormMutation.h"
#import "CGXTaskListController.h"
#import "CGXTaskSchedule.h"
#import "../../chat/CGXChatScreens.h"
#import "CGXHUD.h"

#pragma mark - Shared pieces

static NSArray *NextRuns(NSDictionary *t, NSUInteger max) {
    NSMutableArray *out = [NSMutableArray array];
    for (id v in [t[@"nextRunTimes"] isKindOfClass:NSArray.class] ? t[@"nextRunTimes"] : @[]) { NSString *d = CGXRelativeDate(v); if (d) [out addObject:d]; if (out.count >= max) break; }
    return out;
}
static NSString *ScheduleText(NSDictionary *t) {
    NSTimeZone *tz = [t[@"timezone"] isKindOfClass:NSString.class] ? [NSTimeZone timeZoneWithName:t[@"timezone"]] : nil;
    return (tz ? CGXTaskScheduleText(CGXTaskScheduleParse(t[@"schedule"], tz)) : nil) ?: CGXL(@"Custom schedule");
}
static NSString *ZoneTitle(NSString *name) { return [name stringByReplacingOccurrencesOfString:@"_" withString:@" "]; }
static BOOL WriteOn(CGXAPICore *core, NSString *op) { return CGXAccountFeatureAvailable(core, op) && CGXAccountFeatureAvailable(core, @"tasks.reconcile"); }

#pragma mark - Editor (create / edit / schedule)

@interface CGXTaskEditorController : CGXAccountFeatureForm { NSString *_mode, *_taskId; NSMutableDictionary *_state; void (^_changed)(void); BOOL _dirty; UIBarButtonItem *_save; }
- (id)initWithCore:(CGXAPICore *)core mode:(NSString *)mode task:(NSString *)taskId changed:(void (^)(void))changed;
@end
@implementation CGXTaskEditorController
- (id)initWithCore:(CGXAPICore *)core mode:(NSString *)mode task:(NSString *)taskId changed:(void (^)(void))changed {
    NSString *title = [mode isEqual:@"create"] ? CGXL(@"New task") : [mode isEqual:@"schedule"] ? CGXL(@"Schedule") : CGXL(@"Edit task");
    if ((self = [super initWithCore:core navigator:nil title:title])) {
        _mode = [mode copy]; _taskId = [taskId copy]; _changed = [changed copy];
        self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXL(@"Cancel") style:UIBarButtonItemStyleBordered target:self action:@selector(cancel)] autorelease];
        _save = [[UIBarButtonItem alloc] initWithTitle:CGXL(@"Save") style:UIBarButtonItemStyleDone target:self action:@selector(save)];
        _save.enabled = NO; self.navigationItem.rightBarButtonItem = _save;
    }
    return self;
}
- (BOOL)create { return [_mode isEqual:@"create"]; }
- (void)load {
    if ([self create]) { [_state release]; _state = [CGXTaskEditorState(nil, [NSDate date], [NSTimeZone localTimeZone]) retain]; [self render]; return; }
    [_state release]; _state = nil; _dirty = NO;
    [_read perform:@"tasks.get" parameters:@{@"taskId": _taskId}]; [self render]; // the fresh task and revision
}
- (NSDictionary *)fresh { return [_read.result[@"id"] isEqual:_taskId] ? _read.result : nil; }
- (void)chatModelDidChange:(id)m {
    if (m == _read && !_read.busy && !_state && [self fresh]) _state = [CGXTaskEditorState([self fresh], [NSDate date], [NSTimeZone localTimeZone]) retain];
    [super chatModelDidChange:m];
}
- (BOOL)canSave {
    if (!_state || self.busy) return NO;
    if ([self create]) return YES;
    if (![[self fresh][@"canManage"] isEqual:@YES]) return NO;
    return [_mode isEqual:@"schedule"] ? (CGXTaskScheduleEditable(_state) && [_state[@"scheduleEdited"] isEqual:@YES]) : _dirty;
}
- (CGXFormRow *)choice:(NSString *)title value:(NSString *)value key:(NSString *)key {
    CGXFormRow *r = [self value:title value:value info:key identifier:[@"chat.task_editor." stringByAppendingString:key]]; return r;
}
- (NSString *)frequencyTitle:(NSString *)f {
    NSUInteger i = [@[@"once", @"daily", @"weekdays", @"weekly", @"monthly"] indexOfObject:f ?: @""];
    return i == NSNotFound ? CGXL(@"Custom schedule") : @[CGXL(@"Once"), CGXL(@"Every day"), CGXL(@"On weekdays"), CGXL(@"Every week"), CGXL(@"Every month")][i];
}
- (NSTimeZone *)taskZone { return [NSTimeZone timeZoneWithName:_state[@"timezone"]] ?: [NSTimeZone localTimeZone]; }
- (NSString *)dayTitle {
    NSCalendar *cal = [[[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar] autorelease]; cal.timeZone = [self taskZone];
    NSDateComponents *c = [[[NSDateComponents alloc] init] autorelease]; c.year = [_state[@"year"] integerValue]; c.month = [_state[@"month"] integerValue]; c.day = [_state[@"day"] integerValue]; c.hour = 12;
    NSDate *d = [cal dateFromComponents:c]; if (!d) return @"—";
    NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease]; f.timeZone = [self taskZone]; f.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"EEEdMMMMy" options:0 locale:[NSLocale currentLocale]];
    return [f stringFromDate:d];
}
- (void)render {
    if (!_state) {
        NSMutableArray *rows = [NSMutableArray array];
        if (![self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.task_editor"]) [rows addObject:[self note:CGXL(@"Loading…")]];
        self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]]; _save.enabled = NO; return;
    }
    NSMutableArray *sections = [NSMutableArray array];
    if (![_mode isEqual:@"schedule"]) {
        CGXFormRow *t = [CGXFormRow rowWithKind:CGXFormRowText title:CGXL(@"Title")]; t.text = _state[@"title"]; t.placeholder = CGXL(@"Task title"); t.maxLength = 1000; t.userInfo = @"title"; t.identifier = @"chat.task_editor.title";
        CGXFormRow *p = [CGXFormRow rowWithKind:CGXFormRowLongText title:CGXL(@"Task request")]; p.text = _state[@"prompt"]; p.placeholder = CGXL(@"What should ChatGPT do?"); p.maxLength = 16000; p.userInfo = @"prompt"; p.identifier = @"chat.task_editor.prompt";
        [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Task") rows:@[t, p]]];
    }
    NSString *timing = CGXTaskTimingText(_state[@"timingMode"]);
    if (CGXTaskScheduleEditable(_state)) {
        NSString *f = _state[@"frequency"]; NSMutableArray *rows = [NSMutableArray arrayWithObject:[self choice:CGXL(@"Repeat") value:[self frequencyTitle:f] key:@"frequency"]];
        if ([f isEqual:@"once"]) [rows addObject:[self choice:CGXL(@"Date") value:[self dayTitle] key:@"date"]];
        if ([f isEqual:@"monthly"]) [rows addObject:[self choice:CGXL(@"Day of the month") value:[_state[@"monthDay"] description] key:@"monthDay"]];
        [rows addObject:[self choice:CGXL(@"Hour") value:[NSString stringWithFormat:@"%02d", [_state[@"hour"] intValue]] key:@"hour"]];
        [rows addObject:[self choice:CGXL(@"Minute") value:[NSString stringWithFormat:@"%02d", [_state[@"minute"] intValue]] key:@"minute"]];
        [rows addObject:[self choice:CGXL(@"Time zone") value:ZoneTitle(_state[@"timezone"]) key:@"timezone"]];
        if (![self create] && timing) [rows addObject:[self value:CGXL(@"Timing") value:timing info:nil identifier:@"chat.task_editor.timing"]];
        CGXFormSection *s = [CGXFormSection sectionWithTitle:CGXL(@"Schedule") rows:rows];
        if (![f isEqual:@"once"]) s.footer = CGXTaskScheduleText(_state);
        [sections addObject:s];
        if ([f isEqual:@"weekly"]) {
            NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease]; NSArray *names = df.standaloneWeekdaySymbols; NSMutableArray *days = [NSMutableArray array]; // Sunday first
            for (int n = 1; n <= 7 && names.count == 7; n++) {
                CGXFormRow *d = [CGXFormRow rowWithKind:CGXFormRowCheck title:names[(NSUInteger)(n % 7)]]; d.checked = [_state[@"weekdays"] containsObject:@(n)]; d.userInfo = @{@"weekday": @(n)}; d.identifier = @"chat.task_editor.weekday"; [days addObject:d];
            }
            [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Days of the week") rows:days]];
        }
    } else {
        NSMutableArray *rows = [NSMutableArray arrayWithObject:[self value:CGXL(@"Schedule") value:ScheduleText([self fresh] ?: @{}) info:nil identifier:@"chat.task_editor.schedule"]];
        if ([_state[@"timezone"] length]) [rows addObject:[self value:CGXL(@"Time zone") value:ZoneTitle(_state[@"timezone"]) info:nil identifier:@"chat.task_editor.timezone"]];
        if (timing) [rows addObject:[self value:CGXL(@"Timing") value:timing info:nil identifier:@"chat.task_editor.timing"]];
        CGXFormSection *s = [CGXFormSection sectionWithTitle:CGXL(@"Schedule") rows:rows];
        s.footer = [_state[@"timingMode"] isEqual:@"condition_watch"] ? CGXL(@"This task runs when its condition is met. Its schedule cannot be changed in ChatGPT X.") : CGXL(@"ChatGPT X cannot edit this schedule. It is kept exactly as it is.");
        [sections addObject:s];
    }
    if (![self create] && ![[self fresh][@"canManage"] isEqual:@YES]) { CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:@[]]; s.footer = CGXL(@"Changes to this task are not available."); [sections addObject:s]; }
    self.sections = sections; _save.enabled = [self canSave];
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row {
    (void)f; if (!_state || ![row.userInfo isKindOfClass:NSString.class]) return;
    _state[row.userInfo] = row.text ?: @""; _dirty = YES; _save.enabled = [self canSave];
}
- (void)scheduleChanged { _state[@"scheduleEdited"] = @YES; _dirty = YES; [self render]; }
- (void)choose:(NSString *)title options:(NSArray *)options selected:(NSUInteger)selected apply:(void (^)(NSUInteger i))apply {
    [self endEditing];
    void (^a)(NSUInteger) = [[apply copy] autorelease];
    CGXChatChoiceController *c = [[[CGXChatChoiceController alloc] initWithTitle:title options:options selected:selected footer:nil choose:^(NSUInteger i) { a(i); [self scheduleChanged]; }] autorelease];
    [self.navigationController pushViewController:c animated:YES];
}
- (void)chooseKey:(NSString *)key {
    NSMutableDictionary *s = _state;
    if ([key isEqual:@"frequency"]) {
        NSArray *keys = @[@"once", @"daily", @"weekdays", @"weekly", @"monthly"]; NSMutableArray *titles = [NSMutableArray array]; for (NSString *k in keys) [titles addObject:[self frequencyTitle:k]];
        [self choose:CGXL(@"Repeat") options:titles selected:[keys indexOfObject:s[@"frequency"]] apply:^(NSUInteger i) { s[@"frequency"] = keys[i]; }];
    } else if ([key isEqual:@"hour"]) {
        NSMutableArray *o = [NSMutableArray array]; for (int h = 0; h < 24; h++) [o addObject:[NSString stringWithFormat:@"%02d", h]];
        [self choose:CGXL(@"Hour") options:o selected:(NSUInteger)[s[@"hour"] integerValue] apply:^(NSUInteger i) { s[@"hour"] = @(i); }];
    } else if ([key isEqual:@"minute"]) {
        NSMutableArray *values = [NSMutableArray array], *o = [NSMutableArray array]; int cur = [s[@"minute"] intValue];
        for (int m = 0; m < 60; m += 5) { if (cur > m - 5 && cur < m && cur % 5) [values addObject:@(cur)]; [values addObject:@(m)]; }
        if (cur > 55) [values addObject:@(cur)];
        for (NSNumber *v in values) [o addObject:[NSString stringWithFormat:@"%02d", v.intValue]];
        [self choose:CGXL(@"Minute") options:o selected:[values indexOfObject:@(cur)] apply:^(NSUInteger i) { s[@"minute"] = values[i]; }];
    } else if ([key isEqual:@"monthDay"]) {
        NSMutableArray *values = [NSMutableArray array], *o = [NSMutableArray array]; NSInteger cur = [s[@"monthDay"] integerValue];
        for (NSInteger d = 1; d <= 28; d++) [values addObject:@(d)]; if (cur > 28 && cur <= 31) [values addObject:@(cur)];
        for (NSNumber *v in values) [o addObject:v.description];
        [self choose:CGXL(@"Day of the month") options:o selected:[values indexOfObject:@(cur)] apply:^(NSUInteger i) { s[@"monthDay"] = values[i]; }];
    } else if ([key isEqual:@"date"]) {
        NSCalendar *cal = [[[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar] autorelease]; cal.timeZone = [self taskZone];
        NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease]; df.timeZone = [self taskZone]; df.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"EEEdMMMM" options:0 locale:[NSLocale currentLocale]];
        NSMutableArray *days = [NSMutableArray array], *o = [NSMutableArray array]; NSUInteger selected = NSNotFound;
        NSDateComponents *noon = [cal components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:[NSDate date]]; noon.hour = 12; NSDate *base = [cal dateFromComponents:noon];
        for (NSInteger i = 0; i < 60; i++) {
            NSDateComponents *add = [[[NSDateComponents alloc] init] autorelease]; add.day = i; NSDate *d = [cal dateByAddingComponents:add toDate:base options:0];
            NSDateComponents *c = [cal components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:d];
            [days addObject:@[@(c.year), @(c.month), @(c.day)]];
            [o addObject:i == 0 ? CGXL(@"Today") : i == 1 ? CGXL(@"Tomorrow") : [df stringFromDate:d]];
            if (c.year == [s[@"year"] integerValue] && c.month == [s[@"month"] integerValue] && c.day == [s[@"day"] integerValue]) selected = (NSUInteger)i;
        }
        [self choose:CGXL(@"Date") options:o selected:selected apply:^(NSUInteger i) { s[@"year"] = days[i][0]; s[@"month"] = days[i][1]; s[@"day"] = days[i][2]; }];
    } else if ([key isEqual:@"timezone"]) {
        NSMutableArray *names = [NSMutableArray array], *o = [NSMutableArray array];
        for (NSString *n in [@[s[@"timezone"] ?: @"", [NSTimeZone localTimeZone].name ?: @""] arrayByAddingObjectsFromArray:[[NSTimeZone knownTimeZoneNames] sortedArrayUsingSelector:@selector(compare:)]])
            if (n.length && ![names containsObject:n] && [NSTimeZone timeZoneWithName:n]) { [names addObject:n]; [o addObject:ZoneTitle(n)]; }
        [self choose:CGXL(@"Time zone") options:o selected:[names indexOfObject:s[@"timezone"] ?: @""] apply:^(NSUInteger i) { s[@"timezone"] = names[i]; }];
    }
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if (_state && CGXTaskScheduleEditable(_state) && [row.userInfo isKindOfClass:NSDictionary.class] && row.userInfo[@"weekday"]) {
        [self endEditing]; NSMutableArray *w = [NSMutableArray arrayWithArray:[_state[@"weekdays"] isKindOfClass:NSArray.class] ? _state[@"weekdays"] : @[]]; id n = row.userInfo[@"weekday"];
        if ([w containsObject:n]) [w removeObject:n]; else [w addObject:n];
        [w sortUsingSelector:@selector(compare:)]; _state[@"weekdays"] = w; [self scheduleChanged]; return;
    }
    if (_state && CGXTaskScheduleEditable(_state) && [row.userInfo isKindOfClass:NSString.class] && ![row.userInfo isEqual:@"retry"]) { [self chooseKey:row.userInfo]; return; }
    [super form:f didSelectRow:row];
}
- (void)leave { UINavigationController *nc = self.navigationController; if (nc.topViewController == self) [nc popViewControllerAnimated:YES]; }
- (void)cancel {
    if (self.busy) return; [self endEditing];
    if (!_dirty) { [self leave]; return; }
    CGXConfirm(self.view.window ?: self.view, CGXL(@"Discard your changes?"), CGXL(@"Discard"), YES, ^{ [self leave]; });
}
- (void)save {
    [self endEditing]; if (![self canSave]) return;
    NSString *problem = nil, *op = nil, *intent = nil, *done = nil; NSDictionary *p = nil; NSDate *now = [NSDate date];
    if ([self create]) { p = CGXTaskCreateRequest(_state, now, &problem); op = @"tasks.create"; intent = [@"tasks.create:" stringByAppendingString:[[_state[@"title"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString]]; done = CGXL(@"The task was created."); }
    else if ([_mode isEqual:@"schedule"]) { p = CGXTaskSetScheduleRequest([self fresh], _state, now, &problem); op = @"tasks.setSchedule"; intent = [@"tasks.setSchedule:" stringByAppendingString:_taskId]; done = CGXL(@"The schedule was changed."); }
    else { p = CGXTaskUpdateRequest([self fresh], _state, now, &problem); op = @"tasks.update"; intent = [@"tasks.update:" stringByAppendingString:_taskId]; done = CGXL(@"The task was saved."); }
    if (!p) { CGXSay(self.view.window ?: self.view, problem ?: CGXL(@"This change cannot be sent now.")); return; }
    void (^changed)(void) = [[_changed copy] autorelease];
    CGXRunFormMutation(self, _core, op, p, intent, @"tasks.reconcile", done, ^(NSDictionary *r) { (void)r; _dirty = NO; if (changed) changed(); [self leave]; });
}
- (void)dealloc { [_mode release]; [_taskId release]; [_state release]; [_changed release]; [_save release]; [super dealloc]; }
@end

#pragma mark - Card

@interface CGXTaskDetailsController : CGXAccountFeatureForm { NSString *_taskId; void (^_changed)(void); }
- (id)initWithCore:(CGXAPICore *)core task:(NSDictionary *)task changed:(void (^)(void))changed;
@end
@implementation CGXTaskDetailsController
- (id)initWithCore:(CGXAPICore *)core task:(NSDictionary *)t changed:(void (^)(void))changed {
    if ((self = [super initWithCore:core navigator:nil title:CGXText(t[@"title"], CGXL(@"Task"))])) { _taskId = [t[@"id"] copy]; _changed = [changed copy]; }
    return self;
}
- (void)load { [_read perform:@"tasks.get" parameters:@{@"taskId": _taskId}]; [self render]; }
- (NSDictionary *)task { return [_read.result[@"id"] isEqual:_taskId] ? _read.result : nil; }
// A write is offered only for a task read now (its revision), that the account manages, when granted.
- (BOOL)can:(NSString *)op { NSDictionary *t = [self task]; return t && !_read.busy && CGXText(t[@"revision"], nil) && [t[@"canManage"] isEqual:@YES] && WriteOn(_core, op); }
- (void)render {
    NSDictionary *t = [self task]; NSMutableArray *sections = [NSMutableArray array];
    if (!t) { NSMutableArray *rows = [NSMutableArray array]; if (![self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.task"]) [rows addObject:[self note:CGXL(@"Loading…")]]; self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]]; return; }
    self.title = CGXText(t[@"title"], CGXL(@"Task"));
    BOOL on = [t[@"enabled"] isEqual:@YES];
    CGXFormRow *prompt = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXL(@"Task request")]; prompt.subtitle = CGXText(t[@"prompt"], @"—"); prompt.enabled = NO; prompt.identifier = @"chat.task.prompt";
    NSMutableArray *rows = [NSMutableArray arrayWithObject:prompt];
    [rows addObject:[self value:CGXL(@"Schedule") value:ScheduleText(t) info:nil identifier:@"chat.task.schedule"]];
    if (CGXText(t[@"timezone"], nil)) [rows addObject:[self value:CGXL(@"Time zone") value:ZoneTitle(t[@"timezone"]) info:nil identifier:@"chat.task.timezone"]];
    NSString *timing = CGXTaskTimingText(t[@"timingMode"]); if (timing && ![t[@"timingMode"] isEqual:@"exact_schedule"]) [rows addObject:[self value:CGXL(@"Timing") value:timing info:nil identifier:@"chat.task.timing"]];
    if (CGXText(t[@"modelId"], nil)) [rows addObject:[self value:CGXL(@"Model") value:t[@"modelId"] info:nil identifier:@"chat.task.model"]];
    if ([self can:@"tasks.setEnabled"]) { CGXFormRow *sw = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXL(@"Active")]; sw.on = on; sw.identifier = @"chat.task.enabled"; [rows addObject:sw]; }
    else [rows addObject:[self value:CGXL(@"Status") value:(on ? CGXL(@"Active") : CGXL(@"Paused")) info:nil identifier:@"chat.task.status"]];
    [sections addObject:[CGXFormSection sectionWithTitle:nil rows:rows]];
    NSArray *next = on ? NextRuns(t, 5) : @[]; NSMutableArray *runs = [NSMutableArray array];
    for (NSString *d in next) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:d]; r.enabled = NO; r.identifier = @"chat.task.next"; [runs addObject:r]; }
    if (!runs.count) [runs addObject:[self value:CGXL(@"Next run") value:CGXL(@"Not scheduled") info:nil identifier:@"chat.task.next"]];
    [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Next runs") rows:runs]];
    NSMutableArray *acts = [NSMutableArray array];
    if ([self can:@"tasks.update"]) [acts addObject:[self value:CGXL(@"Edit…") value:nil info:@"edit" identifier:@"chat.task.edit"]];
    if ([self can:@"tasks.setSchedule"]) {
        if (CGXTaskScheduleEditable(CGXTaskEditorState(t, [NSDate date], [NSTimeZone localTimeZone]))) [acts addObject:[self value:CGXL(@"Change schedule…") value:nil info:@"schedule" identifier:@"chat.task.change_schedule"]];
        else [acts addObject:[self note:([t[@"timingMode"] isEqual:@"condition_watch"] ? CGXL(@"This task runs when its condition is met. Its schedule cannot be changed in ChatGPT X.") : CGXL(@"ChatGPT X cannot edit this schedule. It is kept exactly as it is."))]];
    }
    if ([self can:@"tasks.runNow"] && [t[@"runNowAllowed"] isEqual:@YES]) [acts addObject:[self button:CGXL(@"Run now") info:@"run" identifier:@"chat.task.run"]];
    if ([self can:@"tasks.delete"] && [t[@"canDelete"] isEqual:@YES]) { CGXFormRow *d = [self button:CGXL(@"Delete task") info:@"delete" identifier:@"chat.task.delete"]; d.destructive = YES; [acts addObject:d]; }
    CGXFormSection *a = [CGXFormSection sectionWithTitle:nil rows:acts];
    if (![t[@"canManage"] isEqual:@YES]) a.footer = CGXL(@"Changes to this task are not available.");
    else a.footer = CGXL(@"Tasks run on the service; the result appears in the task's chat. iOS 6 gets no notification: you see it when you open the app.");
    [sections addObject:a];
    self.sections = sections;
}
- (void)write:(NSString *)op extra:(NSDictionary *)extra done:(NSString *)done pop:(BOOL)pop {
    NSDictionary *t = [self task]; if (!t || ![self can:op]) return;
    NSMutableDictionary *p = [NSMutableDictionary dictionaryWithDictionary:@{@"taskId": _taskId, @"expectedRevision": t[@"revision"]}]; [p addEntriesFromDictionary:extra]; // this card's fresh revision
    void (^changed)(void) = [[_changed copy] autorelease];
    CGXRunFormMutation(self, _core, op, p, [NSString stringWithFormat:@"%@:%@", op, _taskId], @"tasks.reconcile", done, ^(NSDictionary *r) {
        (void)r; if (changed) changed();
        UINavigationController *nc = self.navigationController;
        if (pop && nc.topViewController == self) [nc popViewControllerAnimated:YES]; else if (!pop) [self load];
    });
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row {
    (void)f; BOOL on = row.on; [self render]; // the switch shows the server state until the write is confirmed
    [self write:@"tasks.setEnabled" extra:@{@"enabled": @(on)} done:(on ? CGXL(@"The task is active.") : CGXL(@"The task is paused.")) pop:NO];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    NSString *name = CGXText([self task][@"title"], CGXL(@"Task")); UIView *v = self.view.window ?: self.view;
    if ([row.userInfo isEqual:@"edit"] || [row.userInfo isEqual:@"schedule"]) {
        void (^changed)(void) = [[_changed copy] autorelease];
        CGXTaskEditorController *e = [[[CGXTaskEditorController alloc] initWithCore:_core mode:row.userInfo task:_taskId changed:^{ if (changed) changed(); [self load]; }] autorelease];
        [self.navigationController pushViewController:e animated:YES]; return;
    }
    if ([row.userInfo isEqual:@"run"]) {
        CGXConfirm(v, [NSString stringWithFormat:CGXL(@"Run «%@» now? The result appears in the task's chat."), name], CGXL(@"Run now"), NO, ^{
            [self write:@"tasks.runNow" extra:@{} done:CGXL(@"The task was started. The result appears in its chat.") pop:NO]; });
        return;
    }
    if ([row.userInfo isEqual:@"delete"]) {
        CGXConfirm(v, [NSString stringWithFormat:CGXL(@"Delete the task «%@»? It will no longer run."), name], CGXL(@"Delete"), YES, ^{
            [self write:@"tasks.delete" extra:@{@"confirmed": @YES} done:CGXL(@"The task was deleted.") pop:YES]; });
        return;
    }
    [super form:f didSelectRow:row];
}
- (void)dealloc { [_taskId release]; [_changed release]; [super dealloc]; }
@end

#pragma mark - List

@interface CGXTaskListController : CGXAccountFeatureForm { CGXOperationPager *_pager; NSString *_filter; }
@end
@implementation CGXTaskListController
- (CGXOperationPager *)list {
    if (!_pager) _pager = [[self pager:@"tasks.list" parameters:CGXTaskListParameters(_filter) tokenKey:@"cursor" nextKey:@"nextCursor" idKey:@"id"] retain];
    return _pager;
}
- (void)load { [[self list] reload]; [self render]; }
- (NSArray *)filters { return @[@"all", @"scheduled", @"paused", @"finished"]; }
- (NSString *)filterTitle:(NSString *)k {
    NSUInteger i = [[self filters] indexOfObject:k ?: @"all"]; if (i == NSNotFound) i = 0;
    return @[CGXL(@"All tasks"), CGXL(@"Scheduled"), CGXL(@"Paused"), CGXL(@"Finished")][i];
}
- (CGXFormRow *)rowFor:(NSDictionary *)t {
    CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(t[@"title"], CGXL(@"Untitled"))];
    BOOL on = [t[@"enabled"] isEqual:@YES]; NSString *next = on ? [NextRuns(t, 1) lastObject] : nil;
    r.subtitle = next ? [NSString stringWithFormat:CGXL(@"Next run: %@"), next] : ScheduleText(t);
    r.showsLamp = YES; r.lamp = on ? CGXLampOK : CGXLampOff; r.disclosure = YES; r.userInfo = t; r.identifier = @"chat.tasks.row"; return r;
}
- (void)render {
    CGXOperationPager *p = [self list]; NSMutableArray *sections = [NSMutableArray array];
    NSMutableArray *top = [NSMutableArray arrayWithObject:[self value:CGXL(@"Show") value:[self filterTitle:_filter] info:@"filter" identifier:@"chat.tasks.filter"]];
    if (WriteOn(_core, @"tasks.create")) [top addObject:[self button:CGXL(@"New task…") info:@"create" identifier:@"chat.tasks.create"]];
    [sections addObject:[CGXFormSection sectionWithTitle:nil rows:top]];
    NSMutableArray *active = [NSMutableArray array], *other = [NSMutableArray array];
    for (NSDictionary *t in p.items) [(!_filter && [t[@"enabled"] isEqual:@YES] ? active : other) addObject:[self rowFor:t]];
    if (active.count) [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Active tasks") rows:active]];
    if (other.count) [sections addObject:[CGXFormSection sectionWithTitle:(_filter ? [self filterTitle:_filter] : CGXL(@"Paused or finished")) rows:other]];
    NSMutableArray *state = [NSMutableArray array];
    NSString *empty = _filter ? CGXL(@"No tasks here.") : WriteOn(_core, @"tasks.create") ? CGXL(@"No tasks yet.") : CGXL(@"No tasks. Tasks are created in a chat with ChatGPT.");
    [self addStateOfPager:p to:state empty:empty identifier:@"chat.tasks"];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:state];
    s.footer = CGXL(@"Tasks run on the service; the result appears in the task's chat. iOS 6 gets no notification: you see it when you open the app.");
    [sections addObject:s];
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if ([row.userInfo isEqual:@"filter"]) {
        NSArray *keys = [self filters]; NSMutableArray *titles = [NSMutableArray array]; for (NSString *k in keys) [titles addObject:[self filterTitle:k]];
        CGXChatChoiceController *c = [[[CGXChatChoiceController alloc] initWithTitle:CGXL(@"Show") options:titles selected:[keys indexOfObject:_filter ?: @"all"] footer:nil choose:^(NSUInteger i) {
            NSString *k = i == 0 ? nil : keys[i]; if ((k == nil && _filter == nil) || [k isEqual:_filter]) return;
            [_filter release]; _filter = [k copy]; [self list].parameters = CGXTaskListParameters(_filter); [self load]; // a new first page (the old cursor belongs to the old filter)
        }] autorelease];
        [self.navigationController pushViewController:c animated:YES]; return;
    }
    if ([row.userInfo isEqual:@"create"]) {
        CGXTaskEditorController *e = [[[CGXTaskEditorController alloc] initWithCore:_core mode:@"create" task:nil changed:^{ [self load]; }] autorelease];
        [self.navigationController pushViewController:e animated:YES]; return;
    }
    if ([row.userInfo isKindOfClass:NSDictionary.class] && [row.userInfo[@"id"] isKindOfClass:NSString.class]) {
        [self.navigationController pushViewController:[[[CGXTaskDetailsController alloc] initWithCore:_core task:row.userInfo changed:^{ [self load]; }] autorelease] animated:YES]; return;
    }
    [super form:f didSelectRow:row];
}
- (void)dealloc { [_pager release]; [_filter release]; [super dealloc]; }
@end

UIViewController *CGXCreateTasksScreen(CGXAPICore *core, id<CGXChatNavigator> nav) { return [[[CGXTaskListController alloc] initWithCore:core navigator:nav title:CGXL(@"Tasks")] autorelease]; }
