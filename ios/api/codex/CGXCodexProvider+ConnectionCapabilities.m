#import "CGXCodexOperation.h"


@implementation CGXCodexProvider (ConnectionCapabilities)
- (BOOL)handlesConnectionCapabilitiesOperation:(NSString *)operation {
    return [@[@"codex.pair.capability", @"codex.cloud.capability"] containsObject:operation];
}
- (id<CGXAPITask>)executeConnectionCapabilitiesOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb {
    CGXCodexOperation *call = [self beginTrackedOperation:cb];
    CGXAPIReply finish = ^(NSDictionary *result, NSError *error) { [call finish:result error:error]; };
 if([op isEqual:@"codex.pair.capability"]||[op isEqual:@"codex.cloud.capability"]){if(p.count)goto invalid;finish(@{@"available":@NO,@"reason":[op isEqual:@"codex.pair.capability"]?@"ios6_key_provider_unavailable":@"use_separate_cloud_api",@"mobileEnrollmentVerified":@NO,@"accountProbed":@NO},nil);return call;}
invalid:
    finish(nil, CGXCodexError(@"invalid_request", NO));
    return call;
}

@end
