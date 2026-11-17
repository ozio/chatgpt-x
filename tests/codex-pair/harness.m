// Harness-only OR6CodexOperation for tests that do not link OR6CodexProvider.m.
// Never add this file to the app target.
#import "../../ios/api/codex/OR6CodexOperation.h"
@implementation OR6CodexOperation
- (void)cancel{if(done)return;void(^action)(void)=[[cancelAction copy]autorelease];if(action)action();if(!done)[self finish:nil error:OR6CodexError(@"cancelled",YES)];}
- (void)finish:(NSDictionary*)r error:(NSError*)e{if(done)return;done=YES;[self retain];[cancelAction release];cancelAction=nil;OR6APIReply cb=[[reply copy]autorelease];[reply release];reply=nil;if(cb)cb(r,e);[self release];}
- (void)dealloc{[task release];[reply release];[cancelAction release];[scopeKey release];[super dealloc];}
@end
