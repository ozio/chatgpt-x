#import "CGXConversationSources.h"
#import "../CGXAPISchema.h"
#import "../../core/CGXContent.h"

static id InvalidSource(NSError **e, NSString *code) { if(e)*e=CGXAPIError(code,@"none");return nil; }

static BOOL NonemptyBoundedString(id x,NSUInteger max) { return [x isKindOfClass:NSString.class]&&[x length]&&[x length]<=max; }

NSArray *CGXConversationMessageSources(NSDictionary*message,NSError**error) {
 NSMutableArray*out=[NSMutableArray array];NSMutableSet*seen=[NSMutableSet set];
 for(NSDictionary*p in message[@"parts"]){if(![p[@"kind"]isEqual:@"citation"])continue;NSDictionary*r=p[@"data"]?:p;NSString*url=r[@"url"];if(!url)continue;if(!CGXContentSafeURL(url,NO))return InvalidSource(error,@"invalid_response");if([seen containsObject:url])continue;[seen addObject:url];if(out.count>=100)return InvalidSource(error,@"size_limit");
  [out addObject:@{@"id":NonemptyBoundedString(r[@"id"],128)?r[@"id"]:[NSString stringWithFormat:@"source-%lu",(unsigned long)out.count],@"title":NonemptyBoundedString(r[@"title"],2000)?r[@"title"]:url,@"url":url,@"start":NSNull.null,@"end":NSNull.null}];
 }return out;
}
