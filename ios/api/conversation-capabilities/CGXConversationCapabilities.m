#import "CGXConversationCapabilities.h"
#import "../device-conversation-media/CGXDeviceConversationMedia.h"
#import "../conversation-content-actions/CGXConversationContent.h"
#import "../account-subscription/CGXAccountSubscription.h"
#import "../attachments/CGXAttachmentProvider.h"
#import "../../core/CGXFiles.h"
NSDictionary *CGXConversationCapabilitiesRegistry(NSDictionary *base,NSError **error){
 if(![base isKindOfClass:NSDictionary.class]){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
 NSDictionary *r=CGXDeviceConversationMediaRegistry(base,error);
 if(r)r=CGXConversationContentRegistry(r,error);
 if(r)r=CGXAccountSubscriptionRegistry(r,error);
 if(!r)return nil;
 NSDictionary*fileSchema=nil;for(NSDictionary*op in r[@"operations"])if([op[@"id"]isEqual:@"projects.filesAdd"])fileSchema=op[@"requestSchema"][@"properties"][@"files"][@"items"];
 if(!fileSchema){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
 NSMutableDictionary*result=[[r mutableCopy]autorelease];NSMutableArray*ops=[[r[@"operations"]mutableCopy]autorelease];
 [ops addObject:@{@"id":@"projects.uploads.list",@"requestSchema":@{@"type":@"object",@"properties":@{},@"required":@[],@"additionalProperties":@NO},@"responseSchema":@{@"type":@"object",@"properties":@{@"items":@{@"type":@"array",@"items":fileSchema,@"maxItems":@128}},@"required":@[@"items"],@"additionalProperties":@NO},@"events":@[]}];result[@"operations"]=ops;
 NSMutableArray*map=[NSMutableArray array];for(NSDictionary*f in r[@"featureMap"]){if([f[@"featureId"]isEqual:@"projects.files"]){NSMutableDictionary*updated=[[f mutableCopy]autorelease];updated[@"operations"]=[f[@"operations"]arrayByAddingObject:@"projects.uploads.list"];[map addObject:updated];}else[map addObject:f];}result[@"featureMap"]=map;
 return CGXAPIJSONSnapshot(result,4*1024*1024);
}
NSDictionary *CGXConversationCapabilitiesTiers(void){
 NSMutableDictionary *r=[NSMutableDictionary dictionaryWithDictionary:CGXDeviceConversationMediaTiers()];
 r[@"projects.uploads.list"]=@"local";[r addEntriesFromDictionary:CGXConversationContentTiers()];[r addEntriesFromDictionary:CGXAccountSubscriptionTiers()];
 return [[r copy]autorelease];
}
@implementation CGXConversationCapabilitiesCore
- (id<CGXAPITask>)perform:(NSString *)op parameters:(NSDictionary *)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 // Snapshot before dispatch: a caller mutating a mutable NSString cannot change
 // how the eventual cancellation is classified.
 NSString *command=[op isKindOfClass:NSString.class]?[[op copy]autorelease]:nil;
 BOOL mutation=command&&CGXConversationContentMutation(command);
 return [super perform:command parameters:p event:event completion:^(NSDictionary *r,NSError *e){
  if(mutation&&[@[@"cancelled",@"stale_context",@"invalid_response"]containsObject:e.userInfo[@"code"]]&&[e.userInfo[@"dispatch"]isEqual:@"none"])e=CGXAPIError(e.userInfo[@"code"],@"possible");
  if(reply)reply(r,e);
 }];
}
@end
@interface CGXConversationCapabilityObserver(){id<CGXAPIProvider> _next;CGXDeviceConversationMediaProvider *_local;CGXAttachmentProvider *_media;CGXFiles *_vault;BOOL(^_projectBinder)(NSArray*,NSDictionary*);}
@end
@implementation CGXConversationCapabilityObserver
- (id)initWithNext:(id<CGXAPIProvider>)next local:(CGXDeviceConversationMediaProvider *)local media:(CGXAttachmentProvider *)media vault:(CGXFiles *)vault{
 if((self=[super init])){if(!next||!local||!media||!vault){[self release];return nil;}_next=[next retain];_local=[local retain];_media=[media retain];_vault=[vault retain];}return self;
}
- (void)setProjectUploadBinder:(BOOL(^)(NSArray*,NSDictionary*))binder{[_projectBinder release];_projectBinder=[binder copy];}
- (id<CGXAPITask>)execute:(NSString *)op parameters:(NSDictionary *)p context:(NSDictionary *)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 if(![_media bindContext:ctx]){if(reply)reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}
 if([@[@"projects.uploads.list",@"projects.filesAdd"]containsObject:op]){
  NSError*error=nil;NSArray*files=[_media uploadedProjectFilesForContext:ctx error:&error];
  if(!files){if(reply)reply(nil,error);return nil;}
  if([op isEqual:@"projects.uploads.list"]){if(reply)reply(@{@"items":files},nil);return nil;}
  NSMutableArray*selected=[NSMutableArray array];
  for(NSDictionary*requested in p[@"files"]){NSDictionary*matched=nil;for(NSDictionary*actual in files)if([actual isEqual:requested]){matched=actual;break;}if(!matched){if(reply)reply(nil,CGXAPIError(@"owner_mismatch",@"none"));return nil;}[selected addObject:matched];}
  if(!_projectBinder||!_projectBinder(selected,ctx)){if(reply)reply(nil,CGXAPIError(@"capability_unverified",@"none"));return nil;}
 }
 return [_next execute:op parameters:p context:ctx event:event completion:reply];
}
- (void)didValidate:(NSString *)op result:(NSDictionary *)r context:(NSDictionary *)ctx{
 if([_next respondsToSelector:_cmd])[_next didValidate:op result:r context:ctx];
 if([@[@"messages.newDraft",@"projects.newDraft"]containsObject:op]&&[r[@"draftId"]isKindOfClass:NSString.class])[_local bindDraft:r[@"draftId"]context:ctx];
 if([@[@"assets.acquire",@"assets.upload",@"assets.download",@"images.resize",@"images.sketch",@"images.annotate",@"images.mask.create"]containsObject:op]&&[r[@"assetId"]isKindOfClass:NSString.class]){
  NSDictionary *asset=[_vault assetForID:r[@"assetId"]error:NULL];if(asset)[_local bindAssets:@[asset]context:ctx];
 }
 // Only a completed, validated reply may trigger an opt-in local notice. No
 // polling, background network claim, message body or temporary text is stored.
 if([@[@"messages.send",@"messages.edit",@"messages.regenerate",@"messages.retry",@"projects.send",@"tools.deepResearch",@"tools.dataAnalysis",@"images.create",@"chat.continue"]containsObject:op]&&[r[@"state"]isEqual:@"completed"]&&[r[@"assistantMessageId"]isKindOfClass:NSString.class]){
  [_local execute:@"notifications.local.preferences.get"parameters:@{}context:ctx event:nil completion:^(NSDictionary *prefs,NSError *error){
   if(error||![prefs[@"enabled"]isEqual:@YES])return;
   NSString *token=[_local bindCompletedResponse:r[@"assistantMessageId"]context:ctx];
   if(token)[_local execute:@"notifications.local.presentCompletion"parameters:@{@"completionToken":token}context:ctx event:nil completion:^(NSDictionary *notice,NSError *e){(void)notice;(void)e;}];
  }];
 }
}
- (void)releaseCompletedDraft:(NSString *)draft context:(NSDictionary *)ctx{if([_next respondsToSelector:_cmd])[_next releaseCompletedDraft:draft context:ctx];}
- (void)dealloc{[_next release];[_local release];[_media release];[_vault release];[_projectBinder release];[super dealloc];}
@end
