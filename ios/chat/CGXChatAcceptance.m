// Optional development acceptance actor, excluded from ordinary app builds.
// Own process/public UIKit only. No credential fields or browser DOM observation.
// This file exists only in acceptance builds; it needs the acceptance-only declarations.
#ifndef CGX_CHAT_ACCEPTANCE
#define CGX_CHAT_ACCEPTANCE 1
#endif
#import "CGXChatCoordinator.h"
#include <unistd.h>
#import <CommonCrypto/CommonDigest.h>
#include <sys/stat.h>
UIViewController*CGXCodexFixtureCreate(void);
NSDictionary*CGXCodexFixtureState(NSString*page);
BOOL CGXCodexFixtureClose(void);
UIViewController*CGXOperationControlsFixtureCreate(void);
NSDictionary*CGXOperationControlsFixtureState(NSString*mode);
BOOL CGXOperationControlsFixtureClose(void);
UIViewController*CGXChatModelsFixtureCreate(void);
CGXChatRootController*CGXChatModelsFixtureRoot(void);
NSDictionary*CGXChatModelsFixtureState(void);
NSDictionary*CGXChatModelsFixtureMode(NSString*mode);
BOOL CGXChatModelsFixtureClose(void);
@class CGXConversationServicesComposition;
UIViewController*CGXConversationMediaFixtureCreate(CGXConversationServicesComposition*production);
CGXChatRootController*CGXConversationMediaFixtureRoot(void);
NSDictionary*CGXConversationMediaFixtureState(void);
NSDictionary*CGXConversationMediaFixtureMode(NSString*mode);
NSDictionary*CGXConversationMediaFixtureLifecycle(NSString*event);
NSDictionary*CGXConversationMediaFixtureSheet(NSString*title);
NSDictionary*CGXConversationMediaFixtureScroll(NSString*part);
NSString*CGXConversationMediaFixtureIdentify(UIView*view);
BOOL CGXConversationMediaFixtureClose(void);
UIViewController *CGXVoiceDeviceFixtureOpen(void);
NSDictionary *CGXVoiceDeviceFixtureAction(NSString *action, NSString *value);
BOOL CGXVoiceDeviceFixtureClose(void);
// Open conversation fixture, if any, for isolated input and selection.
static CGXChatRootController*FixtureRoot(void){return CGXChatModelsFixtureRoot()?:CGXConversationMediaFixtureRoot();}
@interface CGXChatAcceptance:NSObject{UIWindow*_window;CGXChatCoordinator*_coordinator;NSString*_directory,*_key,*_snapshot;NSTimer*_timer;NSDictionary*_targets;NSDate*_observed;NSMutableSet*_seen;BOOL _keptAwake,_idleBefore;}
- (id)initWithWindow:(UIWindow*)window coordinator:(CGXChatCoordinator*)coordinator;
@end
NSDictionary*CGXConversationServiceProbePerform(CGXChatCoordinator*,NSDictionary*);
NSDictionary*CGXStockPreparationFixture(CGXChatCoordinator*,NSDictionary*);
// Exercise the real login layout with no session, web request or credential fields.
@interface CGXChatCoordinator (LoginLayout)
- (UINavigationController*)loginNavigationController:(CGXWebLoginController*)login host:(NSString*)host;
@end
@interface CGXLoginLayoutFixture : CGXWebLoginController { BOOL _appeared; }
- (BOOL)fits;
@end
@implementation CGXLoginLayoutFixture
- (void)startLogin { _appeared=YES; }
- (BOOL)fits {
    CGRect b=self.view.bounds;
    return _appeared && CGRectEqualToRect(_web.frame,b) && CGRectEqualToRect(_cover.frame,b)
        && fabs(_spinner.center.x-CGRectGetMidX(b))<=1 && fabs(_message.center.x-CGRectGetMidX(b))<=1
        && CGRectContainsRect(b,_message.frame) && CGRectContainsRect(b,_retry.frame)
        && fabs(b.size.width-self.navigationController.view.bounds.size.width)<=1;
}
@end

@implementation CGXChatAcceptance
- (id)initWithWindow:(UIWindow*)window coordinator:(CGXChatCoordinator*)coordinator{if((self=[super init])){_directory=[NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES)[0]copy];NSData*d=[NSData dataWithContentsOfFile:[_directory stringByAppendingPathComponent:@"ChatUIAcceptanceKey"]];if(d.length!=64){[self release];return nil;}_key=[[NSString alloc]initWithData:d encoding:NSASCIIStringEncoding];if(_key.length!=64){[self release];return nil;}_window=[window retain];_coordinator=[coordinator retain];_seen=[NSMutableSet new];_timer=[[NSTimer scheduledTimerWithTimeInterval:.3 target:self selector:@selector(tick:)userInfo:nil repeats:YES]retain];for(NSString*n in @[UIApplicationWillResignActiveNotification,UIApplicationDidEnterBackgroundNotification])[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(lifecycle:)name:n object:nil];}return self;}
- (void)lifecycle:(NSNotification*)n{(void)n;[_snapshot release];_snapshot=nil;} // a lifecycle transition invalidates every observation
- (void)walk:(UIView*)v into:(NSMutableDictionary*)targets nodes:(NSMutableArray*)nodes{
 if(v.hidden||v.alpha<.01||[v isKindOfClass:UIWebView.class])return;NSString*identifier=v.accessibilityIdentifier;
 if(CGXConversationMediaFixtureRoot()&&!identifier.length)identifier=CGXConversationMediaFixtureIdentify(v);
 if(FixtureRoot()&&!identifier.length){
  if([v isKindOfClass:UIButton.class]){NSString*t=[(UIButton*)v titleForState:UIControlStateNormal];if(!t.length)t=v.accessibilityLabel;if(t.length&&t.length<=200)identifier=[@"chat.acceptance.button."stringByAppendingString:t];}
  else if([v isKindOfClass:UITextView.class])identifier=[NSString stringWithFormat:@"chat.acceptance.input.%lu",(unsigned long)nodes.count];
  else if([v isKindOfClass:UITextField.class])identifier=@"chat.acceptance.search";
 }
 if([identifier hasPrefix:@"chat."]&&([v isKindOfClass:UIControl.class]||[v isKindOfClass:UITextView.class]||[v isKindOfClass:UITableView.class])){
  CGRect frame=[v convertRect:v.bounds toView:_window];if(CGRectIntersectsRect(frame,_window.bounds)){if(targets[identifier])targets[identifier]=NSNull.null;else targets[identifier]=v;[nodes addObject:@{@"id":identifier,@"class":NSStringFromClass(v.class),@"enabled":[v isKindOfClass:UIControl.class]?@(((UIControl*)v).enabled):@YES,@"frame":@[@(frame.origin.x),@(frame.origin.y),@(frame.size.width),@(frame.size.height)]}];}
 }for(UIView*child in v.subviews)[self walk:child into:targets nodes:nodes];
}
- (NSDictionary*)observe{NSMutableDictionary*t=[NSMutableDictionary dictionary];NSMutableArray*n=[NSMutableArray array];[self walk:_window into:t nodes:n];[_targets release];_targets=[t copy];[_snapshot release];_snapshot=[NSProcessInfo.processInfo.globallyUniqueString copy];[_observed release];_observed=[NSDate new];return @{@"snapshot":_snapshot,@"nodes":n,@"pid":@((int)getpid())};}
- (NSString*)clipboardFingerprint{NSData*d=[NSPropertyListSerialization dataWithPropertyList:UIPasteboard.generalPasteboard.items?:@[] format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];if(!d)return nil;unsigned char hash[CC_SHA256_DIGEST_LENGTH];CC_SHA256(d.bytes,(CC_LONG)d.length,hash);NSMutableString*s=[NSMutableString string];for(NSUInteger i=0;i<sizeof(hash);i++)[s appendFormat:@"%02x",hash[i]];return s;}
- (NSString*)clipboardPath{return[_directory stringByAppendingPathComponent:@"ChatUIAcceptancePasteboard.plist"];}
- (BOOL)updateClipboardExpectation{NSString*path=[self clipboardPath];NSDictionary*old=[NSDictionary dictionaryWithContentsOfFile:path];if(!old)return YES;NSMutableDictionary*next=[[old mutableCopy]autorelease];next[@"expected"]=[self clipboardFingerprint]?:@"";BOOL ok=[next writeToFile:path atomically:YES];chmod(path.fileSystemRepresentation,0600);return ok;}
- (NSDictionary*)clipboardAction:(NSString*)action{
 NSString*path=[self clipboardPath];if([action isEqual:@"clipboard_backup"]){if([NSFileManager.defaultManager fileExistsAtPath:path])return @{@"ok":@NO,@"error":@"clipboard_backup_exists"};NSArray*items=UIPasteboard.generalPasteboard.items?:@[];NSData*data=[NSPropertyListSerialization dataWithPropertyList:items format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];if(!data||data.length>1048576)return @{@"ok":@NO,@"error":@"clipboard_not_restorable"};BOOL ok=[@{@"items":items,@"expected":[self clipboardFingerprint]?:@""}writeToFile:path atomically:YES];if(ok)chmod(path.fileSystemRepresentation,0600);return @{@"ok":@(ok)};}
 if([action isEqual:@"clipboard_restore"]){NSDictionary*backup=[NSDictionary dictionaryWithContentsOfFile:path];if(!backup||![backup[@"expected"]isEqual:[self clipboardFingerprint]])return @{@"ok":@NO,@"error":@"clipboard_changed_or_missing"};UIPasteboard.generalPasteboard.items=backup[@"items"];BOOL ok=[UIPasteboard.generalPasteboard.items isEqual:backup[@"items"]];if(ok)ok=[NSFileManager.defaultManager removeItemAtPath:path error:NULL];return @{@"ok":@(ok)};}
 NSString*text=UIPasteboard.generalPasteboard.string?:@"";NSData*data=[text dataUsingEncoding:NSUTF8StringEncoding];unsigned char hash[CC_SHA256_DIGEST_LENGTH];CC_SHA256(data.bytes,(CC_LONG)data.length,hash);NSMutableString*sum=[NSMutableString string];for(NSUInteger i=0;i<sizeof(hash);i++)[sum appendFormat:@"%02x",hash[i]];return @{@"ok":@YES,@"characters":@(text.length),@"textSHA256":sum,@"backupPresent":@([NSFileManager.defaultManager fileExistsAtPath:path])};
}
// Old USB fixture drivers can still address the named synthetic scenarios.
static NSString *NamedFixtureAction(NSString *action) {
 if ([action hasPrefix:@"ui8_fixture_"])
  return [@"chat_models_fixture_" stringByAppendingString:[action substringFromIndex:[@"ui8_fixture_" length]]];
 if ([action hasPrefix:@"ui9_fixture_"])
  return [@"operation_controls_fixture_" stringByAppendingString:[action substringFromIndex:[@"ui9_fixture_" length]]];
 if ([action hasPrefix:@"ui7_fixture_"])
  return [@"conversation_media_fixture_" stringByAppendingString:[action substringFromIndex:[@"ui7_fixture_" length]]];
 if ([action hasPrefix:@"live7_"])
  return [@"conversation_services_live_" stringByAppendingString:[action substringFromIndex:[@"live7_" length]]];
 return action;
}
- (NSDictionary*)perform:(NSDictionary*)p{
 NSString *action = NamedFixtureAction(p[@"action"]);
 if([action hasPrefix:@"stock_"]){if(![_snapshot isEqual:p[@"snapshot"]]||-_observed.timeIntervalSinceNow>30)return @{@"ok":@NO,@"error":@"stale_observation"};return CGXStockPreparationFixture(_coordinator,p);}
 if([action hasPrefix:@"conversation_services_live_"]){if(![_snapshot isEqual:p[@"snapshot"]]||-_observed.timeIntervalSinceNow>30)return @{@"ok":@NO,@"error":@"stale_observation"};NSMutableDictionary *command = [[p mutableCopy] autorelease]; command[@"action"] = action; return CGXConversationServiceProbePerform(_coordinator,command);}
 if([action hasPrefix:@"ui_"]){if(![_snapshot isEqual:p[@"snapshot"]]||-_observed.timeIntervalSinceNow>30)return @{@"ok":@NO,@"error":@"stale_observation"};NSDictionary*r=[(FixtureRoot()?:_coordinator.root) acceptanceAction:action value:p[@"value"]];return r?:@{@"ok":@NO};}
 if([action isEqual:@"observe"])return @{@"ok":@YES,@"observation":[self observe]};
 if([action hasPrefix:@"login_layout_"]){
  if(![_snapshot isEqual:p[@"snapshot"]]||-_observed.timeIntervalSinceNow>30)return @{@"ok":@NO,@"error":@"stale_observation"};
  UIViewController *root=_coordinator.root;
  if([action isEqual:@"login_layout_open"]){
   if(root.presentedViewController||FixtureRoot()||[_coordinator.root.diagnostics[@"conversation"][@"sending"]boolValue])return @{@"ok":@NO};
   CGXLoginLayoutFixture *login=[[[CGXLoginLayoutFixture alloc]initWithSession:nil generation:0]autorelease];
   UINavigationController *nav=[_coordinator loginNavigationController:login host:@"Offline"];
   [root presentViewController:nav animated:NO completion:nil];
   return @{@"ok":@YES};
  }
  UIViewController *nav=root.presentedViewController;
  if(![nav isKindOfClass:UINavigationController.class])return @{@"ok":@NO};
  UIViewController *login=[[(UINavigationController*)nav topViewController].childViewControllers lastObject];
  if(![login isKindOfClass:CGXLoginLayoutFixture.class])return @{@"ok":@NO};
  if([action isEqual:@"login_layout_close"]){[root dismissViewControllerAnimated:NO completion:nil];return @{@"ok":@YES};}
  return @{@"ok":@([(CGXLoginLayoutFixture*)login fits])};
 }
 if([action hasPrefix:@"codex_fixture_"]){
  if(![_snapshot isEqual:p[@"snapshot"]]||-_observed.timeIntervalSinceNow>30)return@{@"ok":@NO,@"error":@"stale_observation"};
  if([action isEqual:@"codex_fixture_open"]){if(_coordinator.root.presentedViewController||[_coordinator.root.diagnostics[@"conversation"][@"sending"]boolValue]||[_coordinator.root.diagnostics[@"conversation"][@"uncertain"]boolValue])return@{@"ok":@NO,@"error":@"active_chat"};UIViewController*c=CGXCodexFixtureCreate();if(!c)return@{@"ok":@NO};[_coordinator.root presentViewController:c animated:NO completion:nil];return@{@"ok":@YES};}
  if([action isEqual:@"codex_fixture_close"]){[_coordinator.root dismissViewControllerAnimated:NO completion:nil];return@{@"ok":@(CGXCodexFixtureClose())};}
  return CGXCodexFixtureState(p[@"page"]?:@"state");
 }
 if([action hasPrefix:@"chat_models_fixture_"]){
  if(![_snapshot isEqual:p[@"snapshot"]]||-_observed.timeIntervalSinceNow>30)return @{@"ok":@NO,@"error":@"stale_observation"};
  if([action isEqual:@"chat_models_fixture_state"])return CGXChatModelsFixtureState();
  if([action isEqual:@"chat_models_fixture_mode"]&&[p[@"mode"]isKindOfClass:NSString.class])return CGXChatModelsFixtureMode(p[@"mode"]);
  if([action isEqual:@"chat_models_fixture_open"]){if(CGXConversationMediaFixtureRoot()||_coordinator.root.presentedViewController||[_coordinator.root.diagnostics[@"conversation"][@"sending"]boolValue]||[_coordinator.root.diagnostics[@"conversation"][@"uncertain"]boolValue])return @{@"ok":@NO,@"error":@"active_chat"};UIViewController*f=CGXChatModelsFixtureCreate();if(!f)return @{@"ok":@NO,@"error":@"fixture_unavailable"};[_coordinator.root presentViewController:f animated:NO completion:nil];return @{@"ok":@YES};}
  if([action isEqual:@"chat_models_fixture_close"]){if(!CGXChatModelsFixtureRoot())return @{@"ok":@NO};[_coordinator.root dismissViewControllerAnimated:NO completion:nil];return @{@"ok":@(CGXChatModelsFixtureClose())};}
 }
 // Production conversation UI backed by the local media fixture.
 if([action hasPrefix:@"conversation_media_fixture_"]){
  if(![_snapshot isEqual:p[@"snapshot"]]||-_observed.timeIntervalSinceNow>30)return @{@"ok":@NO,@"error":@"stale_observation"};
  if([action isEqual:@"conversation_media_fixture_open"]){if(FixtureRoot()||_coordinator.root.presentedViewController||[_coordinator.root.diagnostics[@"conversation"][@"sending"]boolValue]||[_coordinator.root.diagnostics[@"conversation"][@"uncertain"]boolValue])return @{@"ok":@NO,@"error":@"active_chat"};UIViewController*f=CGXConversationMediaFixtureCreate([_coordinator conversationServicesForFixture]);if(!f)return @{@"ok":@NO,@"error":@"fixture_unavailable"};[_coordinator.root presentViewController:f animated:NO completion:nil];return @{@"ok":@YES};}
  if(!CGXConversationMediaFixtureRoot())return @{@"ok":@NO,@"error":@"fixture_closed"};
  if([action isEqual:@"conversation_media_fixture_state"])return CGXConversationMediaFixtureState();
  if([action isEqual:@"conversation_media_fixture_mode"]&&[p[@"mode"]isKindOfClass:NSString.class])return CGXConversationMediaFixtureMode(p[@"mode"]);
  if([action isEqual:@"conversation_media_fixture_lifecycle"]&&[p[@"event"]isKindOfClass:NSString.class])return CGXConversationMediaFixtureLifecycle(p[@"event"]);
  if([action isEqual:@"conversation_media_fixture_sheet"])return CGXConversationMediaFixtureSheet(p[@"title"]);
  if([action isEqual:@"conversation_media_fixture_scroll"])return CGXConversationMediaFixtureScroll(p[@"part"]);
  if([action isEqual:@"conversation_media_fixture_close"]){[_coordinator.root dismissViewControllerAnimated:NO completion:nil];return @{@"ok":@(CGXConversationMediaFixtureClose())};}
  return @{@"ok":@NO,@"error":@"action_unavailable"};
 }
 if ([action hasPrefix:@"voice_fixture_"]) {
  if (![_snapshot isEqual:p[@"snapshot"]] || -_observed.timeIntervalSinceNow>30)
   return @{@"ok":@NO, @"error":@"stale_observation"};
  if ([action isEqual:@"voice_fixture_open"]) {
   NSDictionary *conversation = _coordinator.root.diagnostics[@"conversation"];
   if (FixtureRoot() || _coordinator.root.presentedViewController || [conversation[@"sending"] boolValue] || [conversation[@"uncertain"] boolValue])
    return @{@"ok":@NO, @"error":@"fixture_busy"};
   UIViewController *voice = CGXVoiceDeviceFixtureOpen();
   if (!voice) return @{@"ok":@NO, @"error":@"fixture_unavailable"};
   [_coordinator.root presentViewController:voice animated:NO completion:nil];
   return @{@"ok":@YES};
  }
  if ([action isEqual:@"voice_fixture_close"]) {
   if (!CGXVoiceDeviceFixtureClose()) return @{@"ok":@NO};
   [_coordinator.root dismissViewControllerAnimated:NO completion:nil];
   return @{@"ok":@YES};
  }
  return CGXVoiceDeviceFixtureAction(action, p[@"value"]);
 }
 CGXChatRootController*host=FixtureRoot()?:_coordinator.root;
 UINavigationController*nav=host.frontNavigationController;if(![nav isKindOfClass:UINavigationController.class]||(host.presentedViewController&&!FixtureRoot()))return @{@"ok":@NO,@"error":@"modal_or_unavailable"};
 if([action isEqual:@"observe"])return @{@"ok":@YES,@"observation":[self observe]};
 if(![_snapshot isEqual:p[@"snapshot"]]||-_observed.timeIntervalSinceNow>30)return @{@"ok":@NO,@"error":@"stale_observation"};
 if([action isEqual:@"hold_awake"]){if(!_keptAwake){_idleBefore=UIApplication.sharedApplication.idleTimerDisabled;_keptAwake=YES;}UIApplication.sharedApplication.idleTimerDisabled=YES;return @{@"ok":@YES};}
 if([action isEqual:@"release_awake"]){if(_keptAwake)UIApplication.sharedApplication.idleTimerDisabled=_idleBefore;_keptAwake=NO;return @{@"ok":@YES};}
 if([action isEqual:@"dictation_limit"]){NSNumber*ms=p[@"milliseconds"];if(![ms isKindOfClass:NSNumber.class]||![_coordinator.root setDictationLimitMS:ms.unsignedIntegerValue])return @{@"ok":@NO,@"error":@"limit_unavailable"};return @{@"ok":@YES};}
 if([action isEqual:@"operation_controls_fixture_open"]){if([_coordinator.root.diagnostics[@"conversation"][@"sending"]boolValue]||[_coordinator.root.diagnostics[@"conversation"][@"uncertain"]boolValue])return @{@"ok":@NO,@"error":@"active_chat"};UIViewController*c=CGXOperationControlsFixtureCreate();if(!c)return @{@"ok":@NO,@"error":@"fixture_exists"};[nav pushViewController:c animated:NO];return @{@"ok":@YES};}
 if([action isEqual:@"operation_controls_fixture_state"])return CGXOperationControlsFixtureState(nil);
 if([action isEqual:@"operation_controls_fixture_mode"]){if(![p[@"mode"]isKindOfClass:NSString.class])return @{@"ok":@NO,@"error":@"bad_mode"};return CGXOperationControlsFixtureState(p[@"mode"]);}
 if([action isEqual:@"operation_controls_fixture_close"]){[nav popToRootViewControllerAnimated:NO];return @{@"ok":@(CGXOperationControlsFixtureClose())};}
 if([action isEqual:@"clipboard_expect"])return @{@"ok":@([self updateClipboardExpectation])}; // after an acceptance-driven copy
 if([@[@"clipboard_backup",@"clipboard_status",@"clipboard_restore"]containsObject:action])return[self clipboardAction:action];
 if([action isEqual:@"back"]){if(nav.viewControllers.count<2)return @{@"ok":@NO,@"error":@"no_back"};[nav popViewControllerAnimated:NO];return @{@"ok":@YES};}
 id target=_targets[p[@"target"]];if(!target||target==NSNull.null||![(UIView*)target window]||[(UIView*)target isHidden])return @{@"ok":@NO,@"error":@"target_unavailable"};
 if(FixtureRoot()&&[action isEqual:@"switch"]&&[target isKindOfClass:UISwitch.class]&&[p[@"on"]isKindOfClass:NSNumber.class]){[(UISwitch*)target setOn:[p[@"on"]boolValue]animated:NO];[(UISwitch*)target sendActionsForControlEvents:UIControlEventValueChanged];return @{@"ok":@YES};}
 if(FixtureRoot()&&[action isEqual:@"input"]&&[p[@"target"]isEqual:@"chat.acceptance.search"]&&[target isKindOfClass:UITextField.class]&&[p[@"text"]isKindOfClass:NSString.class]&&[p[@"text"]length]<=128){UIView*v=target;while(v&&![v isKindOfClass:UISearchBar.class])v=v.superview;if(!v)return @{@"ok":@NO};UISearchBar*bar=(id)v;bar.text=p[@"text"];if([bar.delegate respondsToSelector:@selector(searchBar:textDidChange:)])[bar.delegate searchBar:bar textDidChange:p[@"text"]];return @{@"ok":@YES};}
 if([action isEqual:@"tap"]&&[target isKindOfClass:UIControl.class]&&[target isEnabled]){[target sendActionsForControlEvents:UIControlEventTouchUpInside];if([@[@"chat.message.copy",@"chat.message.copy_code",@"chat.media-fixture.code.copy"]containsObject:p[@"target"]]&&![self updateClipboardExpectation])return @{@"ok":@NO,@"error":@"clipboard_receipt_write"};return @{@"ok":@YES};}
 if([action isEqual:@"focus"]&&([p[@"target"]isEqual:@"chat.composer"]||[p[@"target"]isEqual:@"chat.dictation.text"]||(FixtureRoot()&&([p[@"target"]hasPrefix:@"chat.acceptance.input."]||[p[@"target"]isEqual:@"chat.composer.expanded"])))&&[target isKindOfClass:UITextView.class]&&[target isEditable])return @{@"ok":@([target becomeFirstResponder])};
 if([action isEqual:@"input"]&&([p[@"target"]isEqual:@"chat.composer"]||[p[@"target"]isEqual:@"chat.dictation.text"]||(FixtureRoot()&&([p[@"target"]hasPrefix:@"chat.acceptance.input."]||[p[@"target"]isEqual:@"chat.composer.expanded"])))&&[target isKindOfClass:UITextView.class]&&[target isEditable]&&[p[@"text"]isKindOfClass:NSString.class]&&[p[@"text"]length]<=1024){UITextView*v=target;v.text=p[@"text"];if([v.delegate respondsToSelector:@selector(textViewDidChange:)])[v.delegate textViewDidChange:v];return @{@"ok":@YES,@"characters":@(v.text.length)};}
 if([action isEqual:@"copy_selection"]&&[p[@"target"]isEqual:@"chat.message.selection"]&&[target isKindOfClass:UITextView.class]){UITextView*v=target;if(!v.selectedRange.length)return @{@"ok":@NO,@"error":@"no_selection"};[v copy:nil];return @{@"ok":@([self updateClipboardExpectation])};}
 if([action isEqual:@"select"]&&([p[@"target"]isEqual:@"chat.history.table"]||[p[@"target"]isEqual:@"chat.session.table"]||[p[@"target"]isEqual:@"chat.messages"]||(FixtureRoot()&&([p[@"target"]isEqual:@"chat.settings.choice"]||[p[@"target"]isEqual:@"chat.inbox"]||[p[@"target"]isEqual:@"chat.media-fixture.form"])))&&[target isKindOfClass:UITableView.class]&&[p[@"row"]isKindOfClass:NSNumber.class]&&(!p[@"section"]||[p[@"section"]isKindOfClass:NSNumber.class])){UITableView*t=target;NSInteger row=[p[@"row"]integerValue],section=[p[@"section"]integerValue];if(section>=0&&section<[t numberOfSections]&&row>=0&&row<[t numberOfRowsInSection:section]){NSIndexPath*i=[NSIndexPath indexPathForRow:row inSection:section];if([t.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)])[t.delegate tableView:t didSelectRowAtIndexPath:i];return @{@"ok":@YES};}}
 return @{@"ok":@NO,@"error":@"action_unavailable"};
}
- (void)tick:(NSTimer*)timer{
 (void)timer;if(![NSFileManager.defaultManager fileExistsAtPath:[_directory stringByAppendingPathComponent:@"ChatUIAcceptanceKey"]]){if(_keptAwake)UIApplication.sharedApplication.idleTimerDisabled=_idleBefore;_keptAwake=NO;[_timer invalidate];return;}[_coordinator writeReceipt];NSString*path=[_directory stringByAppendingPathComponent:@"ChatUIAcceptanceCommand.json"];NSData*d=[NSData dataWithContentsOfFile:path];if(!d||d.length>4096)return;NSDictionary*p=[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];if(![p isKindOfClass:NSDictionary.class]||![p[@"key"]isEqual:_key]||![p[@"id"]isKindOfClass:NSString.class]||[p[@"id"]length]>64||[_seen containsObject:p[@"id"]]||_seen.count>=512)return;
 [_seen addObject:p[@"id"]];NSDictionary*r=nil;@try{r=[self perform:p];}@catch(NSException*e){(void)e;r=@{@"ok":@NO,@"error":@"action_failed"};}NSMutableDictionary*out=[NSMutableDictionary dictionaryWithDictionary:r];out[@"id"]=p[@"id"];[[NSJSONSerialization dataWithJSONObject:out options:0 error:NULL]writeToFile:[_directory stringByAppendingPathComponent:@"ChatUIAcceptanceResult.json"]atomically:YES];if(![p[@"action"]isEqual:@"observe"]){[_snapshot release];_snapshot=nil;}[_coordinator writeReceipt];
}
- (void)dealloc{[NSNotificationCenter.defaultCenter removeObserver:self];[_timer invalidate];[_timer release];[_window release];[_coordinator release];[_directory release];[_key release];[_snapshot release];[_observed release];[_targets release];[_seen release];[super dealloc];}
@end
void CGXChatAcceptanceStart(UIWindow*window,CGXChatCoordinator*coordinator){static CGXChatAcceptance*actor;actor=[[CGXChatAcceptance alloc]initWithWindow:window coordinator:coordinator];(void)actor;}
