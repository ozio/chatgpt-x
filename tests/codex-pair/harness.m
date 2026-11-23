// Harness-only CGXCodexOperation for tests that do not link CGXCodexProvider.m.
// Never add this file to the app target.
#import "../../ios/api/codex/CGXCodexOperation.h"
@implementation CGXCodexOperation
- (void)cancel{if(done)return;void(^action)(void)=[[cancelAction copy]autorelease];if(action)action();if(!done)[self finish:nil error:CGXCodexError(@"cancelled",YES)];}
- (void)finish:(NSDictionary*)r error:(NSError*)e{if(done)return;done=YES;[self retain];[cancelAction release];cancelAction=nil;CGXAPIReply cb=[[reply copy]autorelease];[reply release];reply=nil;if(cb)cb(r,e);[self release];}
- (void)dealloc{[task release];[reply release];[cancelAction release];[scopeKey release];[super dealloc];}
@end
