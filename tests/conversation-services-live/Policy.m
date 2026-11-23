#import "Policy.h"
#import "../../ios/api/conversation-catalog/CGXConversationCatalogPolicy.h"
#import "../../ios/api/conversation-tools/CGXConversationToolsPolicy.h"
#import "../../ios/api/CGXAPISchema.h"
BOOL CGXConversationServiceProbeAllowed(NSURLRequest*r,NSString*cid,NSString*sid){
 if(!CGXIsUUIDString(cid)||(!CGXAllowsConversationCatalogRequest(r)&&!CGXAllowsConversationToolRequest(r)))return NO;
 NSString*p=r.URL.path,*m=r.HTTPMethod;
 if([p isEqual:[@"/backend-api/conversation/"stringByAppendingString:cid]]||[p isEqual:[@"/backend-api/conversation/id/"stringByAppendingString:cid]]||[p isEqual:[NSString stringWithFormat:@"/backend-api/conversation/id/%@/rename",cid]]||[p isEqual:[NSString stringWithFormat:@"/backend-api/conversation/%@/stream_status",cid]])return YES;
 if(CGXIsUUIDString(sid)&&[p isEqual:[@"/backend-api/share/"stringByAppendingString:sid]])return YES;
 if([m isEqual:@"GET"])return [@[@"/backend-api/conversations",@"/backend-api/pins",@"/backend-api/models",@"/backend-api/system_hints"]containsObject:p];
 if([@[@"/backend-api/share/v2/create",@"/backend-api/stop_conversation"]containsObject:p]){id b=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];return [b[@"conversation_id"]isEqual:cid];}
 return NO;
}
NSDictionary*CGXConversationServiceProbeLimits(void){return @{@"ownDiagnostics":@1,@"streamStatus":@1,@"catalog":@1,@"seed":@1,@"readback":@12,@"rename":@1,@"renameBack":@1,@"pin":@1,@"unpin":@1,@"archive":@1,@"unarchive":@1,@"share":@1,@"shareGet":@1,@"shareGetAfterFix":@1,@"revoke":@1,@"shareGone":@1,@"delete":@1,@"verifyDeleted":@1,@"pins":@2,@"archives":@2,@"analysis":@1,@"analysisResult":@1,@"study":@1,@"image":@1,@"imageDownload":@1,@"imageCleanup":@1,@"research":@1,@"researchStatus":@2,@"researchCancel":@1,@"continue":@1,@"reconcile":@8};}
BOOL CGXConversationServiceProbeMutation(NSString*op){return [op isEqual:@"messages.send"]||CGXIsConversationCatalogMutation(op)||CGXIsConversationToolMutation(op);}
static BOOL MatchesSavedProbeMarker(NSString *marker, NSString *run) {
 return [marker isEqual:[@"ChatGPT X conversation services acceptance " stringByAppendingString:run]]
     || [marker isEqual:[@"ChatGPT X API7 acceptance " stringByAppendingString:run]];
}
BOOL CGXConversationServiceProbeResumeValid(id s,NSString*run){
 if(![s isKindOfClass:NSDictionary.class]||!CGXIsUUIDString(run)||![s[@"runId"]isEqual:run]||!MatchesSavedProbeMarker(s[@"marker"],run)||!CGXIsUUIDString(s[@"conversationId"])||s[@"stopCode"])return NO;
 id counts=s[@"counts"],seed=s[@"steps"][@"seed"];if(![counts isKindOfClass:NSDictionary.class]||![seed isKindOfClass:NSDictionary.class]||![counts[@"seed"]isEqual:@1]||![seed[@"completed"]isEqual:@YES]||![seed[@"result"][@"persisted"]isEqual:@YES]||![seed[@"result"][@"conversationId"]isEqual:s[@"conversationId"]])return NO;
 for(NSString*k in counts){NSNumber*limit=CGXConversationServiceProbeLimits()[k],*v=counts[k];if(!limit||![v isKindOfClass:NSNumber.class]||v.integerValue<0||v.unsignedIntegerValue>limit.unsignedIntegerValue)return NO;}
 return YES;
}

BOOL CGXConversationServiceProbeNeedsReconcile(NSString*op,BOOL possible,NSUInteger before,NSUInteger after,NSUInteger writes){return possible&&CGXConversationServiceProbeMutation(op)&&(after>before||writes>0);}
BOOL CGXConversationServiceProbeReconciled(NSDictionary*r,NSString*op){return CGXIsUUIDString(op)&&[r[@"operationId"]isEqual:op]&&([r[@"verified"]isEqual:@YES]||([r[@"state"]isEqual:@"completed"]&&[r[@"persisted"]isEqual:@YES]));}
BOOL CGXConversationServiceProbeOwnRecovery(id s,NSString*cid,NSString*uid,NSString*scope,NSString*marker){
 if(![s isKindOfClass:NSDictionary.class]||!CGXIsUUIDString(cid)||!CGXIsUUIDString(uid)||!scope.length||!marker.length)return NO;
 if(![s[@"request"]isKindOfClass:NSDictionary.class])return NO;id text=s[@"request"][@"text"];
 return CGXIsUUIDString(s[@"operationId"])&&[s[@"conversationId"]isEqual:cid]&&[s[@"userMessageId"]isEqual:uid]&&[s[@"scope"]isEqual:scope]&&[text isKindOfClass:NSString.class]&&[text hasPrefix:[marker stringByAppendingString:@". This is a temporary software acceptance test."]];
}
