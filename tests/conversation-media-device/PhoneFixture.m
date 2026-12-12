// Acceptance-only conversation media fixture (never in ordinary builds). The production window
// classes (CGXChatRootController → conversation → CGXConversationInteractions, translation, mail
// form, editor, system sheets) run over the production CGXConversationServicesComposition + AllCore with
// the real G provider and the real CGXLocalMediaDevice (AVAudioPlayer, Photos write), real
// Media/vault downloads and generation and operation controls, all in isolated Library storage. Below that,
// Backend.m answers only fixture reads and refuses/counts everything that would reach the
// service. No account, session, socket or microphone.
#import "../../ios/screens/common/CGXOperationAccess.h"
#import "../../ios/screens/common/CGXUnresolvedIntents.h"
#import <UIKit/UIKit.h>
#import "../../ios/chat/CGXInstalledState.h"
#include <sys/stat.h>
#import "Backend.h"
#import "../../ios/chat/CGXChatRootController.h"
#import "../../ios/chat/CGXChatConversationController.h"
#import "../../ios/chat/CGXChatUIState.h"
#import "../../ios/api/conversation-services/CGXConversationServicesComposition.h"
#import "../../ios/api/media/CGXLocalMediaDevice.h"
#import "../../ios/api/attachments/CGXAttachmentProvider.h"
#import "../../ios/api/generation/CGXNativeGenerationProvider.h"
#import "../../ios/api/chat-feature-extensions/CGXChatFeatureExtensions.h"
#import "../../ios/screens/images/CGXImagePreview.h"
#import "../../ios/api/CGXAPILocalProvider.h"
#import "../../ios/api/CGXAPIWebAdapter.h"
#import "../../ios/core/CGXFiles.h"
#import "../../ios/screens/conversation-interactions/CGXConversationInteractions.h"
#import "CGXTheme.h"
#import "CGXPlaybackView.h"
#import "CGXCodeBlockView.h"
#import "CGXFilePartView.h"
#import "CGXImagePartView.h"
#import "CGXFormViewController.h"
#import "../../ios/api/attachments/CGXAttachmentPolicy.h"

// Counting pass-through to the real device platform; observation reads the real player status.
@interface CGXConversationMediaFixturePlatform:NSObject<CGXLocalMediaPlatform>{@public CGXLocalMediaDevice*device;NSMutableDictionary*actions;NSDictionary*lastPlayback,*lastSave;NSUInteger saves,suspends;}
@end
@implementation CGXConversationMediaFixturePlatform
- (id)init{if((self=[super init])){device=[CGXLocalMediaDevice new];actions=[NSMutableDictionary new];}return self;}
- (NSDictionary*)playback:(NSString*)a assetURL:(NSURL*)u assetId:(NSString*)asset rate:(NSNumber*)rate error:(NSError**)error{
 actions[a]=@([actions[a]unsignedIntegerValue]+1);NSError*e=nil;NSDictionary*r=[device playback:a assetURL:u assetId:asset rate:rate error:&e];
 [lastPlayback release];lastPlayback=[@{@"action":a,@"ok":@(r!=nil),@"code":e.userInfo[@"code"]?:@"",@"fileSHA256":u?CGXConversationMediaFixtureSHA256([NSData dataWithContentsOfURL:u]?:[NSData data]):@""}retain];if(error)*error=e;return r;
}
- (id<CGXAPITask>)saveImages:(NSArray*)URLs completion:(CGXAPIReply)completion{
 saves++;CGXAPIReply done=[[completion copy]autorelease];NSString*hash=URLs.count?CGXConversationMediaFixtureSHA256([NSData dataWithContentsOfURL:URLs[0]]?:[NSData data]):@"";
 return[device saveImages:URLs completion:^(NSDictionary*r,NSError*e){[lastSave release];lastSave=[@{@"files":@(URLs.count),@"fileSHA256":hash,@"saved":r[@"saved"]?:@0,@"completed":r[@"completed"]?:@NO,@"code":e.userInfo[@"code"]?:@"",@"dispatch":e.userInfo[@"dispatch"]?:@""}retain];done(r,e);}];
}
- (void)suspend{suspends++;[device suspend];}
- (NSDictionary*)player{return[device playback:@"status" assetURL:nil assetId:nil rate:nil error:NULL]?:@{};}
- (void)dealloc{[device release];[actions release];[lastPlayback release];[lastSave release];[super dealloc];}
@end
@interface CGXConversationMediaFixtureHost:NSObject<CGXChatUIHost>{@public NSUInteger requests;}
@end
@implementation CGXConversationMediaFixtureHost
- (void)chatPrepareConversation:(NSString*)identifier{(void)identifier;}
- (void)chatSignIn{requests++;}
- (void)chatSignInWithProvider:(NSString*)provider{(void)provider;requests++;}
- (void)chatRenew{requests++;}
- (void)chatRestore{requests++;}
- (void)chatSignOut{requests++;}
@end

static NSDictionary *priorTiers;
static CGXChatRootController*fixtureRoot;static CGXConversationServicesCore*fixtureCore;static CGXConversationServicesComposition*services,*productionServices;static CGXConversationMediaFixtureCounter*operationCounter;static CGXConversationMediaFixtureBackend*fixtureBackend;static CGXConversationMediaFixtureWeb*webPreferences;static CGXConversationMediaFixturePlatform*mediaPlatform;
static CGXAttachmentProvider*attachments;static CGXNativeGenerationProvider*generation;static CGXChatOperationControls*operationControls;static CGXFiles*fixtureVault;static CGXConversationMediaFixtureHost*fixtureHost;static NSString*fixtureDirectory;static NSDictionary*savedPreferences;static int savedAppearance,savedTextSize;static id backgroundObserver;static NSUInteger resignActiveCount,syntheticBackgroundCount,ownerChanges;
static CGXChatFeatureProvider *previewProvider;
static CGXAssetDataReader (^priorImageResolver)(NSString *);
static BOOL imageResolverInstalled;

static void SetFixtureImageResolver(BOOL available) {
 if (available) {
  CGXImagePreviewSetResolver(^CGXAssetDataReader(NSString *asset) {
   return [services imagePreviewReaderForAsset:asset];
  });
 } else {
  CGXImagePreviewSetResolver(nil);
 }
}

static NSArray*Keys(void){return @[CGXChatAppearancePreferenceKey,CGXChatTextSizePreferenceKey,@"AppleLanguages",CGXActiveRecordingPreferenceKey];}
static NSDictionary*Load(NSString*name){NSString*p=[NSBundle.mainBundle pathForResource:name ofType:@"json"];NSData*d=p?[NSData dataWithContentsOfFile:p]:nil;id v=d?[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL]:nil;return[v isKindOfClass:NSDictionary.class]?v:nil;}
// The production coordinator's -deactivate/-invalidateProviders for the fixture stack.
static void Deactivate(void){[fixtureRoot prepareForBackground];[fixtureRoot invalidateConversationFeatureContext];[services deactivate];[operationControls deactivate];[generation deactivate];[attachments deactivate];}
static BOOL Fail(void);
CGXChatRootController*CGXConversationMediaFixtureRoot(void){return fixtureRoot;}
UIViewController*CGXConversationMediaFixtureCreate(CGXConversationServicesComposition*production){
 if(fixtureRoot||fixtureDirectory)return nil;NSFileManager*fm=NSFileManager.defaultManager;
 // App-wide state the fixture may change, captured first: any failure below restores exactly this.
 NSDictionary*domain=[NSUserDefaults.standardUserDefaults persistentDomainForName:NSBundle.mainBundle.bundleIdentifier];NSMutableDictionary*saved=[NSMutableDictionary dictionary];for(NSString*k in Keys())if(domain[k])saved[k]=domain[k];savedPreferences=[saved copy];
 priorTiers=[CGXCurrentOperationTiers() copy];
 savedAppearance=[CGXTheme appearance];savedTextSize=[CGXTheme textSize];productionServices=[production retain];NSString*library=NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,NSUserDomainMask,YES)[0];
 fixtureDirectory=[[library stringByAppendingPathComponent:[@"ChatGPTXConversationMediaFixture-"stringByAppendingString:CGXChatUUID()]]copy];NSString*docs=[fixtureDirectory stringByAppendingPathComponent:@"Documents"],*inbox=[docs stringByAppendingPathComponent:@"Inbox"],*journal=[fixtureDirectory stringByAppendingPathComponent:@"core"];
 if(![fm createDirectoryAtPath:docs withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]){Fail();return nil;}chmod(fixtureDirectory.fileSystemRepresentation,0700);
 NSMutableDictionary*x=[NSMutableDictionary dictionary];for(NSString*k in CGXConversationServiceModuleIDs())if(Load(CGXConversationServiceContractName(k)))x[k]=Load(CGXConversationServiceContractName(k));NSDictionary*admission=Load(@"conversation-services-admission"),*base=CGXAttachmentRegistry(Load(@"contracts"));
 fixtureBackend=[CGXConversationMediaFixtureBackend new];webPreferences=[CGXConversationMediaFixtureWeb new];webPreferences->backend=fixtureBackend;mediaPlatform=[CGXConversationMediaFixturePlatform new];NSError*e=nil;
 fixtureVault=[[CGXFiles alloc]initWithDirectory:[docs stringByAppendingPathComponent:@"MediaFiles-v1"]inbox:inbox error:&e];
 CGXWebSession*session=[[[CGXWebSession alloc]initWithStore:webPreferences provider:webPreferences jar:webPreferences clock:^NSTimeInterval{return[[NSDate date]timeIntervalSince1970];}]autorelease];
 NSString*roots=@"/nonexistent/conversation-media-fixture-roots.pem"; // no trust store: an accidental TLS path cannot connect
 CGXAPIWebAdapter*adapter=[[[CGXAPIWebAdapter alloc]initWithSession:session roots:roots workspace:nil permittedReads:[NSSet set]]autorelease];
 CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:fixtureBackend]autorelease];
 attachments=fixtureVault?[[CGXAttachmentProvider alloc]initWithNext:local vault:fixtureVault inbox:inbox HTTP:fixtureBackend picker:nil journal:[fixtureDirectory stringByAppendingPathComponent:@"media"]capabilities:[NSSet setWithObject:@"download"]error:&e]:nil;
 generation=attachments?[[CGXNativeGenerationProvider alloc]initWithNext:attachments generation:fixtureBackend media:attachments capabilities:[NSSet setWithArray:@[@"model",@"translate"]]]:nil;
 operationControls=generation?[[CGXChatOperationControls alloc]initWithNext:generation HTTP:fixtureBackend recorder:fixtureBackend coreJournalDirectory:journal controlJournalDirectory:[fixtureDirectory stringByAppendingPathComponent:@"controls"]capabilities:[NSSet setWithArray:@[@"stop",@"transcribe"]]error:&e]:nil;
 services=operationControls&&x.count==7&&admission&&base?[[CGXConversationServicesComposition alloc]initWithBase:base extensions:x admission:admission adapter:adapter roots:roots next:operationControls media:attachments generation:fixtureBackend vault:fixtureVault directory:[fixtureDirectory stringByAppendingPathComponent:@"conversation-services"]platform:mediaPlatform capture:nil transport:fixtureBackend error:&e]:nil;
 NSDictionary *extensions = services ? CGXChatFeatureRegistry(services.registry, Load(@"contracts-chat-interactions"), Load(@"contracts-skill-autocomplete"), &e) : nil;
 NSMutableDictionary *registry = nil;
 for (NSDictionary *operation in extensions[@"operations"]) {
  if (![operation[@"id"] isEqual:@"images.gallery.prepare"]) continue;
  // Add only the production viewer operation. Keep the rest of this fixture's registry intact.
  registry = [[services.registry mutableCopy] autorelease];
  registry[@"operations"] = [services.registry[@"operations"] arrayByAddingObject:operation];
  break;
 }
 previewProvider = registry ? [[CGXChatFeatureProvider alloc] initWithNext:services.provider HTTP:fixtureBackend registry:registry vault:fixtureVault inboxDirectory:inbox journalDirectory:[fixtureDirectory stringByAppendingPathComponent:@"viewer"] platform:mediaPlatform] : nil;
 operationCounter = previewProvider ? [[CGXConversationMediaFixtureCounter alloc] initWithNext:previewProvider] : nil;
 fixtureCore = operationCounter ? [[CGXConversationServicesCore alloc] initWithRegistry:registry provider:operationCounter journalDirectory:journal error:&e] : nil;
 if(!fixtureCore){Fail();return nil;}[fixtureCore setContextKey:@"conversation-media-fixture-no-account"];
 NSDictionary *context = @{@"key":@"conversation-media-fixture-no-account", @"generation":fixtureCore.diagnostics[@"generation"]};
 if (![previewProvider bindIdentity:@{@"accountId":@"fixture-account", @"userId":@"fixture-user"} context:context]) { Fail(); return nil; }
 priorImageResolver = CGXImagePreviewCopyResolverForFixture();
 imageResolverInstalled = YES;
 SetFixtureImageResolver(YES);
 [previewProvider setImagePreviewResolver:^NSData *(NSString *asset) {
  CGXAssetDataReader read = [services imagePreviewReaderForAsset:asset];
  return read ? read() : nil;
 }];
 [NSUserDefaults.standardUserDefaults removeObjectForKey:CGXActiveRecordingPreferenceKey]; // the fixture never adopts a production recording
 NSMutableDictionary *tiers = [[services.tiers mutableCopy] autorelease];
 tiers[@"images.gallery.prepare"] = CGXChatFeatureTiers()[@"images.gallery.prepare"];
 CGXSetOperationTiers(tiers);CGXSetImageExportResolver(^NSArray*(NSString*token){return[services exportURLsForToken:token];});
 backgroundObserver=[[NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:nil usingBlock:^(NSNotification*n){(void)n;resignActiveCount++;Deactivate();}]retain];
 fixtureHost=[CGXConversationMediaFixtureHost new];fixtureRoot=[[CGXChatRootController alloc]initWithCore:fixtureCore host:fixtureHost];[fixtureRoot view];
 [fixtureRoot applySessionSummary:@{@"authenticated":@YES,@"state":@"authenticated",@"revision":@1,@"renewable":@NO}];
 if(![fixtureRoot openConversationIdentifier:CGXConversationMediaFixtureConversationID]){Fail();return nil;}return fixtureRoot;
}
static NSDictionary*Asset(NSString*file,NSData*bytes){
 NSDictionary*d=operationCounter->last[[@"assets.download:"stringByAppendingString:file]];NSDictionary*v=d[@"assetId"]?[fixtureVault assetForID:d[@"assetId"]error:NULL]:nil;NSURL*u=v?[fixtureVault URLForAssetID:d[@"assetId"]error:NULL]:nil;
 return @{@"downloaded":@(d!=nil),@"mediaType":d[@"mediaType"]?:@"",@"vaultPresent":@(v!=nil),@"vaultSHA256":v[@"sha256"]?:@"",@"fileSHA256":u?CGXConversationMediaFixtureSHA256([NSData dataWithContentsOfURL:u]?:[NSData data]):@"",@"expectedSHA256":CGXConversationMediaFixtureSHA256(bytes),@"bytes":@(bytes.length)};
}
static void Find(UIView*v,Class c,NSMutableArray*out){if([v isKindOfClass:c])[out addObject:v];for(UIView*s in v.subviews)Find(s,c,out);}
static NSArray*Sheets(void){NSMutableArray*a=[NSMutableArray array];for(UIWindow*w in UIApplication.sharedApplication.windows)Find(w,UIActionSheet.class,a);return a;}
// Runtime regression for the height pass: every cached live player stays out of the controller's
// off-screen measuring card and keeps its delegate; on-screen players are exactly cached instances.
static NSDictionary*Players(UIViewController*chat){
 if(!chat)return @{};
 if(![chat isKindOfClass:CGXChatConversationController.class])return @{@"error":@"introspection_unavailable"};
 CGXChatConversationController*conversation=(CGXChatConversationController*)chat;
 CGXConversationInteractions*helper=[conversation conversationInteractionsForFixture];
 NSDictionary*cache=[helper playbackViewsForFixture];
 UIView*measure=[conversation messageMeasurementCardForFixture];
 NSMutableArray*tables=[NSMutableArray array];Find(chat.view,UITableView.class,tables);UITableView*table=nil;for(UITableView*t in tables)if([t.accessibilityIdentifier isEqual:@"chat.messages"])table=t;
 NSUInteger window=0,inTable=0,inMeasure=0,bound=0;for(CGXPlaybackView*v in cache.allValues){if(v.window)window++;if(table&&[v isDescendantOfView:table])inTable++;if(measure&&[v isDescendantOfView:measure])inMeasure++;if(v.delegate==helper)bound++;}
 NSMutableArray*shown=[NSMutableArray array],*measuring=[NSMutableArray array];if(table)Find(table,CGXPlaybackView.class,shown);if(measure)Find(measure,CGXPlaybackView.class,measuring);
 NSUInteger shownCached=0,measuringCached=0;for(id v in shown)if([cache.allValues indexOfObjectIdenticalTo:v]!=NSNotFound)shownCached++;for(id v in measuring)if([cache.allValues indexOfObjectIdenticalTo:v]!=NSNotFound)measuringCached++;
 BOOL ok=inMeasure==0&&measuringCached==0&&bound==cache.count&&shownCached==shown.count;
 return @{@"cached":@(cache.count),@"cachedInWindow":@(window),@"cachedInMessagesTable":@(inTable),@"cachedInMeasureCard":@(inMeasure),@"cachedDelegateBound":@(bound),@"shownInTable":@(shown.count),@"shownCached":@(shownCached),@"measureCardPlayers":@(measuring.count),@"measureCardCached":@(measuringCached),@"ok":@(ok)};
}
static NSDictionary*Text(NSString*t){return @{@"characters":@(t.length),@"textSHA256":CGXConversationMediaFixtureTextSHA256(t?:@"")};}
// The kit's iOS 6 line-break check (+[CGXComposerView lineBreakProbe], synthetic text: lengths, hashes,
// booleans): measured once per fixture on the first state read, cached, released on close.
static NSArray*lineBreakMode;
NSDictionary*CGXConversationMediaFixtureState(void){
 if(!fixtureRoot)return @{@"ok":@NO,@"error":@"fixture_closed"};
 if(!lineBreakMode)lineBreakMode=[[CGXComposerView lineBreakProbe]copy];
 NSMutableArray*stack=[NSMutableArray array];for(UIViewController*c in fixtureRoot.frontNavigationController.viewControllers)[stack addObject:NSStringFromClass(c.class)];
 NSMutableArray*presented=[NSMutableArray array];for(UIViewController*c=fixtureRoot.presentedViewController;c;c=c.presentedViewController)[presented addObject:[c isKindOfClass:UINavigationController.class]?[NSString stringWithFormat:@"%@>%@",NSStringFromClass(c.class),NSStringFromClass([(UINavigationController*)c topViewController].class)]:NSStringFromClass(c.class)];
 CGXChatConversationController*chat=nil;for(UIViewController*c in fixtureRoot.frontNavigationController.viewControllers)if([c isKindOfClass:CGXChatConversationController.class])chat=(id)c;
 CGXComposerView*composer=[(id)chat interactionComposer];NSMutableArray*editors=[NSMutableArray array];if(fixtureRoot.presentedViewController)Find(fixtureRoot.presentedViewController.view,UITextView.class,editors);UITextView*editor=nil;for(UITextView*t in editors)if([t.accessibilityIdentifier isEqual:@"chat.composer.expanded"])editor=t;
 NSMutableArray*sheets=[NSMutableArray array];for(UIActionSheet*s in Sheets()){NSMutableArray*titles=[NSMutableArray array];for(NSInteger i=0;i<s.numberOfButtons;i++)[titles addObject:[s buttonTitleAtIndex:i]?:@""];[sheets addObject:titles];}
 NSMutableDictionary*latches=[NSMutableDictionary dictionary];for(NSString*f in @[CGXConversationMediaFixtureImageFile,CGXConversationMediaFixtureAudioFile])for(NSString*k in @[[@"photos:"stringByAppendingString:f],[NSString stringWithFormat:@"download:%@:%@",CGXConversationMediaFixtureAssistantID,f]])latches[k]=@(CGXIntentIsUnresolved(k));
 NSRange sel=composer.textView.selectedRange;
 NSDictionary*state=@{@"ok":@YES,@"fixture":@"conversation-media",@"ui":fixtureRoot.diagnostics?:@{},@"core":fixtureCore.diagnostics?:@{},@"composition":services.diagnostics?:@{},@"contextGeneration":@(CGXOperationContextGeneration(fixtureCore)),
  @"dispatched":[[operationCounter->dispatched copy]autorelease],@"completed":[[operationCounter->completed copy]autorelease],@"failures":[[operationCounter->failures copy]autorelease],@"results":[[operationCounter->last copy]autorelease],@"backend":fixtureBackend.diagnostics,
  @"platform":@{@"actions":[[mediaPlatform->actions copy]autorelease],@"suspends":@(mediaPlatform->suspends),@"photosSaves":@(mediaPlatform->saves),@"lastPlayback":mediaPlatform->lastPlayback?:@{},@"lastSave":mediaPlatform->lastSave?:@{},@"player":[mediaPlatform player]},
  @"assets":@{@"image":Asset(CGXConversationMediaFixtureImageFile,CGXConversationMediaFixtureImagePNG()),@"audio":Asset(CGXConversationMediaFixtureAudioFile,CGXConversationMediaFixtureAudioWAV())},@"latches":latches,
  @"expected":@{@"code":Text(CGXConversationMediaFixtureExpectedCode()),@"audioSeconds":@30,@"imagePixels":@"64x64"},
  @"composer":composer?@{@"text":Text(composer.text),@"selectionStart":@(sel.location==NSNotFound?0:sel.location),@"selectionLength":@(sel.length),@"dictating":@(composer.dictating)}:@{},
  @"editor":editor?@{@"presented":@YES,@"text":Text(editor.text)}:@{@"presented":@NO},@"lineBreakProbe":lineBreakMode?:@[],@"playerHierarchy":Players(chat),@"stack":stack,@"presented":presented,@"actionSheets":sheets,
  @"lifecycle":@{@"resignActive":@(resignActiveCount),@"syntheticBackground":@(syntheticBackgroundCount),@"ownerChanges":@(ownerChanges)},@"hostRequests":@(fixtureHost->requests),@"accountRequests":@0,@"networkRequests":@0};
 return[NSJSONSerialization isValidJSONObject:state]?state:@{@"ok":@NO,@"error":@"state_not_json"}; // the actor serializes outside its @try
}
NSDictionary*CGXConversationMediaFixtureMode(NSString*mode){
 NSArray*modes=@[@"files-ready",@"files-hold",@"translation-synthetic",@"translation-pending",@"translation-refused",@"preview-unavailable",@"preview-ready"];
 if(!fixtureRoot||![modes containsObject:mode]||[fixtureCore.diagnostics[@"activeCount"]unsignedIntegerValue])return @{@"ok":@NO,@"error":@"fixture_busy_or_bad_mode"};
 if ([mode hasPrefix:@"preview-"]) {
  SetFixtureImageResolver([mode isEqual:@"preview-ready"]);
  for (UIViewController *controller in fixtureRoot.frontNavigationController.viewControllers) {
   if ([controller isKindOfClass:CGXChatConversationController.class]) [(id)controller interactionRender];
  }
  NSMutableArray *images = [NSMutableArray array];
  Find(fixtureRoot.view, CGXImagePartView.class, images);
  NSArray *states = [images valueForKey:@"previewState"];
  return @{@"ok":@YES, @"previewStates":states, @"unavailableState":@(CGXImagePreviewUnavailable)};
 }
 if([mode hasPrefix:@"files-"])fixtureBackend->holdFiles=[mode isEqual:@"files-hold"];else{[fixtureBackend->translation release];fixtureBackend->translation=[[mode substringFromIndex:12]copy];}
 return CGXConversationMediaFixtureState();
}
// owner_change: the production binding's owner/credential transition (new Core context, providers
// invalidated). background: the same handler as a real resign, counted separately as synthetic.
NSDictionary*CGXConversationMediaFixtureLifecycle(NSString*event){
 if(!fixtureRoot)return @{@"ok":@NO,@"error":@"fixture_closed"};
 if([event isEqual:@"owner_change"]){ownerChanges++;[fixtureCore setContextKey:[NSString stringWithFormat:@"conversation-media-fixture-owner-%lu",(unsigned long)ownerChanges+1]];[fixtureRoot invalidateConversationFeatureContext];[services deactivate];[operationControls deactivate];[generation deactivate];[attachments deactivate];}
 else if([event isEqual:@"background"]){syntheticBackgroundCount++;Deactivate();}else return @{@"ok":@NO,@"error":@"bad_event"};
 return CGXConversationMediaFixtureState();
}
// A visible action sheet button by exact title, through the button's own UIKit target-action.
NSDictionary*CGXConversationMediaFixtureSheet(NSString*title){
 NSArray*s=Sheets();if(!fixtureRoot||s.count!=1||![title isKindOfClass:NSString.class])return @{@"ok":@NO,@"error":@"sheet_unavailable"};
 NSMutableArray*buttons=[NSMutableArray array];Find(s[0],UIButton.class,buttons);UIButton*hit=nil;NSUInteger n=0;for(UIButton*b in buttons)if([[b titleForState:UIControlStateNormal]isEqual:title]&&b.enabled&&!b.hidden){hit=b;n++;}
 if(n!=1)return @{@"ok":@NO,@"error":@"button_unavailable"};[hit sendActionsForControlEvents:UIControlEventTouchUpInside];return @{@"ok":@YES};
}
// Brings an answer part of the fixture conversation on screen (the user's scroll, via UIKit).
NSDictionary*CGXConversationMediaFixtureScroll(NSString*part){
 NSDictionary*classes=@{@"code":CGXCodeBlockView.class,@"image":CGXImagePartView.class,@"file":CGXFilePartView.class,@"playback":CGXPlaybackView.class};
 NSMutableArray*tables=[NSMutableArray array];if(fixtureRoot)Find(fixtureRoot.view,UITableView.class,tables);UITableView*table=nil;for(UITableView*t in tables)if([t.accessibilityIdentifier isEqual:@"chat.messages"]&&t.window)table=t;
 if(!table||![part isKindOfClass:NSString.class])return @{@"ok":@NO,@"error":@"scroll_unavailable"};
 if([part isEqual:@"top"]){[table setContentOffset:CGPointMake(0,-table.contentInset.top)animated:NO];return @{@"ok":@YES};}
 Class c=classes[part];NSMutableArray*views=[NSMutableArray array];if(c)Find(table,c,views);if(views.count!=1)return @{@"ok":@NO,@"error":@"part_unavailable",@"count":@(views.count)};
 UIView*v=views[0];[table scrollRectToVisible:[v convertRect:v.bounds toView:table]animated:NO];return @{@"ok":@YES};
}
BOOL CGXConversationMediaFixtureClose(void){
 if(!fixtureRoot&&!fixtureDirectory)return NO;
 if(backgroundObserver){[NSNotificationCenter.defaultCenter removeObserver:backgroundObserver];[backgroundObserver release];backgroundObserver=nil;}
 [fixtureRoot prepareForBackground];[fixtureRoot invalidateConversationFeatureContext];[fixtureCore cancelAll];
 if (imageResolverInstalled) {
  CGXImagePreviewSetResolver(priorImageResolver);
  [priorImageResolver release];
  priorImageResolver = nil;
  imageResolverInstalled = NO;
 }
 [previewProvider deactivate];[previewProvider release];previewProvider=nil;
 [services deactivate];[operationControls deactivate];[generation deactivate];[attachments deactivate];
 // The production composition's tiers and export resolver come back; fixture latches end with it.
 CGXSetOperationTiers(priorTiers);
 BOOL tiersRestored=CGXCurrentOperationTiers()==priorTiers||[CGXCurrentOperationTiers() isEqual:priorTiers];
 [priorTiers release];priorTiers=nil;
 CGXConversationServicesComposition*p=productionServices;CGXSetImageExportResolver(p?^NSArray*(NSString*token){return[p exportURLsForToken:token];}:nil);
 for(NSString*f in @[CGXConversationMediaFixtureImageFile,CGXConversationMediaFixtureAudioFile]){CGXForgetUnresolvedIntent([@"photos:"stringByAppendingString:f]);CGXForgetUnresolvedIntent([NSString stringWithFormat:@"download:%@:%@",CGXConversationMediaFixtureAssistantID,f]);}
 [fixtureRoot release];fixtureRoot=nil;[fixtureCore release];fixtureCore=nil;[operationCounter release];operationCounter=nil;[services release];services=nil;[operationControls release];operationControls=nil;[generation release];generation=nil;[attachments release];attachments=nil;[fixtureVault release];fixtureVault=nil;
 [mediaPlatform release];mediaPlatform=nil;[webPreferences release];webPreferences=nil;[fixtureBackend release];fixtureBackend=nil;[fixtureHost release];fixtureHost=nil;[productionServices release];productionServices=nil;[lineBreakMode release];lineBreakMode=nil;
 [CGXTheme setAppearance:(CGXAppearance)savedAppearance];[CGXTheme setTextSize:(CGXTextSize)savedTextSize];
 // Raw app-domain values back now and once more after the released fixture controllers finished
 // deallocating (their dictation delegate writes ChatGPTXUI9RecordingID while it tears down).
 NSDictionary*saved=[savedPreferences autorelease];savedPreferences=nil;void(^restore)(void)=^{NSUserDefaults*d=NSUserDefaults.standardUserDefaults;for(NSString*k in Keys()){if(saved[k])[d setObject:saved[k]forKey:k];else[d removeObjectForKey:k];}[d synchronize];};
 restore();dispatch_async(dispatch_get_main_queue(),[[restore copy]autorelease]);
 BOOL clean=fixtureDirectory&&[NSFileManager.defaultManager removeItemAtPath:fixtureDirectory error:NULL];[fixtureDirectory release];fixtureDirectory=nil;resignActiveCount=syntheticBackgroundCount=ownerChanges=0;return clean&&tiersRestored;
}
static BOOL Fail(void){CGXConversationMediaFixtureClose();return NO;}
// Fixture-only stable names for kit controls that have no production identifier.
NSString*CGXConversationMediaFixtureIdentify(UIView*v){
 if(!fixtureRoot)return nil;UIView*s=v.superview;
 if([s isKindOfClass:CGXPlaybackView.class])return v==[(CGXPlaybackView*)s playButton]?@"chat.media-fixture.playback.play":v==[(CGXPlaybackView*)s stopButton]?@"chat.media-fixture.playback.stop":nil;
 if([s isKindOfClass:CGXFilePartView.class]&&v==[(CGXFilePartView*)s actionButton])return @"chat.media-fixture.file.action";
 if([v isKindOfClass:UIButton.class])for(UIView*a=s;a;a=a.superview)if([a isKindOfClass:CGXCodeBlockView.class])return @"chat.media-fixture.code.copy";
 if([v isKindOfClass:UITableView.class]){for(UIResponder*r=v;r;r=r.nextResponder)if([r isKindOfClass:UIViewController.class])return[r isKindOfClass:CGXFormViewController.class]?@"chat.media-fixture.form":nil;}
 return nil;
}
