#import "CGXChatNativePolicy.h"
#import <CommonCrypto/CommonDigest.h>
BOOL CGXNativeUUIDIsValid(id s){return[s isKindOfClass:NSString.class]&&[s length]==36&&[[NSRegularExpression regularExpressionWithPattern:@"^[a-fA-F0-9]{8}(-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$"options:0 error:NULL]numberOfMatchesInString:s options:0 range:NSMakeRange(0,[s length])]==1;}
BOOL CGXCNSameUUID(id a,id b){return CGXNativeUUIDIsValid(a)&&CGXNativeUUIDIsValid(b)&&[a caseInsensitiveCompare:b]==NSOrderedSame;}
BOOL CGXCNApplyAssistantSnapshot(NSDictionary *message, BOOL allowReplacement,
                                 NSString **messageID, NSString **text, BOOL *finished) {
 NSString *identifier=message[@"id"], *body=message[@"text"];
 NSArray *parts=message[@"parts"];
 if(!CGXNativeUUIDIsValid(identifier)||(body&&![body isKindOfClass:NSString.class])||
    (parts&&![parts isKindOfClass:NSArray.class]))return NO;
 BOOL changed=!*messageID||!CGXCNSameUUID(*messageID,identifier);
 if(changed&&*messageID&&!allowReplacement)return NO;
 if(changed){NSString *next=[identifier copy];[*messageID release];*messageID=next;}
 NSString *nextText=[body copy];[*text release];*text=nextText;
 // A picture can finish an answer without any text.
 *finished=[message[@"finished"]isEqual:@YES]&&(nextText.length||parts.count);
 return YES;
}
NSString *CGXCNHash(NSString*s){if(![s isKindOfClass:NSString.class])return nil;NSData*d=[s dataUsingEncoding:NSUTF8StringEncoding];unsigned char hash[CC_SHA256_DIGEST_LENGTH];CC_SHA256(d.bytes,(CC_LONG)d.length,hash);NSMutableString*r=[NSMutableString string];for(NSUInteger i=0;i<sizeof(hash);i++)[r appendFormat:@"%02x",hash[i]];return r;}
NSDictionary *CGXCNHeaders(id v){
 if(![v isKindOfClass:NSDictionary.class]||![v count]||[v count]>4)return nil;
 NSSet*allowed=[NSSet setWithArray:@[@"OpenAI-Sentinel-Chat-Requirements-Prepare-Token",@"OpenAI-Sentinel-Chat-Requirements-Token",@"OpenAI-Sentinel-Proof-Token",@"OpenAI-Sentinel-Turnstile-Token"]];
 for(id key in v){id value=v[key];if(![allowed containsObject:key]||![value isKindOfClass:NSString.class]||![value length]||[value length]>32768||[value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return nil;}
 if(!v[@"OpenAI-Sentinel-Chat-Requirements-Prepare-Token"]&&!v[@"OpenAI-Sentinel-Chat-Requirements-Token"])return nil;
 return[[v copy]autorelease];
}
NSDictionary *CGXCNBody(NSString*text,NSString*uid,NSString*parent,NSString*cid,NSString*model){
 if(![text isKindOfClass:NSString.class]||!text.length||text.length>16000||!CGXNativeUUIDIsValid(uid)||!CGXNativeUUIDIsValid(parent)||(cid&&!CGXNativeUUIDIsValid(cid))||![model isKindOfClass:NSString.class]||!model.length||model.length>256)return nil;
 NSMutableDictionary*b=[NSMutableDictionary dictionaryWithDictionary:@{@"action":@"next",@"messages":@[@{@"id":uid.lowercaseString,@"author":@{@"role":@"user"},@"content":@{@"content_type":@"text",@"parts":@[text]},@"metadata":@{}}],@"parent_message_id":parent.lowercaseString,@"model":model,@"supported_encodings":@[@"v1"],@"client_prepare_state":@"none",@"conversation_mode":@{@"kind":@"primary_assistant"}}];
 if(cid)b[@"conversation_id"]=cid.lowercaseString;return[[b copy]autorelease];
}
NSString *CGXCNReadback(NSDictionary*c,NSString*cid,NSString*uid,NSString*aid,NSString*hash){
 if(!CGXNativeUUIDIsValid(cid)||!CGXNativeUUIDIsValid(uid)||(aid&&!CGXNativeUUIDIsValid(aid))||![c isKindOfClass:NSDictionary.class]||!CGXCNSameUUID(c[@"id"],cid)||![c[@"messages"]isKindOfClass:NSArray.class]||[c[@"messages"]count]>2048||![hash isKindOfClass:NSString.class]||hash.length!=64)return nil;
 BOOL user=NO;for(id m in c[@"messages"]){if(![m isKindOfClass:NSDictionary.class])return nil;
  if(CGXCNSameUUID(m[@"id"],uid)&&[m[@"role"]isEqual:@"user"]&&[CGXCNHash(m[@"text"])isEqual:hash]){if(user)return nil;user=YES;continue;}
  if(!user)continue;if([m[@"role"]isEqual:@"user"])return nil;
  if([m[@"role"]isEqual:@"assistant"]&&[m[@"finished"]isEqual:@YES]&&CGXNativeUUIDIsValid(m[@"id"])&&(!aid||CGXCNSameUUID(aid,m[@"id"])))return m[@"id"];
 }return nil;
}
NSString *CGXCNPlanReadback(NSDictionary*c,NSString*cid,NSString*uid,NSString*hash){
 if(![c isKindOfClass:NSDictionary.class]||![c[@"messages"]isKindOfClass:NSArray.class]||[c[@"messages"]count]>2048)return nil;
 BOOL turn=NO;NSString*aid=nil;for(id m in c[@"messages"]){if(![m isKindOfClass:NSDictionary.class])return nil;if(CGXCNSameUUID(m[@"id"],uid)&&[m[@"role"]isEqual:@"user"]){if(turn)return nil;turn=YES;continue;}if(!turn)continue;if([m[@"role"]isEqual:@"user"])break;if([m[@"role"]isEqual:@"assistant"]){id end=m[@"endTurn"];BOOL terminal=!end||end==NSNull.null||[end isEqual:@YES];aid=[m[@"finished"]isEqual:@YES]&&terminal&&CGXNativeUUIDIsValid(m[@"id"])?m[@"id"]:nil;}}
 return aid?CGXCNReadback(c,cid,uid,aid,hash):nil;
}
NSDictionary *CGXCNRecoveryMessage(NSDictionary*c,NSString*cid,NSString*uid,NSString*aid,NSString*hash){
 if(!CGXNativeUUIDIsValid(cid)||!CGXNativeUUIDIsValid(uid)||!CGXNativeUUIDIsValid(aid)||![c isKindOfClass:NSDictionary.class]||!CGXCNSameUUID(c[@"id"],cid)||![c[@"messages"]isKindOfClass:NSArray.class]||[c[@"messages"]count]>2048||![hash isKindOfClass:NSString.class]||hash.length!=64)return nil;
 BOOL user=NO;NSDictionary*found=nil;
 for(id m in c[@"messages"]){if(![m isKindOfClass:NSDictionary.class])return nil;
  if(CGXCNSameUUID(m[@"id"],uid)&&[m[@"role"]isEqual:@"user"]){if(user||![CGXCNHash(m[@"text"])isEqual:hash])return nil;user=YES;continue;}
  if(!user)continue;if([m[@"role"]isEqual:@"user"])break;
  if(CGXCNSameUUID(m[@"id"],aid)&&[m[@"role"]isEqual:@"assistant"]){if(found||![m[@"text"]isKindOfClass:NSString.class]||[m[@"text"]length]>262144||!([m[@"finished"]isEqual:@YES]||[m[@"finished"]isEqual:@NO]))return nil;found=m;}
 }return found;
}
NSTimeInterval CGXCNToolAnswerDelay(NSUInteger completedReads){static const NSTimeInterval delays[]={2,3,4,5,6,8};return completedReads<6?delays[completedReads]:10;}
NSTimeInterval CGXCNRecoveryDelay(NSUInteger completedReads){static const NSTimeInterval delays[]={2,4,8,16,24};return completedReads>=1&&completedReads<=5?delays[completedReads-1]:-1;}

BOOL CGXCNBlocksGeneration(NSString *issue) {
 return issue && [@[@"not_authenticated",@"service_challenge",@"rate_limited",@"access_denied",
                    @"owner_mismatch",@"session_recovery",@"login_required"] containsObject:issue];
}
BOOL CGXCNModelLoadRequired(NSDictionary *plan, NSString *issue) {
 return !plan || CGXCNBlocksGeneration(issue) || [issue isEqual:@"stale_context"];
}
