// Project creation, editing and deletion from the project collection.
#import "../common/CGXMutationFeedback.h"
#import "CGXProjectManagement.h"
#import "../common/CGXAccountFeatureForm.h"
#import "../common/CGXFormMutation.h"
#import "../tasks/CGXTaskSchedule.h"


static BOOL WriteOn(CGXAPICore *core, NSString *op) { return CGXAccountFeatureAvailable(core, op) && CGXAccountFeatureAvailable(core, @"catalog.reconcile"); }
BOOL CGXProjectCreateAvailable(CGXAPICore *core) { return WriteOn(core, @"projects.create"); }

#pragma mark - Editor (create / edit / instructions)

@interface CGXProjectEditorController : CGXAccountFeatureForm {
    NSString *_mode, *_projectId, *_name, *_emoji, *_instructions; BOOL _projectOnly, _dirty; void (^_saved)(NSString *projectId); UIBarButtonItem *_save;
}
- (id)initWithCore:(CGXAPICore *)core mode:(NSString *)mode project:(NSString *)projectId saved:(void (^)(NSString *projectId))saved;
@end
@implementation CGXProjectEditorController
- (id)initWithCore:(CGXAPICore *)core mode:(NSString *)mode project:(NSString *)projectId saved:(void (^)(NSString *))saved {
    NSString *title = [mode isEqual:@"create"] ? CGXL(@"New project") : [mode isEqual:@"instructions"] ? CGXL(@"Instructions") : CGXL(@"Edit project");
    if ((self = [super initWithCore:core navigator:nil title:title])) {
        _mode = [mode copy]; _projectId = [projectId copy]; _saved = [saved copy];
        self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXL(@"Cancel") style:UIBarButtonItemStyleBordered target:self action:@selector(cancel)] autorelease];
        _save = [[UIBarButtonItem alloc] initWithTitle:CGXL(@"Save") style:UIBarButtonItemStyleDone target:self action:@selector(save)];
        _save.enabled = NO; self.navigationItem.rightBarButtonItem = _save;
    }
    return self;
}
- (BOOL)create { return [_mode isEqual:@"create"]; }
- (BOOL)instructionsMode { return [_mode isEqual:@"instructions"]; }
- (void)load {
    if ([self create]) { [self render]; return; }
    [_name release]; _name = nil; [_emoji release]; _emoji = nil; [_instructions release]; _instructions = nil; _dirty = NO;
    [_read perform:@"projects.detail" parameters:@{@"projectId": _projectId}]; [self render]; // fresh metadata and instructions
}
- (NSDictionary *)fresh { return [_read.result[@"projectId"] isEqual:_projectId] ? _read.result : nil; }
- (BOOL)writable { NSDictionary *p = [self fresh]; return p && [p[@"canWrite"] isEqual:@YES] && WriteOn(_core, [self instructionsMode] ? @"projects.instructions.update" : @"projects.update"); }
- (BOOL)canSave {
    if (self.busy) return NO;
    if ([self create]) return [[_name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] length] > 0;
    return [self writable] && _dirty;
}
- (CGXFormRow *)field:(CGXFormRowKind)kind title:(NSString *)title text:(NSString *)text placeholder:(NSString *)placeholder max:(NSUInteger)max key:(NSString *)key {
    CGXFormRow *r = [CGXFormRow rowWithKind:kind title:title]; r.text = text; r.placeholder = placeholder; r.maxLength = max; r.userInfo = key; r.identifier = [@"chat.project_editor." stringByAppendingString:key]; return r;
}
- (void)render {
    NSMutableArray *sections = [NSMutableArray array]; NSDictionary *p = [self fresh];
    if ([self create]) {
        [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Project") rows:@[
            [self field:CGXFormRowText title:CGXL(@"Title") text:_name placeholder:CGXL(@"Project title") max:240 key:@"name"],
            [self field:CGXFormRowText title:CGXL(@"Icon") text:_emoji placeholder:CGXL(@"Emoji (optional)") max:64 key:@"emoji"]]]];
        CGXFormRow *sw = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXL(@"Keep memory inside this project")]; sw.on = _projectOnly; sw.identifier = @"chat.project_editor.project_only";
        CGXFormSection *m = [CGXFormSection sectionWithTitle:CGXL(@"Memory") rows:@[sw]];
        m.footer = CGXL(@"When on, chats in this project use only memories from this project.");
        [sections addObject:m];
    } else if (!p) {
        NSMutableArray *rows = [NSMutableArray array];
        if (![self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.project_editor"]) [rows addObject:[self note:CGXL(@"Loading…")]];
        [sections addObject:[CGXFormSection sectionWithTitle:nil rows:rows]];
    } else if ([self instructionsMode]) {
        NSString *current = _instructions ?: ([p[@"instructions"] isKindOfClass:NSString.class] ? p[@"instructions"] : nil);
        CGXFormRow *r;
        if ([self writable]) r = [self field:CGXFormRowLongText title:CGXL(@"Instructions") text:current placeholder:CGXL(@"How should ChatGPT answer in this project?") max:16000 key:@"instructions"];
        else r = [self note:(current.length ? current : CGXL(@"No instructions."))];
        CGXFormSection *s = [CGXFormSection sectionWithTitle:CGXText(p[@"name"], nil) rows:@[r]];
        s.footer = [self writable] ? CGXL(@"ChatGPT follows these instructions in every chat of this project. Up to 16,000 characters.") : CGXL(@"These instructions cannot be changed from ChatGPT X.");
        [sections addObject:s];
    } else if ([self writable]) {
        [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Project") rows:@[
            [self field:CGXFormRowText title:CGXL(@"Title") text:(_name ?: p[@"name"]) placeholder:CGXL(@"Project title") max:240 key:@"name"],
            [self field:CGXFormRowText title:CGXL(@"Icon") text:(_emoji ?: CGXText(p[@"emoji"], nil)) placeholder:CGXL(@"Emoji (optional)") max:64 key:@"emoji"]]]];
    } else {
        CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:@[[self value:CGXL(@"Title") value:CGXText(p[@"name"], @"—") info:nil identifier:@"chat.project_editor.name"]]];
        s.footer = CGXL(@"This project cannot be changed from ChatGPT X."); [sections addObject:s];
    }
    self.sections = sections; _save.enabled = [self canSave];
    if (!self.busy) self.navigationItem.rightBarButtonItem = ([self create] || !p || [self writable]) ? _save : nil; // read-only: no Save at all
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row {
    (void)f; NSString *t = [[row.text ?: @"" copy] autorelease];
    if ([row.userInfo isEqual:@"name"]) { [_name release]; _name = [t retain]; }
    else if ([row.userInfo isEqual:@"emoji"]) { [_emoji release]; _emoji = [t retain]; }
    else if ([row.userInfo isEqual:@"instructions"]) { [_instructions release]; _instructions = [t retain]; }
    else return;
    _dirty = YES; _save.enabled = [self canSave];
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row { (void)f; if ([row.identifier isEqual:@"chat.project_editor.project_only"]) { _projectOnly = row.on; _dirty = YES; } }
- (void)leave { UINavigationController *nc = self.navigationController; if (nc.topViewController == self) [nc popViewControllerAnimated:YES]; }
- (void)cancel {
    if (self.busy) return; [self endEditing];
    if (!_dirty) { [self leave]; return; }
    CGXConfirm(self.view.window ?: self.view, CGXL(@"Discard your changes?"), CGXL(@"Discard"), YES, ^{ [self leave]; });
}
- (void)save {
    [self endEditing]; if (![self canSave]) return;
    NSString *problem = nil, *op, *intent, *done; NSDictionary *p;
    if ([self create]) {
        p = CGXProjectCreateRequest(_name, _emoji, _projectOnly, &problem); op = @"projects.create"; intent = CGXProjectIntent(op, _name); done = CGXL(@"The project was created.");
    } else if ([self instructionsMode]) {
        p = CGXProjectInstructionsRequest([self fresh], _instructions, &problem); op = @"projects.instructions.update"; intent = CGXProjectIntent(op, _projectId); done = CGXL(@"The instructions were saved.");
    } else {
        p = CGXProjectUpdateRequest([self fresh], _name, _emoji, &problem); op = @"projects.update"; intent = CGXProjectIntent(op, _projectId); done = CGXL(@"The project was saved.");
    }
    if (!p) { CGXSay(self.view.window ?: self.view, problem ?: CGXL(@"This change cannot be sent now.")); return; }
    BOOL create = [self create]; void (^saved)(NSString *) = [[_saved copy] autorelease];
    CGXRunFormMutation(self, _core, op, p, intent, @"catalog.reconcile", done, ^(NSDictionary *r) {
        _dirty = NO;
        NSString *pid = create ? CGXText(r[@"targetId"], nil) : _projectId;
        UINavigationController *nc = self.navigationController;
        if (nc.topViewController == self) [nc popViewControllerAnimated:!(create && pid)]; // the new project opens right after
        if (saved) saved(pid);
    });
}
- (void)dealloc { [_mode release]; [_projectId release]; [_name release]; [_emoji release]; [_instructions release]; [_saved release]; [_save release]; [super dealloc]; }
@end

UIViewController *CGXCreateProjectEditor(CGXAPICore *core, NSDictionary *project, void (^saved)(NSString *projectId)) {
    if (!project) return CGXProjectCreateAvailable(core) ? [[[CGXProjectEditorController alloc] initWithCore:core mode:@"create" project:nil saved:saved] autorelease] : nil;
    NSString *pid = CGXText(project[@"projectId"], nil);
    if (!pid || !WriteOn(core, @"projects.update") || !CGXAccountFeatureAvailable(core, @"projects.detail")) return nil;
    return [[[CGXProjectEditorController alloc] initWithCore:core mode:@"edit" project:pid saved:saved] autorelease];
}

#pragma mark - Project actions

NSArray *CGXProjectManagementActions(CGXAPICore *core, NSDictionary *project) {
    NSMutableArray *a = [NSMutableArray array];
    if (![project isKindOfClass:NSDictionary.class] || !CGXText(project[@"projectId"], nil) || ![project[@"canWrite"] isEqual:@YES] || [project[@"shared"] isEqual:@YES]) return a;
    if (WriteOn(core, @"projects.update") && CGXAccountFeatureAvailable(core, @"projects.detail")) [a addObject:@{@"key": @"edit", @"title": CGXL(@"Edit project…")}];
    if (CGXAccountFeatureAvailable(core, @"projects.detail")) [a addObject:@{@"key": @"instructions", @"title": CGXL(@"Instructions…")}];
    if (WriteOn(core, @"projects.delete")) [a addObject:@{@"key": @"delete", @"title": CGXL(@"Delete project"), @"destructive": @YES}];
    return a;
}

void CGXRunProjectManagementAction(UIViewController *host, CGXAPICore *core, NSString *key, NSDictionary *project, id<CGXChatNavigator> nav, void (^changed)(NSString *change)) {
    (void)nav;
    NSString *pid = CGXText(project[@"projectId"], nil); BOOL offered = NO;
    for (NSDictionary *x in CGXProjectManagementActions(core, project)) if ([x[@"key"] isEqual:key]) offered = YES;
    if (!pid || !offered || !host) return;
    void (^c)(NSString *) = [[changed copy] autorelease];
    if ([key isEqual:@"edit"] || [key isEqual:@"instructions"]) {
        CGXProjectEditorController *e = [[[CGXProjectEditorController alloc] initWithCore:core mode:key project:pid saved:^(NSString *unused) { (void)unused; if (c) c([key isEqual:@"edit"] ? @"updated" : @"instructions"); }] autorelease];
        [host.navigationController pushViewController:e animated:YES]; return;
    }
    if ([key isEqual:@"delete"]) {
        NSString *name = CGXText(project[@"name"], CGXL(@"Untitled"));
        NSString *title = [NSString stringWithFormat:CGXL(@"Delete the project «%@»? It is deleted from your ChatGPT account and cannot be restored in ChatGPT X."), name];
        UIView *v = host.view.window ?: host.view; NSDictionary *params = @{@"projectId": pid}; NSString *intent = CGXProjectIntent(@"projects.delete", pid);
        void (^finished)(NSDictionary *) = ^(NSDictionary *r) { (void)r; if (c) c(@"deleted"); };
        CGXConfirm(v, title, CGXL(@"Delete project"), YES, ^{
            if ([host isKindOfClass:CGXFormViewController.class]) CGXRunFormMutation((CGXFormViewController *)host, core, @"projects.delete", params, intent, @"catalog.reconcile", CGXL(@"The project was deleted."), finished);
            else CGXRunMutationWithFeedback(v, core, @"projects.delete", params, intent, @"catalog.reconcile", CGXL(@"The project was deleted."), finished);
        });
    }
}
