#import "CGXChatCodexPairUI.h"
#import "../../ui/CGXFormViewController.h"
#import "../../ui/CGXHUD.h"
#import "../../ui/CGXTheme.h"
#import "../../localization/CGXLocalization.h"
#import "../../api/codex/pair/CGXCodexPairAgent.h"
#import "../../api/codex/pair/CGXCodexPairCrypto.h"
@interface CGXCodexPairForm:CGXFormViewController<CGXFormDelegate>{
    CGXChatCodexModel *_model;NSString *_code;BOOL _scanOnAppear,_chain,_scanned,_manual;
}
- (id)initBackend:(id<CGXChatCodexBackend>)backend code:(NSString *)code scan:(BOOL)scan;
- (void)render;
- (void)readStatus;
- (void)claim;
@end
@implementation CGXCodexPairForm
- (id)initBackend:(id<CGXChatCodexBackend>)backend code:(NSString *)code scan:(BOOL)scan{
    if((self=[super init])){_model=[[CGXChatCodexModel alloc]initWithBackend:backend];_code=[code copy];_scanned=code!=nil;_scanOnAppear=scan;self.delegate=self;self.title=CGXL(@"Pair a computer");[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:)name:CGXChatCodexModelChanged object:_model];}return self;
}
- (void)viewDidLoad{[super viewDidLoad];self.tableView.accessibilityIdentifier=@"chat.codex.pair.form";}
- (void)viewWillAppear:(BOOL)a{[super viewWillAppear:a];if(_model.stale&&[_model sameAccount])[_model rebind];[self readStatus];}
- (void)viewDidAppear:(BOOL)a{[super viewDidAppear:a];if(_scanOnAppear){_scanOnAppear=NO;[self scan];}}
- (void)viewWillDisappear:(BOOL)a{[super viewWillDisappear:a];if(self.isMovingFromParentViewController)[_model cancel];}
- (void)changed:(NSNotification *)n{(void)n;if(_model.stale&&![_model sameAccount]){[_code release];_code=nil;}_chain=_model.stale?NO:_chain;[self render];}
- (void)readStatus{[_model call:@"codex.pair.status"parameters:@{}slot:@"status"mutation:NO completion:nil];[self render];}
- (CGXFormRow *)note:(NSString *)text{return [CGXFormRow rowWithKind:CGXFormRowNote title:text];}
- (CGXFormRow *)button:(NSString *)title action:(NSString *)action{
    CGXFormRow *r=[CGXFormRow rowWithKind:CGXFormRowButton title:title];r.userInfo=action;r.identifier=[@"chat.codex.pair."stringByAppendingString:action];return r;
}
- (void)render{
    if(!self.isViewLoaded)return;self.busy=_model.busy||_chain;NSDictionary *status=_model.data[@"status"];
    NSMutableArray *rows=[NSMutableArray array];if(_model.error)[rows addObject:[self note:CGXChatCodexError(_model.error)]];
    if([status[@"lastOAuthError"]count]&&!_model.error.userInfo[@"oauthFailure"])[rows addObject:[self note:CGXChatCodexPairAuthorizationFailureText(status[@"lastOAuthError"])]];
    if(_model.stale){self.sections=@[[CGXFormSection sectionWithTitle:nil rows:rows]];return;}
    // The device key lives in OpenSSH's ssh-agent (Cydia), never in the app.
    BOOL agent=CGXCodexPairAgentInstalled();
    BOOL keyLost=[status[@"deviceKeyLost"]boolValue];
    if(!agent){[rows addObject:[self note:CGXL(@"Pairing needs OpenSSH from Cydia. Its ssh-agent keeps this iPhone's device key so that the app cannot read it. You can also connect over SSH.")]];[rows addObject:[self button:CGXL(@"Install OpenSSH in Cydia")action:@"cydia"]];}
    else if(keyLost)[rows addObject:[self note:CGXL(@"The device key was lost, probably after a restart. Forget local setup and pair again.")]];
    else [rows addObject:[self note:CGXL(@"This iPhone's device key is kept by OpenSSH's ssh-agent, not by the app. It is lost when the iPhone restarts; then pair again.")]];
    if(!keyLost){
        [rows addObject:[self note:CGXL(@"On your computer, open ChatGPT Settings → Connections → Control this Mac or PC → Add. Scan the QR code or enter its connection code.")]];
        CGXFormRow *field=[CGXFormRow rowWithKind:CGXFormRowText title:CGXL(@"Connection code")];field.text=_code?:@"";field.placeholder=CGXL(@"Connection code");field.maxLength=2048;field.identifier=@"chat.codex.pair.code";field.userInfo=@"code";[rows addObject:field];
        [rows addObject:[self button:CGXKitL(@"Scan QR code")action:@"scan"]];
        if([status[@"claimUncertain"]boolValue]||_model.uncertain)[rows addObject:[self note:CGXL(@"The previous pairing result is unconfirmed. Read connected computers before trying another code. The same code will not be sent again.")]];
        [rows addObject:[self button:CGXL(@"Connect")action:@"connect"]];
    }
    NSMutableArray *recovery=[NSMutableArray array];if([status[@"hasClient"]boolValue]||[status[@"enrolled"]boolValue]){
        [recovery addObject:[self button:CGXL(@"Read connected computers")action:@"read"]];
        if(!keyLost)[recovery addObject:[self button:CGXL(@"Refresh connection authorization")action:@"refresh"]];
    }
    for(NSDictionary *host in _model.data[@"hosts"][@"data"]){CGXFormRow *r=[CGXFormRow rowWithKind:CGXFormRowNote title:host[@"name"]];[recovery addObject:r];}
    id cursor=_model.data[@"hosts"][@"nextCursor"];if(cursor&&cursor!=NSNull.null)[recovery addObject:[self button:CGXL(@"Show more")action:@"more"]];
    if(![status[@"state"]isEqual:@"not_enrolled"])[recovery addObject:[self button:CGXL(@"Forget local setup…")action:@"forget"]];
    self.sections=@[[CGXFormSection sectionWithTitle:CGXL(@"Connection")rows:rows],[CGXFormSection sectionWithTitle:CGXL(@"Recovery")rows:recovery]];
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row{(void)f;if([row.userInfo isEqual:@"code"]){[_code release];_code=[row.text copy];_scanned=NO;}}
- (void)scan{
    if(_model.busy||_model.stale||_chain)return;[self endEditing];
    UIViewController *scanner=CGXChatCodexPairScanner(^(NSString *code){if(_model.stale||!code)return;[_code release];_code=[code copy];_scanned=YES;[self render];});[self presentViewController:scanner animated:YES completion:nil];
}
- (void)connect{
    [self endEditing];if(_chain||_model.busy||_model.stale)return;
    if(!CGXCodexPairAgentInstalled()){CGXChatCodexAlert(CGXL(@"OpenSSH is needed"),CGXL(@"Pairing needs OpenSSH from Cydia. Its ssh-agent keeps this iPhone's device key so that the app cannot read it. You can also connect over SSH."),CGXL(@"Install OpenSSH in Cydia"),NO,^(NSString *t){(void)t;[self openCydia];});return;}
    // A code typed by hand is the computer's manual code (like ABCD-EFGH); a
    // scanned QR code or link carries the other, QR-only pairing code.
    _manual=!_scanned&&CGXCodexPairCode(_code)!=nil;
    NSString *code=CGXChatCodexPairQRPayload(_code);if(!code){[CGXHUD showText:CGXL(@"Check the connection code.")kind:CGXHUDTextOnly inView:self.view seconds:2];return;}
    [_code release];_code=[code copy];NSDictionary *status=_model.data[@"status"];
    if([status[@"tokenCurrent"]boolValue]){[self claim];return;}
    if([status[@"hasClient"]boolValue]){[CGXHUD showText:CGXL(@"Refresh connection authorization, then connect again.")kind:CGXHUDTextOnly inView:self.view seconds:3];return;}
    _chain=YES;[self render];
    [_model call:@"codex.pair.authorize"parameters:@{}slot:nil mutation:NO completion:^(NSDictionary *r,NSError *e){
        if(e){_chain=NO;[self render];return;}
        UIViewController *auth=CGXChatCodexPairAuthorization(_model.backend,[NSURL URLWithString:r[@"url"]],^(BOOL authorized){
            if(!authorized||_model.stale){_chain=NO;[self render];return;}
            [_model call:@"codex.pair.enroll"parameters:@{}slot:@"setup"mutation:YES completion:^(NSDictionary *setup,NSError *failed){(void)setup;
                if(failed){_chain=NO;[self readStatus];return;}[self claim];
            }];
        });
        if(auth)[self presentViewController:auth animated:YES completion:nil];else{_chain=NO;[self render];}
    }];
}
- (void)openCydia{[UIApplication.sharedApplication openURL:[NSURL URLWithString:CGXCodexPairAgentCydiaURL]];}
- (void)claim{
    if(_model.stale)return;_chain=YES;[self render];
    [_model call:@"codex.pair.claim"parameters:@{@"code":_code?:@"",@"manual":@(_manual)}slot:@"paired"mutation:YES completion:^(NSDictionary *r,NSError *e){
        _chain=NO;if(e){[self readStatus];return;}
        if(![r[@"confirmed"]boolValue]){[self readStatus];return;}
        [_code release];_code=nil;[CGXHUD showText:CGXL(@"Computer paired")kind:CGXHUDDone inView:self.view.window seconds:2];[self.navigationController popViewControllerAnimated:YES];
    }];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row{
    (void)f;if(_model.busy||_chain||_model.stale)return;NSString *action=row.userInfo;
    if([action isEqual:@"scan"])[self scan];else if([action isEqual:@"connect"])[self connect];else if([action isEqual:@"cydia"])[self openCydia];
    else if([action isEqual:@"refresh"]){[_model call:@"codex.pair.refresh"parameters:@{}slot:@"setup"mutation:YES completion:^(NSDictionary *r,NSError *e){(void)r;(void)e;[self readStatus];}];}
    else if([action isEqual:@"read"]||[action isEqual:@"more"]){NSMutableDictionary *p=[NSMutableDictionary dictionary];id cursor=_model.data[@"hosts"][@"nextCursor"];if([action isEqual:@"more"]&&cursor&&cursor!=NSNull.null)p[@"cursor"]=cursor;[_model call:@"codex.pair.environments"parameters:p slot:@"hosts"mutation:NO completion:^(NSDictionary *r,NSError *e){(void)r;(void)e;[self readStatus];}];}
    else if([action isEqual:@"forget"]){CGXChatCodexAlert(CGXL(@"Forget local setup?"),CGXL(@"This removes the saved setup from this iPhone. Existing server pairings are not revoked."),CGXL(@"Forget"),NO,^(NSString *text){(void)text;[_model call:@"codex.pair.forget-local"parameters:@{@"confirmed":@YES}slot:nil mutation:NO completion:^(NSDictionary *r,NSError *e){(void)r;(void)e;[_model rebind];[self readStatus];}];});}
}
- (void)dealloc{[NSNotificationCenter.defaultCenter removeObserver:self];self.delegate=nil;[_model cancel];[_model release];[_code release];[super dealloc];}
@end
UIViewController *CGXChatCodexPairScreen(id<CGXChatCodexBackend>backend,NSString *code,BOOL scan){return [[[CGXCodexPairForm alloc]initBackend:backend code:code scan:scan]autorelease];}
