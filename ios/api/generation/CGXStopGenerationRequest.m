#import "CGXStopGenerationRequest.h"
#import "../CGXAPISchema.h"

static id Fail(NSError**e,NSString*code){if(e)*e=CGXAPIError(code,@"none");return nil;}
static BOOL Text(id v,NSUInteger n){return[v isKindOfClass:NSString.class]&&[v length]&&[v length]<=n&&[v rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;}
NSURLRequest*CGXStopGenerationRequest(NSString*cid,NSString*token,NSError**error){
 if(!CGXIsUUIDString(cid)||(token&&!Text(token,32768)))return Fail(error,@"invalid_request");NSMutableURLRequest*r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://chatgpt.com/backend-api/stop_conversation"]];r.HTTPMethod=@"POST";r.HTTPBody=[NSJSONSerialization dataWithJSONObject:@{@"conversation_id":cid.lowercaseString,@"exclude_async_types":@[]}options:0 error:NULL];[r setValue:@"application/json"forHTTPHeaderField:@"Content-Type"];if(token)[r setValue:token forHTTPHeaderField:@"x-conduit-token"];return[[r copy]autorelease];
}
