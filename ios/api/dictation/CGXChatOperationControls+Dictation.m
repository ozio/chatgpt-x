#import "../generation/CGXChatOperationControlsPrivate.h"
#import "CGXDictationUpload.h"
#import "../CGXAPISchema.h"
#import <CoreFoundation/CoreFoundation.h>

static BOOL Text(id v){return[v isKindOfClass:NSString.class]&&[v length]&&[v length]<=256&&[v rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;}
static NSString*Boundary(void){CFUUIDRef u=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,u)autorelease];CFRelease(u);return[@"LegacyClient-"stringByAppendingString:s];}

@implementation CGXChatOperationControls (Dictation)
- (void)clearRecording {
 [_recordingID release];
 _recordingID = nil;
 [_recordingKey release];
 _recordingKey = nil;
}
- (void)updateRecordingForScopeChange:(BOOL)changingScope {
 if (!changingScope) return;
 if (_recordingID) [_recorder cancel];
 [self clearRecording];
}
- (void)restoreRecordingForCurrentScope {
 // A recovered file can be adopted only with a durable marker for THIS owner.
 // Unrelated/legacy recordings stay private to the recorder until its host
 // explicitly resolves them; no capture or upload starts during restoration.
 if(!_recordingID){NSDictionary*s=[_recorder snapshot];NSString*rid=s[@"recordingId"];if(CGXIsUUIDString(rid)){NSDictionary*marker=[_controls record:[@"recording:"stringByAppendingString:rid.lowercaseString]scope:_scope error:NULL];NSString*bound=marker[@"result"][@"recordingId"]?:marker[@"request"][@"recordingId"];
  if([marker[@"command"]isEqual:@"dictation.start"]&&[bound isKindOfClass:NSString.class]&&[bound caseInsensitiveCompare:rid]==NSOrderedSame&&[@[@"dispatching",@"completed"]containsObject:marker[@"state"]]&&[@[@"recording",@"stopped"]containsObject:s[@"state"]]){_recordingID=[bound copy];_recordingKey=[_scope copy];}
 }}
}
- (NSDictionary*)recording:(NSString*)identifier{
 NSDictionary*s=[_recorder snapshot];BOOL active=[s[@"state"]isEqual:@"recording"],ready=[s[@"state"]isEqual:@"stopped"];return @{@"recordingId":identifier,@"state":active?@"recording":ready?@"stopped":@"failed",@"assetId":ready?(s[@"assetId"]?:(id)NSNull.null):(id)NSNull.null,@"durationMS":s[@"durationMS"]?:@0,@"bytes":s[@"bytes"]?:@0,@"mediaType":@"audio/wav"};
}
- (void)transcribe:(CGXChatControlCall*)c{
 if(![_capabilities containsObject:@"transcribe"]){[self complete:c result:nil error:CGXAPIError(@"capability_unverified",@"none")];return;}
 NSString*recording=c->parameters[@"recordingId"];NSDictionary*s=[_recorder snapshot];if(![_recordingKey isEqual:_scope]||![_recordingID isEqual:recording]||![s[@"state"]isEqual:@"stopped"]||![c->parameters[@"assetId"]isEqual:s[@"assetId"]]){[self complete:c result:nil error:CGXAPIError(@"invalid_operation_state",@"none")];return;}
 NSString*capture=nil;
 for(NSUInteger attempt=0;attempt<32;attempt++){NSString*k=[NSString stringWithFormat:@"capture:%@:%lu",recording,(unsigned long)attempt];NSError*storage=nil;NSDictionary*old=[_controls record:k scope:_scope error:&storage];if(storage){[self complete:c result:nil error:storage];return;}if(!old){capture=k;break;}
  if([old[@"state"]isEqual:@"completed"]){NSMutableDictionary*result=[[old[@"result"]mutableCopy]autorelease];if(![result[@"recordingId"]isEqual:recording]||![result[@"text"]isKindOfClass:NSString.class]){[self complete:c result:nil error:CGXAPIError(@"storage_failure",@"none")];return;}result[@"operationId"]=c->parameters[@"operationId"];[self complete:c result:result error:nil];return;}
  if(![old[@"state"]isEqual:@"rejected"]){[self complete:c result:nil error:CGXAPIError(@"invalid_operation_state",@"none")];return;}
 }
 if(!capture){[self complete:c result:nil error:CGXAPIError(@"unavailable",@"none")];return;}
 NSError*error=nil;NSData*data=[_recorder recordingData:recording error:&error];NSString*boundary=Boundary();NSURLRequest*r=data?CGXDictationTranscriptionRequest(data,boundary,&error):nil;
 if(!r){[self complete:c result:nil error:error?:CGXAPIError(@"unsupported_media",@"none")];return;}NSString*op=c->parameters[@"operationId"],*control=[@"transcribe:"stringByAppendingString:op];
 if(![_controls reserve:control command:@"dictation.transcribe"request:@{@"operationId":op,@"recordingId":recording,@"assetId":s[@"assetId"]}scope:_scope error:&error]){[self complete:c result:nil error:error];return;}c->control=[control copy];if(![_controls finish:control scope:_scope state:@"uncertain"metadata:@{}error:&error]){[self complete:c result:nil error:error];return;}
 if(![_controls reserve:capture command:@"capture.transcribe"request:@{@"operationId":op,@"recordingId":recording}scope:_scope error:&error]){[self complete:c result:nil error:error];return;}c->capture=[capture copy];if(![_controls finish:capture scope:_scope state:@"uncertain"metadata:@{}error:&error]){[self complete:c result:nil error:error];return;}
 _transcriptions++;c->dispatched=YES;id<CGXAPITask>task=[_HTTP performRequest:r context:c->context completion:^(NSDictionary*v,NSError*e){
  if(![self current:c])return;if(e){[self complete:c result:nil error:e];return;}id json=v[@"json"];id text=[json isKindOfClass:NSDictionary.class]?json[@"text"]:nil;if([v[@"status"]integerValue]!=200||![text isKindOfClass:NSString.class]||[text length]>16000){[self complete:c result:nil error:CGXAPIError(@"unknown_wire_shape",@"possible")];return;}
  NSDictionary*result=@{@"operationId":op,@"recordingId":recording,@"text":text,@"editable":@YES,@"insertedIntoDraft":@NO};if(c->event&&[c->command isEqual:@"dictation.transcribe"]){CGXAPIEvent emit=[[c->event copy]autorelease];emit(@{@"name":@"transcript",@"payload":result});}if([self current:c])[self complete:c result:result error:nil];
 }];[self adopt:task call:c];
}
- (NSDictionary*)retryTranscription:(NSString*)prior newID:(NSString*)identifier recording:(NSString*)recording{
 NSMutableSet*seen=[NSMutableSet setWithObject:identifier];NSString*cursor=prior;
 for(NSUInteger depth=0;depth<32;depth++){if(!Text(cursor)||[seen containsObject:cursor])return nil;[seen addObject:cursor];NSError*error=nil;NSDictionary*r=[_controls record:[@"transcribe:"stringByAppendingString:cursor]scope:_scope error:&error];if(error)return nil;
  if(!r)r=[_coreJournal record:cursor scope:_scope error:&error];if(error||![r[@"state"]isEqual:@"rejected"]||![r[@"request"][@"recordingId"]isEqual:recording])return nil;
  if([r[@"command"]isEqual:@"dictation.retry"]){cursor=r[@"request"][@"priorOperationId"];continue;}if([r[@"command"]isEqual:@"dictation.transcribe"]&&Text(r[@"request"][@"assetId"]))return r[@"request"];return nil;
 }return nil;
}

- (void)performDictation:(CGXChatControlCall *)c {
 NSString *op = c->command;
 NSDictionary *p = c->parameters;
 if([op isEqual:@"dictation.transcribe"])[self transcribe:c];
 else if([op isEqual:@"dictation.retry"]){NSDictionary*r=[self retryTranscription:p[@"priorOperationId"]newID:p[@"operationId"]recording:p[@"recordingId"]];NSError*error=nil;if(!r)[self complete:c result:nil error:CGXAPIError(@"invalid_operation_state",@"none")];else if(![_coreJournal reserve:p[@"operationId"]command:op request:p scope:_scope error:&error])[self complete:c result:nil error:error];else{c->ownsCore=YES;NSMutableDictionary*q=[[p mutableCopy]autorelease];[q removeObjectForKey:@"priorOperationId"];q[@"assetId"]=r[@"assetId"];[c->parameters release];c->parameters=[q copy];[self transcribe:c];}}
 else if([@[@"dictation.start",@"dictation.stop",@"dictation.cancel"]containsObject:op]){
  NSString*identifier=p[@"recordingId"];if(!_recorder||!CGXIsUUIDString(identifier)){[self complete:c result:nil error:CGXAPIError(_recorder?@"invalid_request":@"capability_unavailable",@"none")];return;}
  if([op isEqual:@"dictation.start"]){NSError*error=nil;NSUInteger maximum=[p[@"maxDurationMS"]unsignedIntegerValue];if(_recordingID||!maximum||maximum>60000){[self complete:c result:nil error:CGXAPIError(@"conflict",@"none")];return;}
   NSString*marker=[@"recording:"stringByAppendingString:identifier.lowercaseString];if(![_controls reserve:marker command:@"dictation.start"request:@{@"recordingId":identifier}scope:_scope error:&error]){[self complete:c result:nil error:error];return;}
   if(![_recorder start:identifier maxDurationMS:maximum error:&error]){[_controls finish:marker scope:_scope state:@"rejected"metadata:@{}error:NULL];[self complete:c result:nil error:error?:CGXAPIError(@"unavailable",@"none")];return;}
   _recordingID=[identifier copy];_recordingKey=[_scope copy];if(![_controls finish:marker scope:_scope state:@"completed"metadata:@{@"recordingId":identifier}error:&error]){[_recorder suspend];[self complete:c result:nil error:error];return;}}
  else{if(![_recordingKey isEqual:_scope]||![_recordingID isEqual:identifier]){[self complete:c result:nil error:CGXAPIError(@"invalid_operation_state",@"none")];return;}if([op isEqual:@"dictation.stop"])[_recorder stop];else{for(CGXChatControlCall*other in [[_calls.allObjects copy]autorelease])if(other!=c&&[@[@"dictation.transcribe",@"dictation.retry"]containsObject:other->command]&&[other->parameters[@"recordingId"]isEqual:identifier])[self cancel:other];[_recorder cancel];if(![[_recorder snapshot][@"state"]isEqual:@"idle"]){[self complete:c result:nil error:CGXAPIError(@"storage_failure",@"none")];return;}[self clearRecording];[self complete:c result:@{@"recordingId":identifier,@"state":@"cancelled",@"assetId":NSNull.null,@"durationMS":@0,@"bytes":@0,@"mediaType":@"audio/wav"}error:nil];return;}}
  [self complete:c result:[self recording:identifier]error:nil];
 }
}
@end
