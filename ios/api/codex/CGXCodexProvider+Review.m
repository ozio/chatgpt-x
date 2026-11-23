#import "CGXCodexOperation.h"
#import "CGXCodexRequestPolicy.h"

static NSString*Path(NSString*s){return([s hasPrefix:@"a/"]||[s hasPrefix:@"b/"])?[s substringFromIndex:2]:s;}

@implementation CGXCodexProvider (Review)
- (BOOL)handlesReviewOperation:(NSString *)operation {
    return [@[@"codex.review.start", @"codex.review.snapshot", @"codex.review.comment"] containsObject:operation];
}
- (id<CGXAPITask>)executeReviewOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb {
    CGXCodexOperation *call = [self beginTrackedOperation:cb];
    CGXAPIReply finish = ^(NSDictionary *result, NSError *error) { [call finish:result error:error]; };
    NSString *identifier = p[@"operationID"];
    NSString *method = nil;
    NSMutableDictionary *params = [[p mutableCopy] autorelease];
    [params removeObjectForKey:@"operationID"];
    if ([op isEqual:@"codex.review.snapshot"]) {
        [self finishCollaborationSnapshot:op parameters:p reply:finish];
        return call;
    }
 if([op isEqual:@"codex.review.start"]){if(!CGXCodexKeys(p,@[@"threadId",@"target",@"operationID"],@[])||![p[@"target"]isKindOfClass:NSDictionary.class])goto invalid;NSDictionary*t=p[@"target"];NSString*kind=t[@"type"];BOOL valid=([kind isEqual:@"uncommittedChanges"]&&CGXCodexKeys(t,@[@"type"],@[]))||([kind isEqual:@"baseBranch"]&&CGXCodexKeys(t,@[@"type",@"branch"],@[])&&CGXCodexID(t[@"branch"])&&![t[@"branch"]hasPrefix:@"-"])||([kind isEqual:@"commit"]&&CGXCodexKeys(t,@[@"type",@"sha"],@[@"title"])&&CGXCodexText(t[@"sha"],40,NO)&&[t[@"sha"]length]==40&&[t[@"sha"]rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"]invertedSet]].location==NSNotFound)||([kind isEqual:@"custom"]&&CGXCodexKeys(t,@[@"type",@"instructions"],@[])&&CGXCodexText(t[@"instructions"],8000,NO));if(!valid)goto invalid;method=@"review/start";params[@"delivery"]=@"inline";}
 else if([op isEqual:@"codex.review.comment"]){if(!CGXCodexKeys(p,@[@"threadId",@"turnId",@"patchDigest",@"path",@"line",@"side",@"text",@"operationID"],@[])||!CGXCodexText(p[@"text"],4000,NO)||![@[@"old",@"new"]containsObject:p[@"side"]]||!CGXAPISchemaCheck(p[@"line"],@{@"type":@"integer",@"minimum":@1,@"maximum":@2147483647},@{}))goto invalid;
  NSString*patch=nil;for(NSDictionary*d in[_session transcript:p[@"threadId"]][@"diffs"])if([d[@"turnId"]isEqual:p[@"turnId"]])patch=d[@"diff"];if(!patch||![CGXCodexDigest(patch)isEqual:p[@"patchDigest"]]){finish(nil,CGXCodexError(@"stale_context",NO));return call;}NSDictionary*diff=CGXCodexParseDiff(patch,NULL);BOOL anchor=NO;for(NSDictionary*row in diff[@"rows"]){NSNumber*line=row[[p[@"side"]isEqual:@"new"]?@"newLine":@"oldLine"];if([line isEqual:p[@"line"]]){NSDictionary*f=diff[@"files"][[row[@"file"]unsignedIntegerValue]];NSString*path=f[[p[@"side"]isEqual:@"new"]?@"newPath":@"oldPath"];if([Path(path)isEqual:p[@"path"]])anchor=YES;}}if(!anchor)goto invalid;
  NSDictionary*comment=@{@"kind":@"codeReviewComment",@"path":p[@"path"],@"line":p[@"line"],@"side":p[@"side"],@"patchSHA256":p[@"patchDigest"],@"text":p[@"text"]};NSString*text=[[[NSString alloc]initWithData:[NSJSONSerialization dataWithJSONObject:comment options:0 error:NULL]encoding:NSUTF8StringEncoding]autorelease];[params removeAllObjects];[params addEntriesFromDictionary:@{@"threadId":p[@"threadId"],@"input":@[@{@"type":@"text",@"text":text,@"text_elements":@[]}],@"clientUserMessageId":identifier?:@""}];method=@"turn/start";
 }
    else goto invalid;
    if ([self dispatchCollaborationMethod:method parameters:params forOperation:op original:p call:call reply:finish])
        return call;
invalid:
    finish(nil, CGXCodexError(@"invalid_request", NO));
    return call;
}

@end
