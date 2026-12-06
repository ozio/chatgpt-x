// Acceptance-only composition of production UIKit/Core8 with synthetic account,
// generation, picker, recorder and HTTP boundaries. No live service or capture.
#import <UIKit/UIKit.h>
#import "../../ios/screens/attachments/CGXInboxController.h"
#import "../../ios/chat/CGXInstalledState.h"
#define CGX_GENERATION_REPLAY_LIBRARY 1
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-function"
#import "../api/planned-generation/replay.m"
#pragma clang diagnostic pop
#import "../../ios/chat/CGXChatRootController.h"
#import "../../ios/chat/CGXChatUIState.h"
#import "CGXTheme.h"
@interface FixtureGeneration:G8{@public NSDictionary*conversation;NSUInteger reads;}
@end
@implementation FixtureGeneration
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
 if([op isEqual:@"history.list"]){reads++;reply(@{@"items":@[@{@"id":CID,@"title":@"Synthetic models",@"updatedAt":@0}],@"nextToken":NSNull.null},nil);return[[[NineTask alloc]init]autorelease];}
 if([op isEqual:@"messages.reconcile"]){reply(@{@"operationId":p[@"operationId"],@"state":@"completed",@"conversationId":CID,@"userMessageId":plan[@"userMessageId"]?:UID,@"assistantMessageId":AID,@"persisted":@YES},nil);return[[[NineTask alloc]init]autorelease];}
 if([op isEqual:@"history.search"]){reads++;BOOL more=p[@"pageToken"]!=NSNull.null;NSString*cid=more?@"99999999-9999-4999-8999-999999999999":CID;reply(CGXAPIWireSearch(J8(@{@"items":@[@{@"source_type":@"conversation",@"payload":@{@"kind":@"conversation",@"conversation_id":cid},@"title":more?@"Synthetic second page":@"Synthetic search"}],@"cursor":more?(id)NSNull.null:@"synthetic-next-page"}),more?p[@"pageToken"]:nil,NULL),nil);return[[[NineTask alloc]init]autorelease];}
 if([op isEqual:@"history.get"]){reads++;reply(conversation?:Conversation8(),nil);return[[[NineTask alloc]init]autorelease];}
 if([op isEqual:@"messages.send"]){NSDictionary*planned=CGXBuildMessageGenerationPlan(op,p,nil,@"auto",@[],NULL);return[self executeNativePlan:planned context:ctx event:event completion:^(NSDictionary*r,NSError*e){reply(r[@"receipt"],e);}];}
 return[super execute:op parameters:p context:ctx event:event completion:reply];
}
- (id<CGXAPITask>)executeNativePlan:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
 return[super executeNativePlan:p context:ctx event:event completion:^(NSDictionary*r,NSError*e){
  if(!e&&![p[@"temporary"]boolValue]&&[@[@"messages.send",@"messages.edit",@"messages.regenerate"]containsObject:p[@"operation"]]){
   NSDictionary*old=Conversation8();NSMutableDictionary*c=[[old mutableCopy]autorelease];NSMutableArray*messages=[[old[@"messages"]mutableCopy]autorelease];
   NSMutableDictionary*u=[[messages[0]mutableCopy]autorelease],*a=[[messages[1]mutableCopy]autorelease];NSString*uid=p[@"userMessageId"];
   u[@"id"]=uid;u[@"nodeId"]=uid;u[@"text"]=p[@"parameters"][@"text"]?:u[@"text"];a[@"text"]=@"answer";
   messages[0]=u;messages[1]=a;c[@"messages"]=messages;c[@"nodes"]=@[@{@"id":@"55555555-5555-4555-8555-555555555555",@"parent":NSNull.null,@"children":@[uid],@"messageId":NSNull.null},@{@"id":uid,@"parent":@"55555555-5555-4555-8555-555555555555",@"children":@[AID],@"messageId":uid},@{@"id":AID,@"parent":uid,@"children":@[],@"messageId":AID}];
   [conversation release];conversation=[c copy];
  }
  reply(r,e);
 }];
}
- (void)dealloc{[conversation release];[super dealloc];}
@end
// Exercise the actual app-supplied Inbox screen and native picker adapter;
// camera/photos still use synthetic files, and all file HTTP remains synthetic.
#import "../../ios/screens/attachments/CGXAttachmentPicker.h"
#import "../../ios/api/attachments/CGXAttachmentPolicy.h"
#import "../../ios/api/generation/CGXMessageGenerationPlan.h"
@interface FixturePicker:P8{CGXAttachmentPicker*_documents;}
- (id)initWithInbox:(NSString*)inbox;
- (void)setPresenter:(UIViewController*)presenter;
@end
@implementation FixturePicker
- (id)initWithInbox:(NSString*)inbox{if((self=[super init]))_documents=[[CGXAttachmentPicker alloc]initWithPresenter:nil inbox:inbox screenClass:CGXInboxController.class];return self;}
- (void)setPresenter:(UIViewController*)presenter{[_documents setPresenter:presenter];}
- (id<CGXAPITask>)acquire:(NSString*)source selection:(NSString*)selection completion:(void(^)(NSURL*,NSError*))reply{if([source isEqual:@"document"]){calls++;return[_documents acquire:source selection:selection completion:reply];}return[super acquire:source selection:selection completion:reply];}
- (void)dealloc{[_documents release];[super dealloc];}
@end
@interface FixtureHost:NSObject<CGXChatUIHost>{@public NSUInteger signins,logouts;}
@end
@implementation FixtureHost
- (void)chatPrepareConversation:(NSString*)identifier{(void)identifier;}
- (void)chatSignIn{signins++;}
- (void)chatSignInWithProvider:(NSString*)provider{(void)provider;signins++;}
- (void)chatRenew{}
- (void)chatRestore{}
- (void)chatSignOut{logouts++;}
@end
static CGXChatRootController*fixtureRoot;static CGXGenerationOperationCore*fixtureCore;static CGXChatOperationControls*operationControls;static CGXNativeGenerationProvider*generationProvider;static CGXAttachmentProvider*attachmentProvider;static FixtureGeneration*generationHost;static H8*attachmentHTTP;static P8*attachmentPicker;static FixtureHost*fixtureHost;static NineHTTP*controlHTTP;static NineRecorder*fixtureRecorder;static NSString*fixtureDirectory,*savedRecording;static int savedTextSize,savedAppearance;static id savedTextSizePreference,savedAppearancePreference;
UIViewController*CGXChatModelsFixtureCreate(void){
 if(fixtureRoot)return nil;NSString*library=NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,NSUserDomainMask,YES)[0];fixtureDirectory=[[library stringByAppendingPathComponent:[@"ChatGPTXModelsFixture-"stringByAppendingString:CGXChatUUID()]]copy];
 NSString*documents=[fixtureDirectory stringByAppendingPathComponent:@"Documents"],*inbox=[documents stringByAppendingPathComponent:@"Inbox"],*journal=[fixtureDirectory stringByAppendingPathComponent:@"core"];
 NSFileManager*fm=NSFileManager.defaultManager;if(![fm createDirectoryAtPath:documents withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL])return nil;
 CGXFiles*vault=[[[CGXFiles alloc]initWithDirectory:[documents stringByAppendingPathComponent:@"MediaFiles-v1"]inbox:inbox error:NULL]autorelease];if(!vault)return nil;
 NSString*file=[inbox stringByAppendingPathComponent:@"synthetic.txt"];[[@"A synthetic attachment"dataUsingEncoding:NSUTF8StringEncoding]writeToFile:file atomically:YES];
 UIGraphicsBeginImageContextWithOptions(CGSizeMake(1,1),YES,1);[UIColor.whiteColor setFill];UIRectFill(CGRectMake(0,0,1,1));NSData*png=UIImagePNGRepresentation(UIGraphicsGetImageFromCurrentImageContext());UIGraphicsEndImageContext();NSString*image=[inbox stringByAppendingPathComponent:@"synthetic.png"];[png writeToFile:image atomically:YES];
 attachmentPicker=[[FixturePicker alloc]initWithInbox:inbox];attachmentPicker->url=[[NSURL fileURLWithPath:file]retain];attachmentPicker->imageURL=[[NSURL fileURLWithPath:image]retain];attachmentHTTP=[H8 new];attachmentHTTP->estuary=YES;generationHost=[FixtureGeneration new];
 CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:generationHost]autorelease];attachmentProvider=[[CGXAttachmentProvider alloc]initWithNext:local vault:vault inbox:inbox HTTP:attachmentHTTP picker:attachmentPicker journal:[fixtureDirectory stringByAppendingPathComponent:@"media"]capabilities:[NSSet setWithArray:@[@"upload",@"download"]]error:NULL];
 generationProvider=[[CGXNativeGenerationProvider alloc]initWithNext:attachmentProvider generation:generationHost media:attachmentProvider capabilities:[NSSet setWithArray:@[@"temporary",@"edit",@"regenerate",@"model",@"attachments",@"search",@"translate"]]];
 controlHTTP=[NineHTTP new];fixtureRecorder=[NineRecorder new];operationControls=[[CGXChatOperationControls alloc]initWithNext:generationProvider HTTP:controlHTTP recorder:fixtureRecorder coreJournalDirectory:journal controlJournalDirectory:[fixtureDirectory stringByAppendingPathComponent:@"controls"]capabilities:[NSSet setWithArray:@[@"stop",@"transcribe"]]error:NULL];
 NSDictionary*registry=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"contracts"ofType:@"json"]]options:0 error:NULL];fixtureCore=[[CGXGenerationOperationCore alloc]initWithRegistry:CGXAttachmentRegistry(registry)provider:operationControls journalDirectory:journal error:NULL];if(!fixtureCore)return nil;[fixtureCore setContextKey:@"chat-models-local-no-account"];
 savedRecording=[[NSUserDefaults.standardUserDefaults objectForKey:CGXActiveRecordingPreferenceKey]copy];[NSUserDefaults.standardUserDefaults removeObjectForKey:CGXActiveRecordingPreferenceKey];
 savedTextSize=[CGXTheme textSize];savedAppearance=[CGXTheme appearance];savedTextSizePreference=[[NSUserDefaults.standardUserDefaults objectForKey:CGXChatTextSizePreferenceKey]copy];savedAppearancePreference=[[NSUserDefaults.standardUserDefaults objectForKey:CGXChatAppearancePreferenceKey]copy];
 fixtureHost=[FixtureHost new];fixtureRoot=[[CGXChatRootController alloc]initWithCore:fixtureCore host:fixtureHost];[(FixturePicker*)attachmentPicker setPresenter:fixtureRoot];[fixtureRoot applySessionSummary:@{@"authenticated":@YES,@"state":@"authenticated",@"revision":@1,@"renewable":@YES}];return fixtureRoot;
}
CGXChatRootController*CGXChatModelsFixtureRoot(void){return fixtureRoot;}
NSDictionary*CGXChatModelsFixtureState(void){return @{@"ok":@(fixtureRoot!=nil),@"ui":fixtureRoot.diagnostics?:@{},@"core":fixtureCore.diagnostics?:@{},@"plans":@(generationHost?generationHost->calls:0),@"pickerCalls":@(attachmentPicker?attachmentPicker->calls:0),@"fileHTTPCalls":@(attachmentHTTP?attachmentHTTP->requests.count:0),@"controlHTTPCalls":@(controlHTTP?controlHTTP->calls:0),@"syntheticRecordings":@(fixtureRecorder?fixtureRecorder->starts:0),@"lastPlanOperation":(generationHost?generationHost->plan[@"operation"]:nil)?:@"",@"lastPlanModel":(generationHost?generationHost->plan[@"body"][@"model"]:nil)?:@"",@"lastPlanTemporary":(generationHost?generationHost->plan[@"temporary"]:nil)?:@NO,@"accountRequests":@0,@"microphoneRecordings":@0,@"cameraCaptures":@0};}
NSDictionary*CGXChatModelsFixtureMode(NSString*mode){
 if(!fixtureRoot||[fixtureCore.diagnostics[@"activeCount"]unsignedIntegerValue]||![@[@"success",@"transcribe-no-dispatch",@"transcribe-uncertain",@"upload-uncertain",@"generation-rejected",@"generation-pending"]containsObject:mode])return @{@"ok":@NO};
 [controlHTTP->mode release];controlHTTP->mode=[([mode isEqual:@"transcribe-no-dispatch"]?@"no-dispatch":[mode isEqual:@"transcribe-uncertain"]?@"uncertain":@"success")copy];attachmentHTTP->fail=[mode isEqual:@"upload-uncertain"];generationHost->rejectBefore=[mode isEqual:@"generation-rejected"];generationHost->pending=[mode isEqual:@"generation-pending"];generationHost->thinking=generationHost->pending;return CGXChatModelsFixtureState();
}
BOOL CGXChatModelsFixtureClose(void){if(!fixtureRoot)return NO;[fixtureRoot prepareForBackground];[fixtureCore cancelAll];[operationControls deactivate];[generationProvider deactivate];[attachmentProvider deactivate];[fixtureRoot release];fixtureRoot=nil;[fixtureCore release];fixtureCore=nil;[operationControls release];operationControls=nil;[controlHTTP release];controlHTTP=nil;[fixtureRecorder release];fixtureRecorder=nil;[generationProvider release];generationProvider=nil;[attachmentProvider release];attachmentProvider=nil;[generationHost release];generationHost=nil;[attachmentHTTP release];attachmentHTTP=nil;[attachmentPicker release];attachmentPicker=nil;[fixtureHost release];fixtureHost=nil;if(savedRecording)[NSUserDefaults.standardUserDefaults setObject:savedRecording forKey:CGXActiveRecordingPreferenceKey];else[NSUserDefaults.standardUserDefaults removeObjectForKey:CGXActiveRecordingPreferenceKey];[savedRecording release];savedRecording=nil;[CGXTheme setTextSize:savedTextSize];[CGXTheme setAppearance:savedAppearance];if(savedTextSizePreference)[NSUserDefaults.standardUserDefaults setObject:savedTextSizePreference forKey:CGXChatTextSizePreferenceKey];else[NSUserDefaults.standardUserDefaults removeObjectForKey:CGXChatTextSizePreferenceKey];if(savedAppearancePreference)[NSUserDefaults.standardUserDefaults setObject:savedAppearancePreference forKey:CGXChatAppearancePreferenceKey];else[NSUserDefaults.standardUserDefaults removeObjectForKey:CGXChatAppearancePreferenceKey];[savedTextSizePreference release];savedTextSizePreference=nil;[savedAppearancePreference release];savedAppearancePreference=nil;BOOL okay=[NSFileManager.defaultManager removeItemAtPath:fixtureDirectory error:NULL];[fixtureDirectory release];fixtureDirectory=nil;return okay;}
